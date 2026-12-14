//! Server-only combat for computer-controlled seats. Clients render ordinary fire_event
//! rows. Only this module advances their shots, so there is no hit report per observer.
//! One indexed row per trigger pull, even for a burst. No timer per projectile.

use super::*;
use rules::{dist, dot, len, norm_dir, sub};

const SERVER_SHOT: u32 = 1 << 31;
const BURST: usize = 4;
const MG_RATE: f32 = 11.0;
const MINE_ARM: f32 = 0.8;
use napalm::TICKS as POOL_TICKS;

#[derive(SpacetimeType, Clone, Copy)]
struct RivalPoint {
    x: f32,
    y: f32,
    z: f32,
}

impl From<Vec3> for RivalPoint {
    fn from([x, y, z]: Vec3) -> Self { Self { x, y, z } }
}

impl From<RivalPoint> for Vec3 {
    fn from(v: RivalPoint) -> Self { [v.x, v.y, v.z] }
}

#[spacetimedb::table(accessor = rival_flight,
    index(accessor = by_rival_weapon, btree(columns = [shooter, weapon])))]
struct RivalFlight {
    #[primary_key]
    fire_id: u64,
    #[index(btree)]
    match_id: u64,
    shooter: u64,
    shooter_spawn: u32,
    team: u8,
    weapon: String,
    multiplier: f32,
    origin: RivalPoint,
    direction: RivalPoint,
    pos: RivalPoint,
    vel: RivalPoint,
    lock: Option<u64>,
    target_spawn: u32,
    fired_at: Timestamp,
    advanced_at: Timestamp,
    // The fire pool keeps its parent's event and has a finite burn budget.
    burning_since: Option<Timestamp>,
    burns: u8,
    // Fixed launch direction. Save later muzzle positions only as rounds leave.
    origins: Vec<RivalPoint>,
    spent: u8,
}

pub(super) fn in_flight(ctx: &ReducerContext, id: u64) -> bool {
    ctx.db.rival_flight().match_id().filter(id).next().is_some()
}

pub(super) fn clear(ctx: &ReducerContext, match_id: u64) {
    ctx.db.rival_flight().match_id().delete(match_id);
}

fn moved(p: Vec3, v: Vec3, t: f32) -> Vec3 {
    [p[0] + v[0] * t, p[1] + v[1] * t, p[2] + v[2] * t]
}

fn scale(v: Vec3, n: f32) -> Vec3 { moved([0.; 3], v, n) }

fn up(mut p: Vec3, y: f32) -> Vec3 {
    p[1] += y;
    p
}

fn nose(c: &CarState) -> Vec3 { rules::nose(c.qx, c.qy, c.qz, c.qw) }

/// Values mirrored by OnlineMode._on_fire_row, Projectile and SpecialOrdnance.
/// Keep the network replay speed, which has no extra shooter velocity.
#[derive(Clone, Copy)]
struct Motion {
    speed: f32,
    life: f32,
    turn: f32,
    gravity: f32,
    contact: f32,
}

fn motion(id: &str) -> Motion {
    let (speed, life, turn, gravity, contact) = match id {
        "mg" => (200., 0.7, 0., 3., 1.05),
        "rocket" => (52., 3., rules::ROCKET_HOMING_RAD_S, 2., 2.3),
        "homing" => (46., 4., 3.4, 2., 2.3),
        "power" => (34., 5., 0.8, 2., 2.3),
        "freeze" => (85., 1.8, 4.5, 0., 2.6),
        "napalm" => (rules::NAPALM_SPEED, rules::NAPALM_LIFE, 0., rules::NAPALM_GRAVITY, 1.3),
        "mines" => (0., 40., 0., 0., 3.4),
        _ => unreachable!("uncatalogued rival shot"),
    };
    Motion { speed, life, turn, gravity, contact }
}

/// Choose legal shots with intentional gaps to reposition. An imperfect driver
/// launches less often and leads less accurately. Damage never depends on skill.
struct Opportunity {
    range: f32,
    facing: f32,
    speed: f32,
    driver: u8,
    skill: f32,
    mg: f32,
    rocket: f32,
    special: f32,
    heat: f32,
    target_frozen: bool,
}

