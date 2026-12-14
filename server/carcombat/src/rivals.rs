//! Room policy, driver hand-off and the one per-room simulation clock.
//! No new fields on existing tables. Human-only matches need no driver clock.
use super::*;
use crate::roster::DRIVERS;

#[spacetimedb::table(accessor = rival_room, public)]
pub struct RivalRoom {
    #[primary_key]
    pub match_id: u64,
    /// Target TOTAL field size (including humans). Humans can outnumber this
    /// minimum up to map capacity, except in a fixed-size cooperative room.
    pub bot_count: u32,
    pub bot_skill: u8,
    pub bot_coop: bool,
}

#[spacetimedb::table(accessor = rival_clock, scheduled(rival_tick))]
pub struct RivalClock {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    #[index(btree)]
    pub match_id: u64,
    pub step: u32,
}

#[spacetimedb::table(accessor = departed,
    index(accessor = by_room_user, btree(columns = [match_id, identity])))]
struct Departed {
    #[primary_key]
    mp_id: u64,
    match_id: u64,
    identity: Identity,
}

#[spacetimedb::table(accessor = absent)]
struct Absent {
    #[primary_key]
    mp_id: u64,
    #[index(btree)]
    match_id: u64,
    #[index(btree)]
    deadline: Timestamp,
}

#[spacetimedb::table(accessor = pilot)]
pub struct Pilot {
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub driver: u8,
    pub grudge: u64,
    pub grudge_until: Timestamp,
    pub target: u64,
    pub goal: Point,
    pub waypoint: Point,
    pub rethink: Timestamp,
    pub stuck: f32,
    pub reverse: f32,
    pub seed: u64,
    pub evade: Point,
    pub evade_until: Timestamp,
    pub take_over_at: Timestamp,
}

pub fn new_pilot(mp_id: u64, match_id: u64, driver: u8, seed: u64) -> Pilot {
    Pilot {
        mp_id, match_id, driver, seed, grudge: 0, grudge_until: epoch(),
        target: 0, goal: [0.; 3].into(), waypoint: [0.; 3].into(), rethink: epoch(),
        stuck: 0., reverse: 0., evade: [0.; 3].into(), evade_until: epoch(), take_over_at: epoch(),
    }
}

// Outside the prefix used for authenticated identities. No Player/profile row.
// Slots stay stable across Diwaniya rounds. All authority is keyed by mp_id.
fn identity(slot: u8) -> Identity {
    let mut b = [0; 32];
    b[..4].copy_from_slice(b"JHB1");
    b[31] = slot;
    Identity::from_be_byte_array(b)
}

pub fn synthetic(who: Identity) -> bool {
    who == identity(who.to_be_byte_array()[31])
}

fn valid(count: u32, cap: u32, skill: u8, coop: bool, mode: &str) -> bool {
    if mode == heatball::ID { return count == 4 && skill <= 2; }
    if mode == duos::ID && (count < 4 || count % 2 != 0) { return false; }
    (2..=cap).contains(&count) && skill <= 2
        && (!coop || (mode == "team_deathmatch" && count >= 4 && count % 2 == 0))
}

#[spacetimedb::reducer]
pub fn create_rival_match(ctx: &ReducerContext, map_id: String, mode_id: String,
                          bot_count: u32, bot_skill: u8, bot_coop: bool) -> Result<(), String> {
    traffic::check_key(&map_id)?;
    traffic::check_key(&mode_id)?;
    let map = maps::find(&map_id).filter(|map| map.supports(&mode_id)).ok_or("unsupported map or mode")?;
    // Reject invalid rooms before paying for a whole Wafra pickup grid.
    if !valid(bot_count, room_defaults(map, &mode_id).1, bot_skill, bot_coop, &mode_id) {
        return Err("invalid rival settings".into());
    }
    launch::admit_ai(ctx)?;
    create_match(ctx, map_id, mode_id, 0, 0)?;
    let id = ensure_player(ctx).current_match.ok_or("no seat")?;
    let m = get_match(ctx, id)?;
    let room = ctx.db.rival_room().insert(RivalRoom { match_id: id, bot_count, bot_skill, bot_coop });
    fill(ctx, &m, &room, None);
    Ok(())
}

