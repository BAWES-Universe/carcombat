//! Server-owned, life-scoped signature charge. A cast is a state transition,
//! not a client-reported projectile. Even in a full field each seat replicates
//! one bounded row, and there is no idle simulation clock.
use super::*;
use crate::rivals::pilot;

#[spacetimedb::table(accessor = signature_state, public)]
pub struct SignatureState {
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub charge: f32,
    pub variant: String,
    pub cast_seq: u32,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub cast_at: Timestamp,
    pub resolves_at: Timestamp,
    pub pending: bool,
}

#[spacetimedb::table(accessor = signature_timer, scheduled(resolve_signature))]
pub struct SignatureTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    pub mp_id: u64,
    pub cast_seq: u32,
}

const READY: f32 = 65.;
const POWER: f32 = 25.;
const WIND_UP: f32 = 0.65;
const RECOVERY: f32 = 0.8;
const STUN: f32 = 1.15;

#[derive(Clone, Copy, Debug, PartialEq)]
enum Move {
    Blast { radius: f32, damage: f32 },
    GhostRun,
    Drydock,
}

// Factory tokens for the first three drivers predate the Garage. A finish
// cannot change a move. Synthetic seats carry their driver ID in the slot,
// while a substitute keeps the disconnected owner's car and charge.
fn variant(identity: Identity, token: &str) -> &'static str {
    let drivers = roster::DRIVERS;
    let driver = if rivals::synthetic(identity) {
        &drivers[identity.to_be_byte_array()[31] as usize % drivers.len()]
    } else {
        drivers.iter().find(|d| d.tokens.contains(&token)).unwrap_or(&drivers[0])
    };
    match driver.tokens[0] {
        "balanced" => "hero",
        "speed" => "raider",
        "armor" => "scrap",
        factory => factory,
    }
}

fn ability(id: &str) -> Option<Move> {
    Some(match id {
        "hero" => Move::Blast { radius: 16., damage: 34. },
        "raider" => Move::GhostRun,
        "scrap" => Move::Drydock,
        "desert" => Move::Blast { radius: 20., damage: 14. },
        "police" => Move::Blast { radius: 17., damage: 8. },
        "toxic" => Move::Blast { radius: 18., damage: 19. },
        _ => return None,
    })
}

impl SignatureState {
    fn idle(mp: &MatchPlayer, seq: u32) -> Self {
        Self {
            mp_id: mp.id, match_id: mp.match_id, charge: 0.,
            variant: variant(mp.identity, &mp.car_variant).into(),
            cast_seq: seq, x: 0., y: 0., z: 0., cast_at: epoch(),
            resolves_at: epoch(), pending: false,
        }
    }

    fn credit(&mut self, points: f32) -> bool {
        let before = self.charge;
        self.charge = (before + points).min(READY);
        self.charge > before
    }

    fn start(&mut self, seq: u32, now: Timestamp, origin: Vec3, pending: bool) {
        self.charge = 0.;
        self.pending = pending;
        self.cast_seq = seq;
        [self.x, self.y, self.z] = origin;
        self.cast_at = now;
        self.resolves_at = if pending { at_plus(now, WIND_UP) } else { now };
    }

    fn ready(&self, mp: &MatchPlayer, seq: u32, now: Timestamp) -> Result<(), String> {
        if self.cast_seq.checked_add(1) != Some(seq) { return Err("stale signature".into()); }
        if self.mp_id != mp.id || self.match_id != mp.match_id || !mp.alive || mp.frozen_until > now {
            return Err("driver unavailable".into());
        }
        if self.charge < READY || self.pending { return Err("signature not ready".into()); }
        Ok(())
    }

    fn due(&self, timer: &SignatureTimer) -> bool {
        self.pending && self.cast_seq == timer.cast_seq &&
            timer.scheduled_at == ScheduleAt::Time(self.resolves_at)
    }
}