impl Opportunity {
    fn choose(&self, owns: impl Fn(&str) -> bool) -> Option<&'static str> {
        let d = self.range;
        let a = self.facing;
        let rest = 1. - self.skill;
        if self.mg.min(self.rocket).min(self.special) < 0.44 + 0.30 * rest {
            return None;
        }
        if self.special >= 1.15 + 0.6 * rest {
            if a < -0.28 && d < 44. && self.speed > 5. && owns("mines") {
                return Some("mines");
            }
            // CarRoster.ORDER. The preferred pickup breaks ties, never grants ammo.
            let favorite = ["homing", "power", "napalm", "homing", "freeze", "napalm"]
                [self.driver as usize % 6];
            let useful = |kind: &str| owns(kind) && match kind {
                "freeze" => !self.target_frozen && a > 0.71 && (9.0..87.0).contains(&d),
                "power" => a > 0.85 && d > 9. && (d < 53. || self.target_frozen),
                "homing" => a > 0.51 && (12.0..118.0).contains(&d),
                "napalm" => a > 0.77 && (8.0..60.0).contains(&d),
                _ => false,
            };
            for id in [favorite, "freeze", "power", "napalm", "homing"] {
                if useful(id) { return Some(id); }
            }
        }
        if a < 26_f32.to_radians().cos() { return None; }
        if (10.0..109.0).contains(&d) && self.rocket >= 1.55 + 1.25 * rest
            && self.heat >= rules::weapon("rocket").unwrap().heat_cost {
            return Some("rocket");
        }
        if (3.0..117.0).contains(&d) && self.mg >= 1.0 + 0.45 * rest {
            return Some("mg");
        }
        None
    }
}

fn aim(id: &str, from: Vec3, forward: Vec3, to: Vec3, tv: Vec3, skill: f32, error: f32) -> Vec3 {
    if id == "mines" { return forward; }
    let spec = motion(id);
    let d = dist(from, to);
    let lead = if matches!(id, "homing" | "freeze") { 0. } else { (d / spec.speed).min(1.25) };
    let motion = scale(tv, 0.45 + skill * 0.5);
    let mut delta = moved(sub(to, from), motion, lead);
    if id == "napalm" {
        // SpecialWeapons.napalm_velocity. Bound the lead, never steer after launch.
        let mut t = 0.;
        let v2 = spec.speed.powi(2);
        let g = spec.gravity;
        for _ in 0..4 {
            delta = moved(sub(to, from), motion, t);
            delta = scale(delta, 68. / len(delta).max(68.));
            let flat2 = delta[0].powi(2) + delta[2].powi(2);
            let disc = v2 * v2 - g * (g * flat2 + 2. * delta[1] * v2);
            delta[1] = (v2 - disc.max(0.).sqrt()) / g;
            t = (len(delta) / spec.speed).min(1.15);
        }
    }
    let mut dir = norm_dir(delta).unwrap_or(forward);
    if matches!(id, "power" | "homing") {
        dir = norm_dir(moved(forward, sub(dir, forward), 0.4)).unwrap_or(forward);
    }
    let side = [-dir[2], 0., dir[0]];
    let spread = (1.1 + 5.0 * (1. - skill)) * error;
    norm_dir(moved(dir, side, spread.to_radians())).unwrap_or(forward)
}