fn fill(ctx: &ReducerContext, m: &GameMatch, room: &RivalRoom, mut vacancy: Option<(u8, i32)>) {
    let mut rows = players_in(ctx, m.id);
    let teams = mode_of(m).teams();
    // Human demand can grow the grid above the chosen minimum. Once it
    // deploys keep that expanded field, including earned team points.
    let deployed = matches!(m.state, MatchState::Countdown | MatchState::Live);
    for slot in 0..m.max_players as u8 {
        if rows.len() >= room.bot_count as usize && !(deployed && vacancy.is_some()) { break; }
        let who = identity(slot);
        if rows.iter().any(|r| r.identity == who) { continue; }
        let (team, score) = vacancy.take().unwrap_or_else(|| {
            // Put the first half on the opposing team. Friends displace
            // duplicate slots first, so two humans face all six personalities.
            if room.bot_coop {
                return (if (slot as u32) < room.bot_count / 2 { 2 } else { 1 }, 0);
            }
            if m.mode_id == duos::ID { return (1 + (rows.len() / 2) as u8, 0); }
            let counts: Vec<_> = (1..=teams).map(|t| rows.iter().filter(|r| r.team == t).count() as u32).collect();
            (rules::pick_team(teams, &counts), 0)
        });
        let mp = insert_bot(ctx, m, slot, team, score);
        if deployed {
            spawn(ctx, m, mp);
            break; // one vacancy during play
        }
        rows.push(mp);
    }
    duos::pair(ctx, m);
}

fn insert_bot(ctx: &ReducerContext, m: &GameMatch, slot: u8, team: u8, score: i32) -> MatchPlayer {
    // Bot identity already carries the driver slot. Keep the legacy chassis
    // token so existing rooms and human substitutions have identical stats.
    let i = slot as usize % DRIVERS.len();
    let mut name = DRIVERS[i].name.to_string();
    if slot as usize >= DRIVERS.len() { name.push_str(&format!(" {:02}", slot + 1)); }
    let mp = insert_seat(ctx, m, identity(slot), name, team, DRIVERS[i].chassis, score);
    ctx.db.pilot().insert(new_pilot(mp.id, m.id, i as u8, m.seed ^ mp.id));
    mp
}

// Keep the team's earned points across swaps. Personal kills, salvage, upgrades
// and ammunition never pass to another identity.
fn vacancy(mp: &MatchPlayer) -> (u8, i32) {
    (mp.team, if mp.team == 0 { 0 } else { mp.score })
}

pub fn admit(ctx: &ReducerContext, m: &GameMatch) -> Result<Option<(u8, i32)>, String> {
    let Some(room) = ctx.db.rival_room().match_id().find(m.id) else { return Ok(None) };
    if ctx.db.departed().by_room_user().filter((m.id, ctx.sender())).next().is_some() {
        return Err("already left this round".into());
    }
    let field = players_in(ctx, m.id);
    let replace = field.iter().filter(|p| synthetic(p.identity) && (!room.bot_coop || p.team == 1))
        .max_by_key(|p| p.identity.to_be_byte_array()[31]);
    if let Some(mp) = replace {
        remove_seat(ctx, mp.id);
        return Ok(Some(vacancy(mp)));
    }
    if room.bot_coop { return Err("co-op team is full".into()); }
    Ok(None)
}