pub(super) fn reset(ctx: &ReducerContext, mp: &MatchPlayer) {
    let states = ctx.db.signature_state();
    if let Some(prev) = states.mp_id().find(mp.id) {
        // A discarded timer or late retry from a prior life must not be
        // able to resolve a later cast by the same identity.
        states.mp_id().update(SignatureState::idle(mp, prev.cast_seq));
    } else {
        states.insert(SignatureState::idle(mp, 0));
    }
}

pub(super) fn unseat(ctx: &ReducerContext, id: u64) {
    ctx.db.signature_state().mp_id().delete(id);
}

pub(super) fn clear(ctx: &ReducerContext, id: u64) {
    ctx.db.signature_state().match_id().delete(id);
}

fn award(ctx: &ReducerContext, mp: &MatchPlayer, points: f32) {
    if !mp.alive || !points.is_finite() || points <= 0. { return; }
    let states = ctx.db.signature_state();
    // Lazy initialization also covers rooms live during a module upgrade.
    let mut row = states.mp_id().find(mp.id).unwrap_or_else(|| states.insert(SignatureState::idle(mp, 0)));
    if row.credit(points) { states.mp_id().update(row); }
}

pub(super) fn power(ctx: &ReducerContext, mp: &MatchPlayer) { award(ctx, mp, POWER); }
pub(super) fn supply(ctx: &ReducerContext, mp: &MatchPlayer) { award(ctx, mp, READY); }

fn enemy(a: &MatchPlayer, b: &MatchPlayer) -> bool {
    b.id != a.id && a.match_id == b.match_id && (a.team == 0 || b.team != a.team)
}

// Effective damage after armor and shields. Never charge on old mines owned
// by a dead driver, overkill, self-harm, friendly fire or another signature.
fn earned(mp: &MatchPlayer, victim: &MatchPlayer, weapon: &str, amount: f32) -> f32 {
    if mp.alive && enemy(mp, victim) && weapon != "special" {
        amount.min(victim.health)
    } else { 0. }
}

pub(super) fn damage(ctx: &ReducerContext, victim: &MatchPlayer, attacker: u64, weapon: &str, amount: f32) {
    let Ok(mp) = get_mp(ctx, attacker) else { return };
    award(ctx, &mp, earned(&mp, victim, weapon, amount));
}

/// One shared rack cooldown. A signature uses last_special_at just like
/// other pickups, without emitting a fake projectile or a claimable shot.
pub(super) fn rack_ready(ctx: &ReducerContext, mp: &MatchPlayer) -> Result<(), String> {
    let last = mp.last_special_at;
    let elapsed = secs_between(last, ctx.timestamp);
    if elapsed >= 1. { return Ok(()); }
    let prior = ctx.db.fire_event().fired_at().filter(last)
        .filter(|f| f.shooter_mp == mp.id)
        .filter_map(|f| rules::weapon(&f.weapon))
        .find(|s| s.uses_ammo);
    if prior.map_or(elapsed >= RECOVERY, |spec| rules::cooldown_ok(spec, elapsed)) {
        Ok(())
    } else { Err("weapon cooling down".into()) }
}

/// The server tests baked collision at both the commitment and the payoff.
/// Leaving the area, breaking sight, or acquiring a guard during the warning
/// saves a target. Another enemy can drive in and take their place.
fn exposed(map: &str, now: Timestamp, caster: &MatchPlayer, victim: &MatchPlayer, origin: Vec3, pos: Vec3, radius: f32) -> bool {
    victim.alive && victim.shield_until <= now && enemy(caster, victim)
        && rules::dist(pos, origin) <= radius && rival_nav::clear(map, origin, pos)
}

fn warn(ctx: &ReducerContext, m: &GameMatch, caster: &MatchPlayer, origin: Vec3, radius: f32) -> bool {
    let mut found = false;
    for other in ctx.db.match_player().match_id().filter(m.id) {
        if !other.alive || !enemy(caster, &other) { continue; }
        let Some(car) = ctx.db.car_state().mp_id().find(other.id) else { continue };
        let pos = car_pos(&car);
        if !exposed(&m.map_id, ctx.timestamp, caster, &other, origin, pos, radius) { continue; }
        found = true;
        if let Some(p) = ctx.db.pilot().mp_id().find(other.id) {
            // Use the existing skill-weighted dodge, never an instant exit.
            let mut away = rules::sub(pos, origin);
            away[1] = 0.;
            ctx.db.pilot().mp_id().update(rivals::Pilot {
                evade: rules::norm_dir(away).unwrap_or([1., 0., 0.]).into(),
                evade_until: at_plus(ctx.timestamp, WIND_UP), ..p
            });
        }
    }
    found
}