pub(super) fn attack(ctx: &ReducerContext, m: &GameMatch, mp: &MatchPlayer, car: &CarState,
                     target: &MatchPlayer, target_car: &CarState, driver: u8, skill: f32) {
    if m.state != MatchState::Live || require_armed(ctx, m).is_err() ||
        !mp.alive || mp.frozen_until > ctx.timestamp || !target.alive || mp.id == target.id ||
        target.shield_until > ctx.timestamp || target.match_id != m.id || mp.match_id != m.id ||
        car.mp_id != mp.id || target_car.mp_id != target.id ||
        (!mode_of(m).friendly_fire() && mp.team != 0 && mp.team == target.team) {
        return;
    }
    let forward = nose(car);
    let to = sub(car_pos(target_car), car_pos(car));
    let Some(axis) = norm_dir(to) else { return };
    let skill = skill.clamp(0., 1.);
    let since = |t| secs_between(t, ctx.timestamp);
    let chance = Opportunity {
        range: len(to), facing: dot(axis, forward), speed: len(car_vel(car)), driver, skill,
        mg: since(mp.last_mg_at), rocket: since(mp.last_rocket_at), special: since(mp.last_special_at),
        heat: (mp.heat + 10. * since(mp.last_rocket_at)).min(rules::MAX_HEAT),
        target_frozen: target.frozen_until > ctx.timestamp,
    };
    let can_freeze = rules::freeze_ready(us(target.frozen_until), us(ctx.timestamp));
    let Some(id) = chance.choose(|w| ammo_of(mp, w) > 0 && (w != "freeze" || can_freeze)) else { return };
    let spec = rules::weapon(id).unwrap();
    let (height, offset) = match id {
        "mg" => (0.58, 2.4),
        "rocket" => (0.62, 1.6),
        "napalm" => (1.4, 1.6),
        "mines" => (0., -3.),
        _ => (0.9, 2.4),
    };
    let mut origin = moved(up(car_pos(car), height), forward, offset);
    let eye = up(car_pos(car), 0.5);
    let point = up(car_pos(target_car), if id == "napalm" { 0. } else { 0.3 });
    if !rival_nav::clear(&m.map_id, eye, up(car_pos(target_car), 0.4)) { return; }
    if id == "mines" {
        // Match the six-mine limit, without detonating one no client can see.
        if ctx.db.rival_flight().by_rival_weapon().filter((mp.id, id)).take(6).count() >= 6 { return; }
        let Some(y) = rival_nav::surface(&m.map_id, origin) else { return };
        origin[1] = y;
    }
    if !rules::muzzle_ok(car_pos(car), origin) || !rival_nav::clear(&m.map_id, eye, up(origin, 0.1)) {
        return;
    }
    let Some(fresh) = ctx.db.match_player().id().find(mp.id) else { return };
    if !fresh.alive || fresh.frozen_until > ctx.timestamp { return; }
    let shot_id = SERVER_SHOT | ((us(ctx.timestamp) / 1000) as u32);
    if ctx.db.fire_event().by_shooter_shot().filter((mp.id, shot_id)).next().is_some() { return; }
    let error = ctx.random::<u16>() as f32 * (2. / 65535.) - 1.;
    let dir = aim(id, origin, forward, point, car_vel(target_car), skill, error);
    let lock = (motion(id).turn > 0.).then_some(target.id);
    let Ok(fire) = record_fire(ctx, m.id, fresh, shot_id, spec, origin, dir, lock) else { return };
    ctx.db.rival_flight().insert(RivalFlight {
        fire_id: fire.id, match_id: m.id, shooter: mp.id, team: mp.team, weapon: id.into(),
        multiplier: rules::firepower_mult(upgrades(ctx, mp.id).firepower),
        shooter_spawn: car.spawn_seq, target_spawn: target_car.spawn_seq,
        origin: origin.into(), direction: dir.into(), pos: origin.into(), lock,
        vel: scale(dir, motion(id).speed).into(), fired_at: ctx.timestamp, advanced_at: ctx.timestamp,
        burning_since: None, burns: 0, spent: 0,
        origins: if id == "mg" { vec![origin.into()] } else { vec![] },
    });
}

/// Entry along a swept segment in relative car space. Sampling only the endpoint
/// would let a projectile cross a car between two room ticks or hit a car that dodged.
fn contact(start: Vec3, end: Vec3, radius: f32) -> Option<f32> {
    let c = dot(start, start) - radius * radius;
    if c <= 0. { return Some(0.); }
    let sweep = sub(end, start);
    let b = dot(start, sweep);
    if b >= 0. { return None; }
    let a = dot(sweep, sweep);
    let disc = b * b - a * c;
    if disc < 0. || a < 0.000001 { return None; }
    let t = (-b - disc.sqrt()) / a;
    (0.0..=1.0).contains(&t).then_some(t)
}

/// Keep the 4 Hz pool budget. A boosting car can travel farther than
/// the whole diameter in a tick. Count a complete crossing between samples,
/// never charge again just for exiting a pool that already paid last tick.
fn pool_contact(pool: Vec3, pos: Vec3, vel: Vec3) -> Option<Vec3> {
    let now = sub(pos, pool);
    let flat = |v: Vec3| [v[0], 0., v[2]];
    let at = if dot(flat(now), flat(now)) < 36. {
        pos
    } else {
        let prev = moved(now, vel, -0.25);
        if dot(flat(prev), flat(prev)) < 36. { return None; }
        let t = contact(flat(prev), flat(now), 6.)?;
        moved(pos, vel, (t - 1.) * 0.25)
    };
    // Match SpecialOrdnance.POOL_HEIGHT: a held jump clears the flames.
    ((at[1] - pool[1]).abs() < 2.4).then_some(at)
}