pub fn vacate(ctx: &ReducerContext, m: &GameMatch, mp: &MatchPlayer) -> bool {
    let Some(room) = ctx.db.rival_room().match_id().find(m.id) else { return false };
    if matches!(m.state, MatchState::Results | MatchState::Finished)
        || (royale::survival(&m.mode_id) && m.state == MatchState::Live) {
        return false;
    }
    if m.mode_id == duos::ID && m.state == MatchState::Countdown {
        // Preserve the original partner and start instead of respawning across
        // the map when a human leaves during the three-second grid countdown.
        let pose = ctx.db.car_state().mp_id().find(mp.id);
        remove_seat(ctx, mp.id);
        let roster = players_in(ctx, m.id);
        let slot = (0..m.max_players as u8).find(|&i| !roster.iter().any(|p| p.identity == identity(i))).unwrap();
        let bot = insert_bot(ctx, m, slot, mp.team, 0);
        if let Some(c) = pose {
            let id = map_of(m).spawns.iter().find(|s| s.id == mp.spawn_id).map_or("", |s| s.id);
            let spawn = maps::SpawnInfo { id, group: "ffa", pos: car_pos(&c) };
            let yaw = 2. * c.qy.atan2(c.qw);
            place_car(ctx, m, bot, &spawn, yaw, rules::SPAWN_SHIELD_S);
        }
        return true;
    }
    if m.state != MatchState::Lobby {
        ctx.db.departed().insert(Departed { mp_id: mp.id, match_id: m.id, identity: mp.identity });
    }
    remove_seat(ctx, mp.id);
    fill(ctx, m, &room, Some(vacancy(mp)));
    true
}

pub fn unseat(ctx: &ReducerContext, id: u64) {
    ctx.db.pilot().mp_id().delete(id);
    ctx.db.absent().mp_id().delete(id);
}

pub fn elect(ctx: &ReducerContext, m: &GameMatch) {
    if !matches!(m.state, MatchState::Lobby | MatchState::Countdown | MatchState::Live)
        || ctx.db.rival_room().match_id().find(m.id).is_none() { return; }
    let rows = players_in(ctx, m.id);
    if let Some(next) = rows.iter().filter(|p| !synthetic(p.identity) && p.connected).min_by_key(|p| p.id) {
        if next.identity == m.host { return; }
        if let Ok(current) = get_match(ctx, m.id) {
            ctx.db.game_match().id().update(GameMatch { host: next.identity, ..current });
        }
    }
}

pub fn disconnected(ctx: &ReducerContext, mid: u64) {
    if ctx.db.rival_room().match_id().find(mid).is_none() { return; }
    let Ok(m) = get_match(ctx, mid) else { return };
    if !matches!(m.state, MatchState::Lobby | MatchState::Countdown | MatchState::Live) { return; }
    let Some(mp) = ctx.db.match_player().by_match_identity().filter((mid, ctx.sender())).next() else { return };
    let mut brain = new_pilot(mp.id, mid, (mp.id % DRIVERS.len() as u64) as u8, m.seed ^ mp.id);
    brain.take_over_at = at_plus(ctx.timestamp, 5.);
    unseat(ctx, mp.id);
    ctx.db.pilot().insert(brain);
    ctx.db.absent().insert(Absent {
        mp_id: mp.id, match_id: mid, deadline: at_plus(ctx.timestamp, 60.),
    });
    if m.state == MatchState::Lobby {
        ctx.db.match_player().id().update(MatchPlayer { ready: false, ..mp });
    }
    elect(ctx, &m);
}

pub fn resume(ctx: &ReducerContext, mp: &MatchPlayer) {
    if ctx.db.absent().mp_id().delete(mp.id) {
        // Return the lead to the oldest connected human. In particular a
        // temporary P1 outage must not leave their guest hosting the rematch.
        if let Ok(m) = get_match(ctx, mp.match_id) { elect(ctx, &m); }
        ctx.db.pilot().mp_id().delete(mp.id);
        if let Some(c) = ctx.db.car_state().mp_id().find(mp.id) {
            ctx.db.car_state().mp_id().update(CarState { correction_seq: c.correction_seq + 1, ..c });
        }
    }
}