fn guard(skill: Move, mp: &mut MatchPlayer, now: Timestamp) -> Result<(), String> {
    let duration = match skill {
        Move::GhostRun => {
            // A player spends Heat on boost between server-approved shots.
            // A full server tank must not prevent the emergency guard.
            mp.heat = rules::MAX_HEAT;
            2.
        }
        Move::Drydock => {
            let max = rules::car_stats(&mp.car_variant).0;
            if mp.health > max - 20. { return Err("armor already topped up".into()); }
            mp.health = (mp.health + 30.).min(max);
            1.
        }
        Move::Blast { .. } => return Err("not a guard".into()),
    };
    mp.shield_until = mp.shield_until.max(at_plus(now, duration));
    Ok(())
}

fn launch(ctx: &ReducerContext, m: &GameMatch, mut mp: MatchPlayer, mut row: SignatureState, seq: u32) -> Result<(), String> {
    row.ready(&mp, seq, ctx.timestamp)?;
    rack_ready(ctx, &mp)?;
    let car = ctx.db.car_state().mp_id().find(mp.id).ok_or("no car")?;
    let origin = car_pos(&car);
    let skill = ability(&row.variant).ok_or("unknown signature")?;
    if let Move::Blast { radius, .. } = skill {
        if !warn(ctx, m, &mp, origin, radius) { return Err("no exposed rivals".into()); }
    } else {
        guard(skill, &mut mp, ctx.timestamp)?;
    }
    row.start(seq, ctx.timestamp, origin, matches!(skill, Move::Blast { .. }));
    if row.pending {
        ctx.db.signature_timer().insert(SignatureTimer {
            scheduled_id: 0, scheduled_at: ScheduleAt::Time(row.resolves_at),
            mp_id: mp.id, cast_seq: seq,
        });
    }
    ctx.db.signature_state().mp_id().update(row);
    mp.last_special_at = ctx.timestamp;
    ctx.db.match_player().id().update(mp);
    Ok(())
}

#[spacetimedb::reducer]
pub fn activate_signature(ctx: &ReducerContext, match_id: u64, cast_seq: u32) -> Result<(), String> {
    let (m, mp) = live_me(ctx, match_id)?;
    let row = ctx.db.signature_state().mp_id().find(mp.id).ok_or("signature not ready")?;
    launch(ctx, &m, mp, row, cast_seq)
}

// Rivals use the same 1 m collision substeps as normal steering. Their
// chassis is kinematic. Player cars apply the impulse on damage delivery.
fn push(ctx: &ReducerContext, m: &GameMatch, car: CarState, origin: Vec3, desert: bool) {
    if !rivals::controlled(ctx, car.mp_id) { return; }
    let mut dir = rules::sub(car_pos(&car), origin);
    dir[1] = 0.;
    let impulse = if desert { 11.5 } else { 3.2 };
    let Some(unit) = rules::norm_dir(dir) else { return };
    let velocity = [unit[0] * impulse, 0., unit[2] * impulse];
    let (to, blocked) = rival_brain::travel(&m.map_id, car_pos(&car), velocity, 0.28, map_of(m).bounds_radius);
    if to == car_pos(&car) { return; }
    ctx.db.car_state().mp_id().update(CarState {
        x: to[0], y: to[1], z: to[2],
        vx: if blocked { 0. } else { car.vx + velocity[0] },
        vz: if blocked { 0. } else { car.vz + velocity[2] },
        ..car
    });
}