/// Rotate on the shortest arc up to the same angular budget as the cosmetic
/// projectile. A hard turn loses missile or Freeze lock permanently.
fn steer(velocity: Vec3, to: Vec3, step: f32) -> Option<Vec3> {
    let cur = norm_dir(velocity)?;
    let Some(want) = norm_dir(to) else { return Some(velocity) };
    let cos = dot(cur, want).clamp(-1., 1.);
    if cos < 0.5 { return None; }
    let angle = cos.acos();
    if angle <= step { return Some(scale(want, len(velocity))); }
    let Some(tangent) = norm_dir(moved(want, cur, -cos)) else { return Some(velocity) };
    Some(scale(moved(scale(cur, step.cos()), tangent, step.sin()), len(velocity)))
}

fn splash(id: &str, distance: f32, direct: bool) -> f32 {
    let (radius, damage, bonus, floor): (f32, f32, f32, f32) = match id {
        "rocket" => (7.5, 26., 22., 0.85),
        "power" => (9., 30., 42., 0.85),
        "homing" => (5.5, 14., 12., 0.85),
        "napalm" => (6., 12., 0., 0.),
        "mines" => (6.5, 32., 0., 0.9),
        "freeze" if direct => return 6.,
        _ => return 0.,
    };
    let falloff = (1. - distance / radius).clamp(0., 1.);
    if direct { bonus + damage * falloff.max(floor) } else { damage * falloff }
}

struct Body {
    mp: MatchPlayer,
    car: CarState,
}

impl Body {
    fn position(&self, ago: f32) -> Vec3 {
        moved(car_pos(&self.car), car_vel(&self.car), -ago.clamp(0., 0.2))
    }

    fn chassis(&self) -> rules::Chassis {
        rules::Chassis {
            pos: car_pos(&self.car), vel: car_vel(&self.car), nose: nose(&self.car),
            max_health: rules::car_stats(&self.mp.car_variant).0,
        }
    }
}

fn enemies(a: u64, team: u8, b: u64, other: u8, friendly_fire: bool) -> bool {
    a != b && (friendly_fire || team == 0 || team != other)
}

struct Frame<'a> {
    ctx: &'a ReducerContext,
    room: &'a GameMatch,
    cars: Vec<Body>,
    friendly_fire: bool,
    stopped: bool,
}

enum Step { Remove, Update, Sleep }