// No background AI when the last socket is gone. An offline lobby owner
// cannot strand the remaining players indefinitely behind an unready seat.
pub fn expire(ctx: &ReducerContext) {
    let mut budget = LOBBY_CLEANUPS_PER_TICK;
    for a in ctx.db.absent().deadline().filter(..=ctx.timestamp).collect::<Vec<_>>() {
        if budget == 0 { break; }
        let Ok(m) = get_match(ctx, a.match_id) else { continue };
        if !matches!(m.state, MatchState::Lobby | MatchState::Live) { continue; }
        let rows = players_in(ctx, m.id);
        if !rows.iter().any(|p| !synthetic(p.identity) && p.connected) {
            if ctx.db.absent().match_id().filter(m.id).all(|r| r.deadline <= ctx.timestamp) {
                finish_match(ctx, m);
                budget -= 1;
            }
        } else if m.state == MatchState::Lobby {
            if let Some(p) = rows.iter().find(|p| p.id == a.mp_id && !p.connected) {
                if let Some(user) = ctx.db.player().identity().find(p.identity).filter(|p| p.current_match == Some(m.id)) {
                    ctx.db.player().identity().update(Player { current_match: None, ..user });
                }
                vacate(ctx, &m, p);
                budget -= 1;
            }
        }
    }
}

pub fn reset(ctx: &ReducerContext, id: u64) {
    if let Some(p) = ctx.db.pilot().mp_id().find(id) {
        ctx.db.pilot().mp_id().update(Pilot {
            grudge: p.grudge, grudge_until: p.grudge_until, take_over_at: p.take_over_at,
            ..new_pilot(id, p.match_id, p.driver, p.seed)
        });
    }
}

pub fn controlled(ctx: &ReducerContext, id: u64) -> bool {
    ctx.db.pilot().mp_id().find(id).is_some_and(|p| p.take_over_at <= ctx.timestamp)
}

pub fn grudge(ctx: &ReducerContext, id: u64, attacker: u64) {
    if id == attacker { return; }
    if let Some(p) = ctx.db.pilot().mp_id().find(id) {
        ctx.db.pilot().mp_id().update(Pilot {
            grudge: attacker, grudge_until: at_plus(ctx.timestamp, 8.), ..p
        });
    }
}

pub fn warn(ctx: &ReducerContext, fire: &FireEvent) {
    let Some(target) = fire.target_mp else { return };
    if !matches!(fire.weapon.as_str(), "homing" | "rocket" | "freeze" | "power") { return; }
    let Some(p) = ctx.db.pilot().mp_id().find(target).filter(|p| p.match_id == fire.match_id) else { return };
    let Some(car) = ctx.db.car_state().mp_id().find(target) else { return };
    let dir = [fire.dx, fire.dy, fire.dz];
    let gap = rules::sub(car_pos(&car), [fire.ox, fire.oy, fire.oz]);
    if rules::dot(gap, dir) < 0.83 * rules::dist(gap, [0.; 3]) { return; }
    let sign = if fire.id % 2 == 0 { 1. } else { -1. };
    ctx.db.pilot().mp_id().update(Pilot {
        evade: [dir[2] * sign, 0., -dir[0] * sign].into(), evade_until: at_plus(ctx.timestamp, 0.65), ..p
    });
}

pub fn stop(ctx: &ReducerContext, id: u64) -> bool {
    if ctx.db.rival_room().match_id().find(id).is_none() { return false; }
    ctx.db.rival_clock().match_id().delete(id);
    ctx.db.pilot().match_id().delete(id);
    ctx.db.absent().match_id().delete(id);
    ctx.db.departed().by_room_user().delete(id);
    rival_combat::clear(ctx, id);
    rival_hazards::clear(ctx, id);
    true
}

pub fn close(ctx: &ReducerContext, id: u64) {
    if stop(ctx, id) {
        clear_credit(ctx, id);
        ctx.db.rival_room().match_id().delete(id);
    }
}

fn schedule(ctx: &ReducerContext, match_id: u64, step: u32, delay: f32) {
    ctx.db.rival_clock().insert(RivalClock {
        scheduled_id: 0, scheduled_at: ScheduleAt::Time(at_plus(ctx.timestamp, delay)), match_id, step,
    });
}

pub fn start(ctx: &ReducerContext, id: u64) {
    if ctx.db.rival_room().match_id().find(id).is_some() { schedule(ctx, id, 0, 0.1); }
}

fn difficulty(tier: u8, margin: i32, humans: i32) -> f32 {
    let offset = (margin as f32 / humans.max(1) as f32 * 0.04).clamp(-0.14, 0.14);
    [0.20, 0.50, 0.80][tier as usize] + offset
}