#[spacetimedb::reducer]
pub fn resolve_signature(ctx: &ReducerContext, timer: SignatureTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    let states = ctx.db.signature_state();
    let Some(mut row) = states.mp_id().find(timer.mp_id) else { return Ok(()) };
    if !row.due(&timer) { return Ok(()); }
    row.pending = false;
    let row = states.mp_id().update(row);
    let Ok(m) = get_match(ctx, row.match_id) else { return Ok(()) };
    if m.state != MatchState::Live || require_armed(ctx, &m).is_err() { return Ok(()); }
    let mp = get_mp(ctx, row.mp_id)?;
    if !mp.alive { return Ok(()); }
    let Some(Move::Blast { radius, damage }) = ability(&row.variant) else { return Ok(()) };
    let origin = [row.x, row.y, row.z];
    let raw = damage * rules::firepower_mult(upgrades(ctx, mp.id).firepower);
    let mut drained = 0.;
    // A wipe can close the match or eliminate another member of a duo.
    // Always read the latest score and life before each additional hit.
    let mut ids: Vec<_> = ctx.db.match_player().match_id().filter(m.id)
        .filter(|p| p.alive && enemy(&mp, p)).map(|p| p.id).collect();
    ids.sort_unstable();
    for id in ids {
        let Ok(mut victim) = get_mp(ctx, id) else { continue };
        let Some(car) = ctx.db.car_state().mp_id().find(id) else { continue };
        if !exposed(&m.map_id, ctx.timestamp, &mp, &victim, origin, car_pos(&car), radius) { continue; }
        if row.variant == "police" && rules::freeze_ready(us(victim.frozen_until), us(ctx.timestamp)) {
            victim.frozen_until = at_plus(ctx.timestamp, STUN);
        }
        let amount = raw * rules::armor_mult(upgrades(ctx, id).armor);
        let lethal = amount >= victim.health;
        drained += amount.min(victim.health);
        if !lethal { push(ctx, &m, car, origin, row.variant == "desert"); }
        apply_damage_raw(ctx, &m, victim, Some(mp.id), "special", amount);
        if lethal && !get_match(ctx, m.id).is_ok_and(|r| r.state == MatchState::Live) { return Ok(()); }
    }
    if row.variant == "toxic" && drained > 0. {
        let mut driver = get_mp(ctx, mp.id)?;
        driver.health = (driver.health + drained.min(25.)).min(rules::car_stats(&driver.car_variant).0);
        ctx.db.match_player().id().update(driver);
    }
    Ok(())
}

fn will_land(origin: Vec3, pos: Vec3, velocity: Vec3, radius: f32) -> bool {
    let next = [pos[0] + velocity[0] * WIND_UP, pos[1] + velocity[1] * WIND_UP, pos[2] + velocity[2] * WIND_UP];
    rules::dist(origin, pos) <= radius && rules::dist(origin, next) <= radius
}

fn reaction_tick(tier: u8, step: u32, id: u64) -> bool {
    // Odd intervals reach both odd and even pilots on a half-rate grid.
    let cadence = match tier { 0 => 5, 1 => 3, _ => 1 };
    (step as u64 + id) % cadence == 0
}

/// Decide from a single indexed room snapshot *before* the damage and
/// pickup pass. A bot must never earn and spend in the same transaction.
/// During the tick a full row can only be lost on death, checked in launch.
pub(super) fn primed(ctx: &ReducerContext, room: &rivals::RivalRoom, step: u32) -> Vec<SignatureState> {
    ctx.db.signature_state().match_id().filter(room.match_id)
        .filter(|s| s.charge >= READY && !s.pending && reaction_tick(room.bot_skill, step, s.mp_id))
        .collect()
}