impl Frame<'_> {
    fn enemy(&self, shot: &RivalFlight, b: &Body) -> bool {
        b.mp.alive && enemies(shot.shooter, shot.team, b.mp.id, b.mp.team, self.friendly_fire)
    }

    fn apply(&mut self, index: usize, shooter: u64, weapon: &str, damage: f32) {
        let b = &mut self.cars[index];
        if self.stopped || !b.mp.alive || b.mp.shield_until > self.ctx.timestamp || damage <= 0. {
            return;
        }
        // Earlier hits in the same tick can change HP, kills, salvage and score.
        // Always hand apply_damage a current row, never the frame snapshot.
        let Ok(mut victim) = get_mp(self.ctx, b.mp.id) else { return };
        if !victim.alive || victim.match_id != self.room.id { return; }
        if weapon == "freeze" && rules::freeze_ready(us(victim.frozen_until), us(self.ctx.timestamp)) {
            victim.frozen_until = at_plus(self.ctx.timestamp, rules::FREEZE_S);
            b.mp.frozen_until = victim.frozen_until;
        }
        let possibly_lethal = damage >= victim.health;
        apply_damage(self.ctx, self.room, victim, Some(shooter), weapon, damage);
        if possibly_lethal {
            b.mp.alive = get_mp(self.ctx, b.mp.id).is_ok_and(|mp| mp.alive);
            if !b.mp.alive {
                // The winning hit can close the round in this same transaction.
                self.stopped = !get_match(self.ctx, self.room.id).is_ok_and(|m| m.state == MatchState::Live);
            }
        }
    }

    fn rams(&mut self) {
        for i in 0..self.cars.len() {
            let a = &self.cars[i];
            if self.stopped || !a.mp.alive || a.mp.frozen_until > self.ctx.timestamp ||
                secs_between(a.mp.last_ram_at, self.ctx.timestamp) < rules::RAM_COOLDOWN_S {
                continue;
            }
            let source = car_pos(&a.car);
            // One payment per attacker per cooldown. Human-on-bot damage remains
            // with report_ram, whose independent cooldown uses the same row.
            for (j, b) in self.cars.iter().enumerate() {
                let target = car_pos(&b.car);
                let delta = sub(target, source);
                if !b.mp.alive || dot(delta, delta) > 4.5 * 4.5 || delta[1].abs() > 1.35 ||
                    !enemies(a.mp.id, a.mp.team, b.mp.id, b.mp.team, self.friendly_fire) {
                    continue;
                }
                let Some(axis) = norm_dir([delta[0], 0., delta[2]]) else { continue };
                let closing = dot(sub(car_vel(&a.car), car_vel(&b.car)), axis);
                let Some(damage) = rules::validate_ram(a.chassis(), b.chassis(), closing) else { continue };
                if !rival_nav::clear(&self.room.map_id, source, target) { continue; }
                if !rivals::controlled(self.ctx, a.mp.id) { break; }
                let Ok(me) = get_mp(self.ctx, a.mp.id) else { break };
                self.ctx.db.match_player().id().update(MatchPlayer { last_ram_at: self.ctx.timestamp, ..me });
                self.apply(j, a.mp.id, "ram", damage);
                break;
            }
        }
    }

    /// Clip at the first car, or at the near side of cover if a wall got there
    /// first. Only obstructed segments incur the extra bisection queries.
    fn sweep(&self, shot: &RivalFlight, from: Vec3, to: Vec3, dt: f32, ago: f32) -> Option<(Vec3, Option<usize>)> {
        let mut first = None;
        let mut fraction = 1.;
        let radius = motion(&shot.weapon).contact;
        for (i, b) in self.cars.iter().enumerate() {
            if !self.enemy(shot, b) { continue; }
            let start = sub(from, up(b.position(ago + dt), 0.25));
            let end = sub(to, up(b.position(ago), 0.25));
            if let Some(t) = contact(start, end, radius) {
                if t <= fraction {
                    fraction = t;
                    first = Some(i);
                }
            }
        }
        let delta = sub(to, from);
        let point = moved(from, delta, fraction);
        let clear = |p| rival_nav::clear(&self.room.map_id, from, p)
            && !rival_nav::surface(&self.room.map_id, p).is_some_and(|ground| p[1] <= ground);
        if clear(point) {
            return first.map(|i| (point, Some(i)));
        }
        let mut low = 0.;
        let mut high = fraction;
        for _ in 0..4 {
            let mid = (low + high) * 0.5;
            if clear(moved(from, delta, mid)) { low = mid; } else { high = mid; }
        }
        Some((moved(from, delta, low), None))
    }

    fn damage(&mut self, shot: &RivalFlight, i: usize, raw: f32, origin: Vec3, pos: Vec3) {
        let spec = rules::weapon(&shot.weapon).unwrap();
        let age = secs_between(shot.fired_at, self.ctx.timestamp);
        let validate = if spec.id == "rocket" && shot.lock == Some(self.cars[i].mp.id) {
            rules::validate_rocket_homed
        } else {
            rules::validate_hit
        };
        // There is no client hit report or ledger for synthetic shots. A flight
        // consumes each round once. Pool damage is capped at exactly 18 ticks.
        let amount = raw * shot.multiplier;
        if let Ok(dmg) = validate(spec, origin, shot.direction.into(), pos, age, amount, 0., shot.multiplier) {
            self.apply(i, shot.shooter, spec.id, dmg);
        }
    }

    fn explode(&mut self, shot: &RivalFlight, point: Vec3, direct: Option<usize>) {
        for i in 0..self.cars.len() {
            let b = &self.cars[i];
            if self.stopped || !self.enemy(shot, b) { continue; }
            let p = car_pos(&b.car);
            let raw = splash(&shot.weapon, dist(p, point), direct == Some(i));
            if raw > 0. && rival_nav::clear(&self.room.map_id, point, p) {
                self.damage(shot, i, raw, shot.origin.into(), p);
            }
        }
    }

    fn mine(&mut self, shot: &RivalFlight, age: f32) -> Step {
        if age < MINE_ARM { return Step::Sleep; }
        let p = up(shot.origin.into(), 0.3);
        let dt = (age - MINE_ARM).min(0.1);
        let hit = self.cars.iter().position(|b| self.enemy(shot, b)
            && contact(sub(p, b.position(dt)), sub(p, b.position(0.)), motion("mines").contact).is_some()
            && rival_nav::clear(&self.room.map_id, p, b.position(0.)));
        if hit.is_none() && age < motion("mines").life { return Step::Sleep; }
        self.explode(shot, p, hit);
        Step::Remove
    }

    fn pool(&mut self, shot: &mut RivalFlight, since: Timestamp) -> Step {
        let elapsed = secs_between(since, self.ctx.timestamp);
        let due = ((elapsed * 4.).floor() as u8).min(POOL_TICKS);
        if due <= shot.burns { return Step::Sleep; }
        let p: Vec3 = shot.pos.into();
        for i in 0..self.cars.len() {
            let b = &self.cars[i];
            if self.stopped || !self.enemy(shot, b) { continue; }
            let pos = car_pos(&b.car);
            let Some(at) = pool_contact(p, pos, car_vel(&b.car)) else { continue };
            if b.mp.shield_until <= self.ctx.timestamp && rival_nav::clear(&self.room.map_id, p, at) {
                let amount = napalm::pilot_tick(self.ctx, shot.fire_id, b.mp.id);
                self.damage(shot, i, amount, shot.origin.into(), at);
            }
        }
        shot.burns = due;
        if due == POOL_TICKS { Step::Remove } else { Step::Update }
    }

    fn burst(&mut self, shot: &mut RivalFlight, age: f32) -> Step {
        let previous = secs_between(shot.fired_at, shot.advanced_at);
        for n in 0..BURST {
            let start = n as f32 / MG_RATE;
            if age < start || self.stopped { break; }
            let bit = 1 << n;
            if shot.spent & bit != 0 { continue; }
            if n == shot.origins.len() {
                let shooter = self.cars.iter().find(|b| b.mp.id == shot.shooter && b.mp.alive &&
                    b.car.spawn_seq == shot.shooter_spawn && b.mp.frozen_until <= self.ctx.timestamp);
                let Some(b) = shooter else {
                    shot.spent |= u8::MAX << n;
                    break;
                };
                let car = b.position(age - start);
                let tip = moved(up(car, 0.58), nose(&b.car), 2.4);
                shot.origins.push(tip.into());
                if !rival_nav::clear(&self.room.map_id, car, tip) {
                    shot.spent |= bit;
                    continue;
                }
            }
            let origin: Vec3 = shot.origins[n].into();
            let a = (previous - start).max(0.);
            let b = (age - start).min(motion("mg").life);
            let at = |t: f32| up(moved(origin, shot.vel.into(), t), -1.5 * t * t);
            if let Some((point, hit)) = self.sweep(shot, at(a), at(b), b - a, age - start - b) {
                shot.spent |= bit;
                if let Some(i) = hit {
                    self.damage(shot, i, 1.5, origin, point);
                }
            }
            if b >= motion("mg").life { shot.spent |= bit; }
        }
        let all = (1 << BURST) - 1;
        if shot.spent & all == all { Step::Remove } else { Step::Update }
    }

    fn step(&mut self, shot: &mut RivalFlight) -> Step {
        let age = secs_between(shot.fired_at, self.ctx.timestamp);
        if age <= 0. { return Step::Sleep; }
        if let Some(since) = shot.burning_since { return self.pool(shot, since); }
        match shot.weapon.as_str() {
            "mines" => return self.mine(shot, age),
            "mg" => return self.burst(shot, age),
            _ => {}
        }

        let spec = motion(&shot.weapon);
        let dt = (age.min(spec.life) - secs_between(shot.fired_at, shot.advanced_at)).max(0.);
        let pos: Vec3 = shot.pos.into();
        let mut vel: Vec3 = shot.vel.into();
        let freeze = shot.weapon == "freeze";
        if let Some(id) = shot.lock {
            let target = self.cars.iter().find(|b| b.mp.id == id && b.mp.alive &&
                b.car.spawn_seq == shot.target_spawn);
            let turned = target.and_then(|b| {
                let want = up(b.position(dt * 0.5), if freeze { 0.4 } else { 0.3 });
                steer(vel, sub(want, pos), spec.turn * dt)
            });
            if let Some(new_vel) = turned { vel = new_vel; } else { shot.lock = None; }
        }
        let end = up(moved(pos, vel, dt), -0.5 * spec.gravity * dt * dt);
        let hit = self.sweep(shot, pos, end, dt, 0.);
        if hit.is_none() && age < spec.life {
            shot.pos = end.into();
            shot.vel = up(vel, -spec.gravity * dt).into();
            return Step::Update;
        }

        let (impact, direct) = hit.unwrap_or((end, None));
        self.explode(shot, impact, direct);
        if shot.weapon == "napalm" {
            if let Some(floor) = rival_nav::surface(&self.room.map_id, impact)
                .or_else(|| rival_nav::landing(&self.room.map_id, impact))
                .filter(|floor| (impact[1] - floor).abs() <= rules::NAPALM_SPILL) {
                shot.pos = [impact[0], floor, impact[2]].into();
                shot.burning_since = Some(self.ctx.timestamp);
                return Step::Update;
            }
        }
        Step::Remove
    }
}