fn loot(ctx: &ReducerContext, id: u64, prev: Vec3, pos: Vec3, pads: &[PickupPad], drops: &[SalvageDrop]) {
    // Never sweep a recovery teleport. Height must be checked *before*
    // choosing a pad, otherwise a pad underneath a bridge masks the top one.
    let start = if rules::dist(prev, pos) <= 12.0 { prev } else { pos };
    if let Some(p) = pads.iter().find(|p| rules::crosses_pad(start, pos, [p.x, p.y, p.z], &p.kind)) {
        if let (Ok(me), Some(pad)) = (get_mp(ctx, id), ctx.db.pickup_pad().id().find(p.id)) {
            let _ = take_pad(ctx, me, pad);
        }
    }
    if let Some(drop) = drops.iter().find(|d| rules::dist(pos, [d.x, d.y, d.z]) <= rules::SALVAGE_REACH_M) {
        let Ok(me) = get_mp(ctx, id) else { return };
        if take_salvage(ctx, me, drop.id).is_ok() {
            let up = upgrades(ctx, id);
            let stat = if up.armor <= up.firepower { "armor" } else { "firepower" };
            if let Ok(me) = get_mp(ctx, id) { let _ = purchase(ctx, me, stat.into()); }
        }
    }
}

#[spacetimedb::reducer]
pub fn rival_tick(ctx: &ReducerContext, timer: RivalClock) -> Result<(), String> {
    require_scheduler(ctx)?;
    let id = timer.match_id;
    let Some(room) = ctx.db.rival_room().match_id().find(id) else { return Ok(()) };
    let m = get_match(ctx, id)?;
    if m.state != MatchState::Live { return Ok(()); }
    if !ctx.db.match_player().match_id().filter(id).any(|p| p.connected && !synthetic(p.identity)) {
        schedule(ctx, id, timer.step, 1.);
        return Ok(());
    }
    // A room filled entirely by real drivers needs no AI work. The one
    // low-frequency wake-up also checks for lingering server projectiles.
    if ctx.db.pilot().match_id().filter(id).next().is_none() && !rival_combat::in_flight(ctx, id) {
        schedule(ctx, id, timer.step, 0.5);
        return Ok(());
    }
    let active = armed(&m, ctx.timestamp);
    let mut primed = if active {
        signatures::primed(ctx, &room, timer.step)
    } else { Vec::new() };
    rival_hazards::advance(ctx, &m);
    if get_match(ctx, id)?.state != MatchState::Live { return Ok(()); }
    rival_combat::advance(ctx, &m);
    if get_match(ctx, id)?.state != MatchState::Live { return Ok(()); }
    let mut margin = 0;
    let mut count = 0;
    let field: Vec<_> = players_in(ctx, id).into_iter().filter_map(|mp| {
        if mp.connected && !synthetic(mp.identity) {
            margin += mp.kills as i32 - mp.deaths as i32;
            count += 1;
        }
        if !(mp.alive || (m.mode_id == duos::ID && mp.respawn_at.is_some())) { return None; }
        ctx.db.car_state().mp_id().find(mp.id).map(|c| (mp, c))
    }).collect();
    let skill = difficulty(room.bot_skill, margin, count);
    let pads: Vec<_> = if active {
        ctx.db.pickup_pad().match_id().filter(id).filter(|p| p.ready).collect()
    } else { Vec::new() };
    let drops: Vec<_> = ctx.db.salvage_drop().match_id().filter(id).collect();
    for (me, prev) in &field {
        if !me.alive || (me.connected && !synthetic(me.identity)) { continue; }
        if field.len() > 12 && (timer.step as u64 + me.id) % 2 == 0
            && !field.iter().any(|(p, c)| p.connected && !synthetic(p.identity)
                && rules::dist_xz(car_pos(prev), car_pos(c)) < 120.) { continue; }
        let Some(mut brain) = ctx.db.pilot().mp_id().find(me.id) else { continue };
        if brain.take_over_at > ctx.timestamp { continue; }
        let mut c = prev.clone();
        let dt = secs_between(c.updated_at.max(m.state_changed_at), ctx.timestamp).clamp(0., 0.25);
        let target = rival_brain::drive(&m, ctx.timestamp, dt, me, &mut c, &mut brain, &field, &pads, skill);
        let driver = brain.driver;
        ctx.db.pilot().mp_id().update(brain);
        c.updated_at = ctx.timestamp;
        let c = ctx.db.car_state().mp_id().update(c);
        if !active { continue; }
        loot(ctx, me.id, car_pos(prev), car_pos(&c), &pads, &drops);
        if let Some(index) = primed.iter().position(|s| s.mp_id == me.id) {
            signatures::consider(ctx, &m, me, &c, &field, primed.swap_remove(index));
        }
        if let Some((victim, car)) = field.iter().find(|(p, _)| Some(p.id) == target) {
            rival_combat::attack(ctx, &m, me, &c, victim, car, driver, skill);
        }
    }
    schedule(ctx, id, timer.step + 1, 0.1);
    Ok(())
}