/// Check likely opportunities on the existing bot tick. A victim barrelling
/// past is a poor target. A crossing opponent slowing for a relay is ideal.
pub(super) fn consider(ctx: &ReducerContext, m: &GameMatch, driver: &MatchPlayer, car: &CarState,
                       field: &[(MatchPlayer, CarState)], row: SignatureState) {
    if driver.frozen_until > ctx.timestamp { return; }
    let origin = car_pos(car);
    let near = |radius: f32| field.iter().any(|(p, c)| {
        enemy(driver, p) && p.alive && rules::dist(origin, car_pos(c)) <= radius
    });
    let useful = match ability(&row.variant) {
        Some(Move::Drydock) => driver.health <= rules::car_stats(&driver.car_variant).0 - 30.,
        Some(Move::GhostRun) => driver.shield_until <= ctx.timestamp && (driver.heat < 60. || near(32.)),
        Some(Move::Blast { radius, .. }) => field.iter().any(|(p, c)| {
            p.alive && enemy(driver, p) && p.shield_until <= ctx.timestamp
                && will_land(origin, car_pos(c), car_vel(c), radius)
                && (row.variant != "police" || rules::freeze_ready(us(p.frozen_until), us(ctx.timestamp)))
        }),
        None => false,
    };
    // Pads and poses may have changed since the tick snapshot.
    if !useful { return; }
    if let Ok(mp) = get_mp(ctx, driver.id) {
        let seq = row.cast_seq.saturating_add(1);
        let _ = launch(ctx, m, mp, row, seq);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn driver(id: u64) -> MatchPlayer {
        MatchPlayer {
            id, match_id: 42, identity: Identity::ZERO, name: String::new(), team: 0,
            car_variant: "balanced".into(), ready: true, connected: true, alive: true,
            health: 100., heat: 100., kills: 0, deaths: 0, score: 0, salvage: 0,
            ammo_homing: 0, ammo_napalm: 0, ammo_power: 0, ammo_mines: 0, ammo_freeze: 0,
            shield_until: epoch(), frozen_until: epoch(), respawn_at: None, spawn_id: String::new(),
            last_mg_at: epoch(), last_rocket_at: epoch(), last_special_at: epoch(), last_ram_at: epoch(),
        }
    }

    #[test]
    fn all_finishes_and_pilot_slots_keep_the_correct_driver() {
        let ids = ["hero", "raider", "scrap", "desert", "police", "toxic"];
        for (d, id) in roster::DRIVERS.iter().zip(ids) {
            for token in d.tokens {
                assert_eq!(variant(Identity::ZERO, token), id);
                assert!(ability(id).is_some());
            }
        }
        for slot in 0..32 {
            let mut bytes = [0; 32];
            bytes[..4].copy_from_slice(b"JHB1");
            bytes[31] = slot;
            let i = slot as usize % roster::DRIVERS.len();
            assert_eq!(variant(Identity::from_be_byte_array(bytes), roster::DRIVERS[i].chassis), ids[i]);
        }
    }

    #[test]
    fn overkill_own_team_and_self_cannot_farm_charge() {
        let mut a = driver(1);
        let mut b = driver(2);
        b.health = 7.;
        assert_eq!(earned(&a, &b, "rocket", 45.), 7.);
        assert_eq!(earned(&a, &a, "mines", 30.), 0.);
        assert_eq!(earned(&a, &b, "special", 7.), 0.);
        a.team = 1;
        b.team = 1;
        assert_eq!(earned(&a, &b, "ram", 20.), 0.);
        b.team = 2;
        a.alive = false;
        assert_eq!(earned(&a, &b, "mines", 20.), 0.);
    }

    #[test]
    fn one_charge_per_cast_and_no_late_timer_after_wreck() {
        let caster = driver(1);
        let now = at_plus(epoch(), 12.);
        let mut row = SignatureState::idle(&caster, 0);
        row.credit(POWER);
        row.credit(39.);
        assert!(row.ready(&caster, 1, now).is_err());
        row.credit(10.);
        assert_eq!(row.charge, READY);
        assert!(!row.credit(POWER));
        assert!(row.ready(&caster, 1, now).is_ok());
        row.start(1, now, [1., 2., 3.], true);
        let t = SignatureTimer {
            scheduled_id: 1, scheduled_at: ScheduleAt::Time(row.resolves_at), mp_id: 1, cast_seq: 1,
        };
        assert!((secs_between(row.cast_at, row.resolves_at) - WIND_UP).abs() < 0.00001);
        assert_eq!(row.charge, 0.);
        assert!(row.due(&t));
        row.credit(READY);
        assert!(row.ready(&caster, 2, now).is_err()); // still telegraphing
        let mut next = SignatureState::idle(&caster, row.cast_seq);
        assert!(!next.due(&t));
        assert_eq!(next.charge, 0.);
        next.credit(READY);
        assert!(next.ready(&caster, 1, now).is_err()); // old input after respawn
        assert!(next.ready(&caster, 3, now).is_err()); // sequence gap
        assert!(next.ready(&caster, 2, now).is_ok());
        next.start(2, at_plus(now, 5.), [0.; 3], true);
        assert!(!next.due(&t));
    }

    #[test]
    fn rejected_attempt_does_not_spend_or_change_owner() {
        let mut caster = driver(1);
        let mut state = SignatureState::idle(&caster, 4);
        state.credit(READY);
        assert!(state.ready(&driver(2), 5, epoch()).is_err());
        caster.alive = false;
        assert!(state.ready(&caster, 5, epoch()).is_err());
        caster.alive = true;
        caster.frozen_until = at_plus(epoch(), 1.);
        assert!(state.ready(&caster, 5, epoch()).is_err());
        assert_eq!(state.charge, READY);
        assert_eq!(state.cast_seq, 4);
        assert!(state.ready(&caster, 5, caster.frozen_until).is_ok());
    }

    #[test]
    fn defensive_moves_preserve_stronger_pickup_shields_and_clamp_repairs() {
        let mut mp = driver(1);
        mp.car_variant = "scrap_pearl".into();
        mp.health = 106.;
        assert!(guard(Move::Drydock, &mut mp, epoch()).is_err());
        mp.health = 105.;
        guard(Move::Drydock, &mut mp, epoch()).unwrap();
        assert_eq!(mp.health, 125.);
        assert_eq!(mp.shield_until, at_plus(epoch(), 1.));
        mp.car_variant = "speed".into();
        mp.heat = 0.;
        mp.shield_until = at_plus(epoch(), 3.);
        guard(Move::GhostRun, &mut mp, epoch()).unwrap();
        assert_eq!(mp.shield_until, at_plus(epoch(), 3.));
        assert_eq!(mp.heat, rules::MAX_HEAT);
        guard(Move::GhostRun, &mut mp, at_plus(epoch(), 2.)).unwrap();
        assert_eq!(mp.shield_until, at_plus(epoch(), 4.));
    }

    #[test]
    fn warning_radius_is_fixed_while_cars_move_escape_or_take_cover() {
        let me = driver(1);
        let mut target = driver(2);
        let origin = [0., 0.72, -54.];
        assert!(exposed("safat", epoch(), &me, &target, origin, [0., 0.72, -50.], 16.));
        assert!(!exposed("safat", epoch(), &me, &target, origin, [0., 0.72, -37.], 16.));
        // Cargo deck between otherwise nearby cars.
        assert!(!exposed("safat", epoch(), &me, &target, origin, [0., 10.72, -48.], 16.));
        target.shield_until = at_plus(epoch(), 1.);
        assert!(!exposed("safat", epoch(), &me, &target, origin, [0., 0.72, -50.], 16.));
    }

    #[test]
    fn every_half_rate_bot_can_react_at_each_difficulty() {
        for id in 1..=32 {
            let activations = |tier| (0..30).filter(|&step| (step as u64 + id) % 2 != 0 &&
                reaction_tick(tier, step, id)).count();
            assert_eq!([activations(0), activations(1), activations(2)], [3, 5, 15]);
        }
    }

    #[test]
    fn bot_accounts_for_travel_during_warning() {
        for (id, radius, damage) in [("hero",16.,34.),("police",17.,8.),("desert",20.,14.),("toxic",18.,19.)] {
            assert_eq!(ability(id), Some(Move::Blast { radius, damage }));
            // At top speed a direct approach from 15 m away crosses the
            // center and stays inside the pulse. An exit at speed does not.
            let pos = [15., 0., 0.];
            assert!(will_land([0.; 3], pos, [-44., 0., 0.], radius));
            assert!(!will_land([0.; 3], pos, [44., 0., 0.], radius));
            assert!(!will_land([0.; 3], [21., 0., 0.], [-12., 0., 0.], radius));
        }
    }
}