/// One bounded collision frame per room tick. Only this match's live cars and
/// private flights enter the working set, never the 60-second public fire history.
pub(super) fn advance(ctx: &ReducerContext, m: &GameMatch) {
    if m.state != MatchState::Live || require_armed(ctx, m).is_err() { return; }
    let cars = ctx.db.match_player().match_id().filter(m.id).filter(|mp| mp.alive)
        .filter_map(|mp| ctx.db.car_state().mp_id().find(mp.id).map(|car| Body { mp, car }))
        .collect();
    let mut frame = Frame { ctx, room: m, cars, friendly_fire: mode_of(m).friendly_fire(), stopped: false };
    frame.rams();
    let shots = ctx.db.rival_flight().match_id().filter(m.id).collect::<Vec<_>>();
    for mut shot in shots {
        if frame.stopped { break; }
        let outcome = frame.step(&mut shot);
        // A last elimination calls rivals::stop and clears the flight table.
        // Never update a burst or burning pool after its parent round closed.
        if frame.stopped { break; }
        match outcome {
            Step::Remove => { ctx.db.rival_flight().fire_id().delete(shot.fire_id); }
            Step::Update => {
                shot.advanced_at = ctx.timestamp;
                ctx.db.rival_flight().fire_id().update(shot);
            }
            Step::Sleep => {}
        }
    }
}