// Fixed-width columns avoid allocating variable-length arrays in a hot table.
#[derive(SpacetimeType, Clone, Copy)]
pub struct Point { x: f32, y: f32, z: f32 }
impl From<Vec3> for Point {
    fn from([x, y, z]: Vec3) -> Self { Self { x, y, z } }
}
impl From<Point> for Vec3 {
    fn from(p: Point) -> Self { [p.x, p.y, p.z] }
}

// A substitute can defend a teammate or affect the standings. Its eliminations
// while the player is disconnected do not earn the account personal kill XP.
#[spacetimedb::table(accessor = substitute_score)]
struct SubstituteScore {
    #[primary_key]
    mp_id: u64,
    #[index(btree)]
    match_id: u64,
    kills: u32,
}

pub fn substitute_kill(ctx: &ReducerContext, p: &MatchPlayer) {
    let table = ctx.db.substitute_score();
    if let Some(row) = table.mp_id().find(p.id) {
        table.mp_id().update(SubstituteScore { kills: row.kills + 1, ..row });
    } else {
        table.insert(SubstituteScore { mp_id: p.id, match_id: p.match_id, kills: 1 });
    }
}

pub fn personal_kills(ctx: &ReducerContext, p: &MatchPlayer) -> u32 {
    let auto = ctx.db.substitute_score().mp_id().find(p.id).map_or(0, |s| s.kills);
    p.kills.saturating_sub(auto)
}

pub fn clear_credit(ctx: &ReducerContext, id: u64) {
    ctx.db.substitute_score().match_id().delete(id);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn host_bounds_and_cooperative_capacity() {
        assert!(valid(32, 32, 2, false, "royale"));
        for n in 0..=33 {
            assert_eq!(valid(n, 32, 1, false, duos::ID), (4..=32).contains(&n) && n % 2 == 0);
        }
        assert!(!valid(8, 16, 0, true, duos::ID));
        assert!(!valid(32, 16, 2, false, "royale"));
        assert!(!valid(4, 8, 0, true, "deathmatch"));
        for n in 0..12 {
            assert_eq!(valid(n, 8, 1, true, "team_deathmatch"), matches!(n, 4 | 6 | 8));
        }
    }

    #[test]
    fn driver_slots_never_overlap_normal_identities() {
        for i in 0..32 {
            let id = identity(i);
            assert!(synthetic(id));
            assert_eq!(id.to_be_byte_array()[31], i);
            let mut other = id.to_be_byte_array();
            other[0] = 0xc2;
            assert!(!synthetic(Identity::from_be_byte_array(other)));
        }
    }

    #[test]
    fn adaptation_cannot_erase_the_host_choice() {
        assert_eq!(difficulty(1, 0, 0), 0.5);
        assert_eq!(difficulty(1, 2, 2), difficulty(1, 1, 1));
        for tier in 0..2 {
            assert!(difficulty(tier, 100, 1) < difficulty(tier + 1, -100, 1));
            assert!(difficulty(tier, -1, 1) < difficulty(tier, 1, 1));
        }
    }
}