/// A friend taking over an empty grid slot gets a fresh seat ID. Retire the
/// departed pilot's projectiles so a missing owner cannot keep scoring.
pub(super) fn unseat(ctx: &ReducerContext, mp_id: u64) {
    ctx.db.rival_flight().by_rival_weapon().delete(mp_id);
}

#[cfg(test)]
mod tests {
    use super::*;

    fn opening() -> Opportunity {
        Opportunity {
            range: 32., facing: 1., speed: 19., driver: 0, skill: 0.65,
            mg: 10., rocket: 10., special: 10., heat: 50., target_frozen: false,
        }
    }

    #[test]
    fn pickup_selection_requires_stock_and_a_suitable_position() {
        for id in ["homing", "power", "napalm", "freeze"] {
            assert_eq!(opening().choose(|w| w == id), Some(id));
        }
        assert_eq!(opening().choose(|w| w == "mines"), Some("rocket"));
        let mut rear = Opportunity { facing: -1., ..opening() };
        assert_eq!(rear.choose(|_| false), None);
        assert_eq!(rear.choose(|_| true), Some("mines"));
        rear.speed = 0.;
        assert_eq!(rear.choose(|_| true), None);
        let frozen = Opportunity { target_frozen: true, ..opening() };
        assert_ne!(frozen.choose(|w| w == "freeze"), Some("freeze"));
    }

    #[test]
    fn heat_fallback_and_recovery_respect_ordinary_cooldowns() {
        let mut chance = Opportunity { heat: 19., ..opening() };
        assert_eq!(chance.choose(|_| false), Some("mg"));
        chance.heat = 20.;
        assert_eq!(chance.choose(|_| false), Some("rocket"));
        chance.mg = 0.2;
        assert_eq!(chance.choose(|_| true), None);
        chance.mg = 0.95;
        chance.special = 0.9;
        chance.rocket = 0.9;
        assert_eq!(chance.choose(|_| true), None);
    }

    #[test]
    fn room_tick_sweeps_allow_both_a_crossing_hit_and_a_clean_dodge() {
        let r = motion("mg").contact;
        let travel = motion("mg").speed * 0.1;
        let a = [0., 0., -10.];
        let b = [0., 0., -10. + travel];
        assert!(contact(a, b, r).is_some());
        assert!(contact([-4., 0., a[2]], [4., 0., b[2]], r).is_some());
        assert!(contact([0., 0., a[2]], [4., 0., b[2]], r).is_none());
        assert!(contact(a, a, r).is_none());
        assert_eq!(contact([0.; 3], [0.; 3], r), Some(0.));
        // A rocket launched at 25 m cannot hurt an unmoving target on the first tick.
        assert!(contact([25., 0., 0.], [25. - motion("rocket").speed * 0.1, 0., 0.], 2.3).is_none());
    }

    #[test]
    fn speed_and_turn_budget_match_visuals_and_lock_breaks_at_sixty_degrees() {
        for (name, expected) in [("rocket", 52.), ("power", 34.), ("homing", 46.), ("freeze", 85.)] {
            let style = motion(name);
            let v = [expected, 0., 0.];
            let next = steer(v, [1., 0., 1.], style.turn * 0.1).unwrap();
            assert!((len(next) - expected).abs() < 0.0001);
            let angle = (dot(v, next) / (expected * expected)).acos();
            assert!((angle - style.turn * 0.1).abs() < 0.0001);
            assert!(steer(v, [0., 0., 1.], 0.1).is_none());
        }
    }

    #[test]
    fn napalm_replay_arc_and_burn_stay_inside_the_existing_damage_budget() {
        let from = [0., 2., 0.];
        let target = [0., 0., -32.];
        let dir = aim("napalm", from, [0., 0., -1.], target, [0.; 3], 1., 0.);
        let vel = scale(dir, motion("napalm").speed);
        let t = -32. / vel[2];
        let landed = up(moved(from, vel, t), -0.5 * motion("napalm").gravity * t * t);
        assert!(dist(landed, target) < 0.01);
        let max = splash("napalm", 0., false) + (0..POOL_TICKS).map(napalm::tick_damage).sum::<f32>();
        assert_eq!(max, rules::weapon("napalm").unwrap().cap_per_victim);
    }

    #[test]
    fn napalm_leads_a_crossing_but_never_needs_to_home() {
        let from = [0., 2., 0.];
        let target = [0., 0., -32.];
        let moving = [19., 0., 0.];
        let dir = aim("napalm", from, [0., 0., -1.], target, moving, 1., 0.);
        let vel = scale(dir, motion("napalm").speed);
        let t = -32. / vel[2];
        let landed = up(moved(from, vel, t), -0.5 * motion("napalm").gravity * t * t);
        assert!(t < 0.7 && dist(landed, moved(target, moving, t)) < 1.);
    }

    #[test]
    fn oil_entry_and_speed_matter_even_at_the_pilot_sample_rate() {
        let cross = |kmh: f32, height: f32| {
            let vel = [kmh / 3.6, 0., 0.];
            let start = [-5.94, height, 0.];
            let hits = (0..POOL_TICKS).filter(|&i| {
                let pos = moved(start, vel, f32::from(i) * 0.25);
                pool_contact([0.; 3], pos, vel).is_some()
            }).count() as u8;
            (0..hits).map(napalm::tick_damage).sum::<f32>()
        };
        assert_eq!(cross(41., 0.8), 32.);
        assert_eq!(cross(140., 0.8), 18.5);
        assert_eq!(cross(222., 0.8), 14.);
        assert_eq!(cross(140., 3.25), 0.);
        assert_eq!(cross(140., 2.45), 0.);
        assert_eq!(cross(140., 2.35), 18.5);
        assert_eq!(cross(0., 0.8), 45.);
    }

    #[test]
    fn oil_catches_a_boost_between_samples_without_double_billing_exits() {
        let boost = [62., 0., 0.];
        assert!(pool_contact([0.; 3], [7., 0.8, 1.], boost).is_some());
        assert!(pool_contact([0.; 3], [7., 3.1, 1.], boost).is_none());
        assert!(pool_contact([0.; 3], [7., 0.8, 6.1], boost).is_none());
        assert!(pool_contact([0.; 3], [12., 0.8, 1.], boost).is_none());
        assert!(pool_contact([0.; 3], [0., 0.8, 0.], [0.; 3]).is_some());
    }

    #[test]
    fn all_ordinary_damage_caps_and_ally_rules_hold() {
        for spec in rules::WEAPONS {
            assert!(motion(spec.id).life <= spec.max_age_s);
            assert!(splash(spec.id, 0., true) <= spec.cap_per_victim);
            assert_eq!(splash(spec.id, 10., false), 0.);
        }
        assert!(BURST as f32 * 1.5 <= rules::MG.cap_per_victim);
        assert!(splash("power", 1., true) > splash("power", 1., false));
        assert!(splash("mines", 2., true) > splash("mines", 2., false));
        assert!(!enemies(1, 2, 2, 2, false)); // co-op rivals
        assert!(enemies(1, 1, 2, 2, false));
        assert!(enemies(1, 0, 2, 0, false));
        assert!(!enemies(1, 0, 1, 0, true));
    }
}
