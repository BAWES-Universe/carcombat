//! Junkyard Heat (carcombat) SpacetimeDB module.
//!
//! Authority (docs/MULTIPLAYER-PLAN.md): each client owns its own car's movement and reports it
//! with `update_car_state`; the server sanity-checks speed / teleports and owns everything that
//! decides a match: hits, damage, kills, score, pickups, salvage, respawns and the match clock.
//! See server/README.md for the client contract.

pub mod map_data;
pub mod maps;
pub mod objects;
pub mod rules;
mod roster;
mod signatures;
mod accounts;
mod royale;
mod duos;
mod grid;
mod mg_history;
mod rivals;
mod rival_brain;
mod rival_combat;
mod napalm;
mod rival_nav;
mod rival_hazards;
mod traffic;
mod launch;
mod heatball;
mod heatball_physics;

use rivals::rival_room;
use rules::{MoveVerdict, Outcome, Standing, Vec3};
use spacetimedb::{Identity, ReducerContext, ScheduleAt, SpacetimeType, Table, Timestamp};

// =============================================================================================
// Types
// =============================================================================================

#[derive(SpacetimeType, Clone, Copy, Debug, PartialEq, Eq)]
pub enum MatchState {
    Lobby,
    Countdown,
    Live,
    Results,
    Finished,
}

#[derive(SpacetimeType, Clone, Copy, Debug, PartialEq, Eq)]
pub enum TimerKind {
    CountdownDone,
    TimeLimit,
    ResultsDone,
}

// =============================================================================================
// Persistent tables (survive matches)
// =============================================================================================

#[spacetimedb::table(accessor = player, public)]
pub struct Player {
    #[primary_key]
    pub identity: Identity,
    pub name: String,
    pub online: bool,
    pub xp: u64,
    pub level: u32,
    /// Match this player is in (lobby..results), if any.
    pub current_match: Option<u64>,
    pub equipped_paint: String,
    pub created_at: Timestamp,
}

/// Persistent cosmetic unlocks (XP levels). Cosmetics only: they never change car performance.
#[spacetimedb::table(accessor = unlock, public,
    index(accessor = by_owner_item, btree(columns = [owner, item_id])))]
pub struct Unlock {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub owner: Identity,
    pub item_id: String,
    pub unlocked_at: Timestamp,
}

// =============================================================================================
// Match tables
// =============================================================================================

#[spacetimedb::table(accessor = game_match, public)]
pub struct GameMatch {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    pub map_id: String,
    pub mode_id: String,
    #[index(btree)]
    pub state: MatchState,
    pub host: Identity,
    /// Shared seed for anything clients must agree on (cosmetic randomness, map dressing).
    pub seed: u64,
    pub kill_target: u32,
    pub time_limit_s: u32,
    pub min_players: u32,
    pub max_players: u32,
    pub created_at: Timestamp,
    pub state_changed_at: Timestamp,
    /// Countdown: when it goes live. Live: when the clock runs out. Results: when it closes.
    pub phase_ends_at: Option<Timestamp>,
    pub winner_mp: Option<u64>,
    pub winner_team: Option<u8>,
}

#[spacetimedb::table(accessor = match_player, public,
    index(accessor = by_match_identity, btree(columns = [match_id, identity])))]
pub struct MatchPlayer {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub identity: Identity,
    pub name: String,
    /// 0 = free for all, 1 / 2 = team A / B, 1..16 in Dust Crown Duos.
    pub team: u8,
    pub car_variant: String,
    pub ready: bool,
    pub connected: bool,
    pub alive: bool,
    pub health: f32,
    pub heat: f32,
    pub kills: u32,
    pub deaths: u32,
    pub score: i32,
    pub salvage: u32,
    pub ammo_homing: u32,
    pub ammo_napalm: u32,
    pub ammo_power: u32,
    pub ammo_mines: u32,
    pub ammo_freeze: u32,
    pub shield_until: Timestamp,
    pub frozen_until: Timestamp,
    pub respawn_at: Option<Timestamp>,
    pub spawn_id: String,
    pub last_mg_at: Timestamp,
    pub last_rocket_at: Timestamp,
    pub last_special_at: Timestamp,
    pub last_ram_at: Timestamp,
}

/// Owner-reported car pose, validated. Remote clients interpolate this ~100 ms behind.
#[derive(Clone)]
#[spacetimedb::table(accessor = car_state, public)]
pub struct CarState {
    /// = match_player.id
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub owner: Identity,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub qx: f32,
    pub qy: f32,
    pub qz: f32,
    pub qw: f32,
    pub vx: f32,
    pub vy: f32,
    pub vz: f32,
    /// Client's own physics tick of the last accepted update (stale ticks are dropped).
    pub client_tick: u32,
    pub updated_at: Timestamp,
    /// Bumped on every server teleport (spawn / respawn). Owner must snap to the pose when it changes.
    pub spawn_seq: u32,
    /// Bumped whenever the server clamped or rejected an update. Owner must snap when it changes.
    pub correction_seq: u32,
}

#[spacetimedb::table(accessor = pickup_pad, public)]
pub struct PickupPad {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    /// Stable map pad id (MapDef.pads[].id), e.g. "power_1".
    pub pad_id: String,
    pub kind: String,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub respawn_s: f32,
    pub ready: bool,
    pub respawn_at: Option<Timestamp>,
    pub last_taken_by: Option<u64>,
}

/// One trigger pull (MG burst, rocket, special). Other clients render the projectile from it.
#[spacetimedb::table(accessor = fire_event, public,
    index(accessor = by_shooter_shot, btree(columns = [shooter_mp, shot_id])))]
pub struct FireEvent {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub shooter_mp: u64,
    /// Client-chosen id, unique per shooter per match; report_hit refers to it.
    pub shot_id: u32,
    pub weapon: String,
    pub ox: f32,
    pub oy: f32,
    pub oz: f32,
    pub dx: f32,
    pub dy: f32,
    pub dz: f32,
    pub target_mp: Option<u64>,
    #[index(btree)]
    pub fired_at: Timestamp,
}

/// Private: damage already dealt per (fire event, victim), enforces the per-victim cap.
#[spacetimedb::table(accessor = hit_ledger,
    index(accessor = by_fire_victim, btree(columns = [fire_id, victim_mp])))]
pub struct HitLedger {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    pub fire_id: u64,
    pub victim_mp: u64,
    pub dealt: f32,
}

#[spacetimedb::table(accessor = damage_event, public)]
pub struct DamageEvent {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub attacker_mp: Option<u64>,
    pub victim_mp: u64,
    pub weapon: String,
    pub amount: f32,
    #[index(btree)]
    pub at: Timestamp,
}

#[spacetimedb::table(accessor = kill_event, public)]
pub struct KillEvent {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub killer_mp: Option<u64>,
    pub victim_mp: u64,
    pub weapon: String,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub at: Timestamp,
}

/// Salvage dropped by a wreck (Vigilante 8 style). First car to reach it collects it.
#[spacetimedb::table(accessor = salvage_drop, public)]
pub struct SalvageDrop {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub amount: u32,
    pub dropped_at: Timestamp,
}

/// In-match upgrades bought with salvage. Keyed by match_player, so they reset every match.
#[spacetimedb::table(accessor = car_upgrade, public)]
pub struct CarUpgrade {
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub armor: u8,
    pub speed: u8,
    pub firepower: u8,
}

// =============================================================================================
// Schedules
// =============================================================================================

#[spacetimedb::table(accessor = match_timer, scheduled(match_timer_fire))]
pub struct MatchTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    pub match_id: u64,
    pub kind: TimerKind,
}

/// A map's destructible landmark or hazard zone in one match (step 8). The server owns the
/// state; clients replay it. `key` = node path under the map's world node (maps::ObjInfo).
#[spacetimedb::table(accessor = map_object, public)]
pub struct MapObject {
    #[primary_key]
    #[auto_inc]
    pub id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub key: String,
    /// objects::DESTRUCTIBLE / objects::HAZARD
    pub kind: u8,
    pub hp: f32,
    /// Destructible: INTACT / BROKEN. Hazard: IDLE / WARN / ACTIVE / COOLDOWN.
    pub state: u8,
    pub changed_at: Timestamp,
    /// When the current state ends (restore / next hazard phase), if it does.
    pub until: Option<Timestamp>,
    /// Who broke / triggered it (kill credit for its damage).
    pub by_mp: Option<u64>,
    /// Bumped on every state change; timers carry it so stale ones do nothing.
    pub seq: u32,
}

#[spacetimedb::table(accessor = object_timer, scheduled(object_timer_fire))]
pub struct ObjectTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    pub object_row: u64,
    pub seq: u32,
}

#[spacetimedb::table(accessor = pad_timer, scheduled(pad_respawn))]
pub struct PadTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    pub pad_row: u64,
}

#[spacetimedb::table(accessor = respawn_timer, scheduled(respawn_car))]
pub struct RespawnTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
    pub mp_id: u64,
}

#[spacetimedb::table(accessor = housekeeping_timer, scheduled(housekeeping))]
pub struct HousekeepingTimer {
    #[primary_key]
    #[auto_inc]
    pub scheduled_id: u64,
    pub scheduled_at: ScheduleAt,
}

// =============================================================================================
// Helpers
// =============================================================================================

fn us(t: Timestamp) -> i64 { t.to_micros_since_unix_epoch() }
fn at_plus(t: Timestamp, secs: f32) -> Timestamp {
    Timestamp::from_micros_since_unix_epoch(us(t) + (secs as f64 * 1_000_000.0) as i64)
}
fn secs_between(a: Timestamp, b: Timestamp) -> f32 { ((us(b) - us(a)) as f64 / 1_000_000.0) as f32 }
fn epoch() -> Timestamp { Timestamp::from_micros_since_unix_epoch(0) }

/// The rollout is part of Live, so movement works normally. Gate each
/// combat/loot reducer against the same authoritative clock as the storm.
fn armed(m: &GameMatch, now: Timestamp) -> bool {
    let truce = if royale::survival(&m.mode_id) { royale::profile(&m.map_id).truce } else { 12.0 };
    secs_between(m.state_changed_at, now) >= truce
}

fn require_armed(ctx: &ReducerContext, m: &GameMatch) -> Result<(), String> {
    if m.mode_id == heatball::ID { return Err("Heatball has no weapons".into()); }
    if !armed(m, ctx.timestamp) {
        return Err("opening truce".into());
    }
    Ok(())
}

fn require_scheduler(ctx: &ReducerContext) -> Result<(), String> {
    if ctx.sender() != ctx.database_identity() {
        return Err("scheduled reducer: not callable by clients".into());
    }
    Ok(())
}

fn get_match(ctx: &ReducerContext, id: u64) -> Result<GameMatch, String> {
    ctx.db.game_match().id().find(id).ok_or_else(|| format!("no match {id}"))
}

fn my_mp(ctx: &ReducerContext, match_id: u64) -> Result<MatchPlayer, String> {
    if rivals::synthetic(ctx.sender()) { return Err("reserved identity".into()); }
    ctx.db.match_player().by_match_identity().filter((match_id, &ctx.sender())).next()
        .filter(|mp| mp.connected || (ctx.db.rival_room().match_id().find(match_id).is_none()
            && active_player(ctx, mp).is_some()))
        .ok_or_else(|| "you are not in this match".to_string())
}

fn active_player(ctx: &ReducerContext, mp: &MatchPlayer) -> Option<Player> {
    ctx.db.player().identity().find(mp.identity).filter(|p| p.current_match == Some(mp.match_id))
}

fn get_mp(ctx: &ReducerContext, id: u64) -> Result<MatchPlayer, String> {
    ctx.db.match_player().id().find(id).ok_or_else(|| format!("no match_player {id}"))
}

fn car_pos(c: &CarState) -> Vec3 { [c.x, c.y, c.z] }
fn car_vel(c: &CarState) -> Vec3 { [c.vx, c.vy, c.vz] }

fn upgrades(ctx: &ReducerContext, mp_id: u64) -> CarUpgrade {
    ctx.db.car_upgrade().mp_id().find(mp_id)
        .unwrap_or(CarUpgrade { mp_id, match_id: 0, armor: 0, speed: 0, firepower: 0 })
}

fn players_in(ctx: &ReducerContext, match_id: u64) -> Vec<MatchPlayer> {
    ctx.db.match_player().match_id().filter(match_id).collect()
}

fn standing(p: &MatchPlayer) -> Standing {
    Standing { mp_id: p.id, team: p.team, kills: p.kills, deaths: p.deaths, score: p.score, health: p.health }
}

fn standings(ctx: &ReducerContext, match_id: u64) -> Vec<Standing> {
    players_in(ctx, match_id).iter().map(standing).collect()
}

fn mode_of(m: &GameMatch) -> &'static dyn rules::ModeRules {
    rules::mode(&m.mode_id).expect("match has a validated mode")
}

fn map_of(m: &GameMatch) -> &'static maps::MapInfo {
    maps::find(&m.map_id).expect("match has a validated map")
}

fn schedule_match_timer(ctx: &ReducerContext, match_id: u64, kind: TimerKind, at: Timestamp) {
    ctx.db.match_timer().insert(MatchTimer { scheduled_id: 0, scheduled_at: ScheduleAt::Time(at), match_id, kind });
}

fn set_state(ctx: &ReducerContext, m: GameMatch, state: MatchState, phase_ends_at: Option<Timestamp>) -> GameMatch {
    if m.state == MatchState::Lobby && state != MatchState::Lobby {
        launch::unlist(ctx, m.id);
    } else if state == MatchState::Lobby && m.state != MatchState::Lobby {
        launch::list(ctx, &m);
    }
    ctx.db.game_match().id().update(GameMatch { state, state_changed_at: ctx.timestamp, phase_ends_at, ..m })
}

fn ensure_player(ctx: &ReducerContext) -> Player {
    if let Some(p) = ctx.db.player().identity().find(ctx.sender()) {
        return p;
    }
    let hex = ctx.sender().to_hex().to_string();
    let p = ctx.db.player().insert(Player {
        identity: ctx.sender(),
        name: format!("Driver-{}", &hex[hex.len() - 4..]),
        online: true,
        xp: 0,
        level: 1,
        current_match: None,
        equipped_paint: "paint_stock".into(),
        created_at: ctx.timestamp,
    });
    grant_unlocks(ctx, ctx.sender(), 1);
    p
}

fn grant_unlocks(ctx: &ReducerContext, who: Identity, level: u32) {
    for item in rules::unlocks_up_to(level) {
        let item = item.to_string();
        if ctx.db.unlock().by_owner_item().filter((&who, &item)).next().is_none() {
            ctx.db.unlock().insert(Unlock { id: 0, owner: who, item_id: item, unlocked_at: ctx.timestamp });
        }
    }
}

// =============================================================================================
// Lifecycle
// =============================================================================================

#[spacetimedb::reducer(init)]
pub fn init(ctx: &ReducerContext) {
    ctx.db.housekeeping_timer().insert(HousekeepingTimer {
        scheduled_id: 0,
        scheduled_at: ScheduleAt::Interval(std::time::Duration::from_secs(5).into()),
    });
}

#[spacetimedb::reducer(client_connected)]
pub fn on_connect(ctx: &ReducerContext) -> Result<(), String> {
    accounts::connect(ctx)?;
    let p = ensure_player(ctx);
    if let Some(mid) = p.current_match {
        if let Some(mp) = ctx.db.match_player().by_match_identity().filter((mid, &ctx.sender())).next() {
            if !mp.connected {
                let mp = ctx.db.match_player().id().update(MatchPlayer { connected: true, ..mp });
                rivals::resume(ctx, &mp);
            }
        }
    }
    if !p.online {
        ctx.db.player().identity().update(Player { online: true, ..p });
    }
    Ok(())
}

/// Keep the car and seat on disconnect. Only pre-game lobbies have a reconnect
/// deadline. Once countdown starts, the normal match timers own the lifecycle.
#[spacetimedb::reducer(client_disconnected)]
pub fn on_disconnect(ctx: &ReducerContext) {
    accounts::disconnect(ctx);
    if let Some(p) = ctx.db.player().identity().find(ctx.sender()) {
        if let Some(mid) = p.current_match {
            if let Some(mp) = ctx.db.match_player().by_match_identity().filter((mid, &ctx.sender())).next() {
                // Lobby poses are parked until spawn_grid overwrites them at countdown.
                // Use that existing timestamp so each seat gets its own grace period.
                if ctx.db.game_match().id().find(mid).is_some_and(|m| m.state == MatchState::Lobby) {
                    if let Some(c) = ctx.db.car_state().mp_id().find(mp.id) {
                        ctx.db.car_state().mp_id().update(CarState { updated_at: ctx.timestamp, ..c });
                    }
                }
                ctx.db.match_player().id().update(MatchPlayer { connected: false, ..mp });
                rivals::disconnected(ctx, mid);
            }
        }
        ctx.db.player().identity().update(Player { online: false, ..p });
    }
}

// =============================================================================================
// Profile / progression
// =============================================================================================

#[spacetimedb::reducer]
pub fn set_name(ctx: &ReducerContext, name: String) -> Result<(), String> {
    let n = traffic::clean_name(&name)?;
    let p = ensure_player(ctx);
    if p.name == n { return Ok(()); }
    if let Some(mid) = p.current_match {
        if let Ok(mp) = my_mp(ctx, mid) {
            ctx.db.match_player().id().update(MatchPlayer { name: n.clone(), ..mp });
        }
    }
    ctx.db.player().identity().update(Player { name: n, ..p });
    Ok(())
}

#[spacetimedb::reducer]
pub fn equip_cosmetic(ctx: &ReducerContext, item_id: String) -> Result<(), String> {
    traffic::check_key(&item_id)?;
    let p = ensure_player(ctx);
    if p.equipped_paint == item_id { return Ok(()); }
    if ctx.db.unlock().by_owner_item().filter((&ctx.sender(), &item_id)).next().is_none() {
        return Err(format!("{item_id} is not unlocked"));
    }
    ctx.db.player().identity().update(Player { equipped_paint: item_id, ..p });
    Ok(())
}

// =============================================================================================
// Lobby
// =============================================================================================

fn room_defaults(map: &maps::MapInfo, mode: &str) -> (u32, u32) {
    if mode == heatball::ID {
        (180, 4)
    } else if royale::survival(mode) {
        let profile = royale::profile(map.id);
        (profile.duration, profile.seats.min(royale::starts(map).len() as u32))
    } else {
        (rules::DEFAULT_TIME_LIMIT_S, rules::MAX_PLAYERS)
    }
}

/// Create a match and join it as host. kill_target / time_limit_s of 0 use the defaults.
#[spacetimedb::reducer]
pub fn create_match(ctx: &ReducerContext, map_id: String, mode_id: String, kill_target: u32,
                    time_limit_s: u32) -> Result<(), String> {
    accounts::admit(ctx, None)?;
    traffic::check_key(&map_id)?;
    traffic::check_key(&mode_id)?;
    let map = maps::find(&map_id).ok_or_else(|| format!("unknown map {map_id}"))?;
    let mode = rules::mode(&mode_id).ok_or_else(|| format!("mode {mode_id} is not implemented yet"))?;
    if !map.supports(mode.id()) && mode.id() != "deathmatch" {
        return Err(format!("map {map_id} has no data for {mode_id}"));
    }
    let p = ensure_player(ctx);
    if p.current_match.is_some() {
        return Err("leave your current match first".into());
    }
    launch::admit_host(ctx)?;
    let survival = royale::survival(mode.id());
    let sport = mode.id() == heatball::ID;
    let (default_duration, max_players) = room_defaults(map, mode.id());
    let m = ctx.db.game_match().insert(GameMatch {
        id: 0,
        map_id,
        mode_id,
        state: MatchState::Lobby,
        host: ctx.sender(),
        seed: ctx.random::<u64>(),
        kill_target: if sport { heatball::GOALS } else if survival { 0 } else if kill_target == 0 { rules::DEFAULT_KILL_TARGET } else { kill_target.min(100) },
        time_limit_s: if time_limit_s == 0 { default_duration } else { time_limit_s.clamp(10, 3600) },
        min_players: if mode.id() == duos::ID { 4 } else { 2 },
        max_players,
        created_at: ctx.timestamp,
        state_changed_at: ctx.timestamp,
        phase_ends_at: None,
        winner_mp: None,
        winner_team: None,
    });
    for pad in map.pads {
        if sport && pad.kind != "heat" { continue; }
        ctx.db.pickup_pad().insert(PickupPad {
            id: 0, match_id: m.id, pad_id: pad.id.into(), kind: pad.kind.into(),
            x: pad.pos[0], y: pad.pos[1], z: pad.pos[2], respawn_s: if sport { 5.0 } else { pad.respawn_s },
            ready: true, respawn_at: None, last_taken_by: None,
        });
    }
    for o in map.objects {
        let kind = if o.kind == "hazard" { objects::HAZARD } else { objects::DESTRUCTIBLE };
        ctx.db.map_object().insert(MapObject {
            id: 0, match_id: m.id, key: o.key.into(), kind, hp: o.max_hp, state: 0,
            changed_at: ctx.timestamp, until: None, by_mp: None, seq: 0,
        });
    }
    launch::list(ctx, &m);
    seat(ctx, &m, p, None)
}

#[spacetimedb::reducer]
pub fn join_match(ctx: &ReducerContext, match_id: u64) -> Result<(), String> {
    accounts::admit(ctx, Some(match_id))?;
    let m = get_match(ctx, match_id)?;
    if matches!(m.state, MatchState::Results | MatchState::Finished) {
        return Err("match is over".into());
    }
    let p = ensure_player(ctx);
    if p.current_match == Some(match_id) {
        return Ok(());
    }
    if p.current_match.is_some() {
        return Err("leave your current match first".into());
    }
    // Reconnecting identities keep their existing seat above, even as spectators.
    // A fresh seat or a second life by leaving and rejoining is never allowed.
    if royale::survival(&m.mode_id) && m.state != MatchState::Lobby {
        return Err("royale roster locked at countdown".into());
    }
    // The starting grid has already been populated. A late arrival can use
    // the regular drop-in spawn as soon as the countdown timer fires.
    if m.state == MatchState::Countdown {
        return Err("countdown in progress, retry when live".into());
    }
    let replaced = rivals::admit(ctx, &m)?;
    seat(ctx, &m, p, replaced)
}

fn seat(ctx: &ReducerContext, m: &GameMatch, p: Player, replaced: Option<(u8, i32)>) -> Result<(), String> {
    let mode = mode_of(m);
    let others = players_in(ctx, m.id);
    // After explicit leave, a Live row is reserved for the scoreboard. A duplicate
    // identity would make seat lookups ambiguous and give the player a fresh life.
    if others.iter().any(|mp| mp.identity == p.identity) {
        return Err("you already left this round".into());
    }
    if others.len() as u32 >= m.max_players {
        return Err("match is full".into());
    }
    let counts: Vec<u32> = (1..=mode.teams()).map(|t| others.iter().filter(|o| o.team == t).count() as u32).collect();
    let (team, score) = replaced.unwrap_or_else(|| (rules::pick_team(mode.teams(), &counts), 0));
    accounts::seated(ctx, m.id);
    let mp = insert_seat(ctx, m, ctx.sender(), p.name.clone(), team, "balanced", score);
    ctx.db.player().identity().update(Player { current_match: Some(m.id), ..p });
    duos::pair(ctx, m);
    if m.state == MatchState::Live {
        spawn(ctx, m, mp);
    }
    Ok(())
}

fn insert_seat(ctx: &ReducerContext, m: &GameMatch, identity: Identity, name: String,
               team: u8, variant: &str, score: i32) -> MatchPlayer {
    let mp = ctx.db.match_player().insert(MatchPlayer {
        id: 0, match_id: m.id, identity, name, team,
        car_variant: variant.into(), ready: rivals::synthetic(identity), connected: true, alive: false,
        health: rules::MAX_HEALTH, heat: rules::MAX_HEAT, kills: 0, deaths: 0, score, salvage: 0,
        ammo_homing: 0, ammo_napalm: 0, ammo_power: 0, ammo_mines: 0, ammo_freeze: 0,
        shield_until: epoch(), frozen_until: epoch(), respawn_at: None, spawn_id: String::new(),
        last_mg_at: epoch(), last_rocket_at: epoch(), last_special_at: epoch(), last_ram_at: epoch(),
    });
    ctx.db.car_upgrade().insert(CarUpgrade { mp_id: mp.id, match_id: m.id, armor: 0, speed: 0, firepower: 0 });
    ctx.db.car_state().insert(CarState {
        mp_id: mp.id, match_id: m.id, owner: identity, x: 0.0, y: 0.0, z: 0.0,
        qx: 0.0, qy: 0.0, qz: 0.0, qw: 1.0, vx: 0.0, vy: 0.0, vz: 0.0,
        client_tick: 0, updated_at: ctx.timestamp, spawn_seq: 0, correction_seq: 0,
    });
    mp
}

#[spacetimedb::reducer]
pub fn leave_match(ctx: &ReducerContext) -> Result<(), String> {
    let p = ensure_player(ctx);
    let Some(mid) = p.current_match else { return Ok(()) };
    // Clear the seat first: forfeiting can end a match and award XP in this transaction.
    ctx.db.player().identity().update(Player { current_match: None, ..p });
    if let Some(mp) = ctx.db.match_player().by_match_identity().filter((mid, &ctx.sender())).next() {
        let m = get_match(ctx, mid)?;
        if rivals::vacate(ctx, &m, &mp) {
            // A new seat gets a new id. Late packets cannot control the replacement.
        } else if matches!(m.state, MatchState::Lobby | MatchState::Countdown) {
            remove_seat(ctx, mp.id);
            if (royale::survival(&m.mode_id) || m.mode_id == heatball::ID) && m.state == MatchState::Countdown {
                let remaining = players_in(ctx, mid);
                if remaining.len() < m.min_players as usize || m.mode_id == duos::ID {
                    for other in remaining {
                        ctx.db.match_player().id().update(MatchPlayer { ready: false, alive: false, ..other });
                    }
                    set_state(ctx, m, MatchState::Lobby, None);
                }
            }
        } else if royale::survival(&m.mode_id) && m.state == MatchState::Live && (mp.alive || mp.respawn_at.is_some()) {
            // A deliberate forfeit takes a place like an elimination. A lost socket
            // instead leaves a real car in the world, subject to hits and the storm.
            let hp = mp.health;
            apply_damage_raw(ctx, &m, MatchPlayer { connected: false, ..mp }, None, "forfeit", hp);
        } else {
            // keep the row for the scoreboard; the car is gone
            signatures::unseat(ctx, mp.id);
            ctx.db.match_player().id().update(MatchPlayer { connected: false, alive: false, respawn_at: None, ..mp });
        }
    }
    if let Some(m) = ctx.db.game_match().id().find(mid) {
        let still_here = ctx.db.match_player().match_id().filter(mid).any(|mp| !rivals::synthetic(mp.identity) && active_player(ctx, &mp).is_some());
        if !still_here {
            finish_match(ctx, m);
        } else {
            rivals::elect(ctx, &m);
            duos::pair(ctx, &m);
            if m.state == MatchState::Live { check_win(ctx, mid); }
        }
    }
    Ok(())
}

fn remove_seat(ctx: &ReducerContext, mp_id: u64) {
    signatures::unseat(ctx, mp_id);
    rival_combat::unseat(ctx, mp_id);
    rivals::unseat(ctx, mp_id);
    duos::unseat(ctx, mp_id);
    mg_history::clear(ctx, mp_id);
    launch::clear_motion(ctx, mp_id);
    ctx.db.match_player().id().delete(mp_id);
    ctx.db.car_state().mp_id().delete(mp_id);
    ctx.db.car_upgrade().mp_id().delete(mp_id);
}

#[spacetimedb::reducer]
pub fn choose_car(ctx: &ReducerContext, match_id: u64, car_variant: String) -> Result<(), String> {
    traffic::check_key(&car_variant)?;
    if rules::car_chassis(&car_variant).is_none() {
        return Err(format!("unknown car {car_variant}"));
    }
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Lobby {
        return Err("cars are chosen in the lobby".into());
    }
    let mp = my_mp(ctx, match_id)?;
    if mp.car_variant != car_variant || mp.ready {
        ctx.db.match_player().id().update(MatchPlayer { car_variant, ready: false, ..mp });
    }
    Ok(())
}

/// Toggle ready. When everyone is ready and there are enough players, the countdown starts.
#[spacetimedb::reducer]
pub fn set_ready(ctx: &ReducerContext, match_id: u64, ready: bool) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Lobby {
        return Err("match is not in the lobby".into());
    }
    let mp = my_mp(ctx, match_id)?;
    if mp.ready != ready {
        ctx.db.match_player().id().update(MatchPlayer { ready, ..mp });
    }
    if !ready { return Ok(()); }
    let all = players_in(ctx, match_id);
    if m.mode_id == duos::ID && all.len() % 2 != 0 { return Ok(()); }
    if all.len() as u32 >= m.min_players && all.iter().all(|p| p.ready) {
        let go = at_plus(ctx.timestamp, rules::COUNTDOWN_S);
        let m = set_state(ctx, m, MatchState::Countdown, Some(go));
        spawn_grid(ctx, &m, all);
        schedule_match_timer(ctx, match_id, TimerKind::CountdownDone, go);
    }
    Ok(())
}

// =============================================================================================
// Match clock (scheduled)
// =============================================================================================

#[spacetimedb::reducer]
pub fn match_timer_fire(ctx: &ReducerContext, t: MatchTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    let Some(m) = ctx.db.game_match().id().find(t.match_id) else { return Ok(()) };
    match (t.kind, m.state) {
        (TimerKind::CountdownDone, MatchState::Countdown) => {
            // An abandoned countdown may already have been replaced by a new one.
            if m.phase_ends_at.map(ScheduleAt::Time) != Some(t.scheduled_at) {
                return Ok(());
            }
            if m.mode_id == heatball::ID {
                heatball::start(ctx, m);
                return Ok(());
            }
            let ends = at_plus(ctx.timestamp, m.time_limit_s as f32);
            let next = if royale::survival(&m.mode_id) { at_plus(ctx.timestamp, 1.0) } else { ends };
            set_state(ctx, m, MatchState::Live, Some(ends));
            rivals::start(ctx, t.match_id);
            schedule_match_timer(ctx, t.match_id, TimerKind::TimeLimit, next);
        }
        (TimerKind::TimeLimit, MatchState::Live) if royale::survival(&m.mode_id) => {
            if let ScheduleAt::Time(due) = t.scheduled_at {
                storm_tick(ctx, m, due);
            }
        }
        (TimerKind::TimeLimit, MatchState::Live) if m.mode_id == heatball::ID => {
            heatball::tick(ctx, m);
        }
        (TimerKind::TimeLimit, MatchState::Live) => {
            let outcome = mode_of(&m).time_up(&standings(ctx, m.id));
            end_match(ctx, m, outcome);
        }
        (TimerKind::ResultsDone, MatchState::Results) => finish_match(ctx, m),
        _ => {} // stale timer (match ended early, etc.)
    }
    Ok(())
}

/// One timer per live lobby. Anchor each tick to Live start so scheduling latency
/// does not accumulate. The storm uses the last server-accepted car position,
/// including cars that have stopped sending input or are trying to reconnect.
fn storm_tick(ctx: &ReducerContext, m: GameMatch, due: Timestamp) {
    let elapsed = secs_between(m.state_changed_at, due).round() as u32;
    let storm = royale::profile(&m.map_id).storm(m.seed, map_of(&m).bounds_radius, elapsed, m.time_limit_s);
    if m.mode_id == duos::ID { duos::rescues(ctx, &m, &storm); }
    let mut drivers: Vec<_> = players_in(ctx, m.id).into_iter().filter(|p| p.alive).collect();
    // A tie on the same storm tick eliminates the weakest first. The normal
    // kill path seals results immediately when a single car remains.
    drivers.sort_by(|a, b| royale::best_first(&standing(b), &standing(a)));
    let mut remaining = drivers.len();
    for driver in drivers {
        let Some(car) = ctx.db.car_state().mp_id().find(driver.id) else { continue };
        if storm.outside(car_pos(&car)) {
            // A previous squad wipe in this same tick can have credited
            // this driver for an earlier knock. Never overwrite that KO.
            let driver = if m.mode_id == duos::ID {
                get_mp(ctx, driver.id).unwrap_or(driver)
            } else { driver };
            let lethal = driver.health <= storm.damage;
            if lethal { remaining -= 1; }
            // Storm ignores armor and shield pads.
            apply_damage_raw(ctx, &m, driver, None, "storm", storm.damage);
            if remaining <= 1 || (lethal && m.mode_id == duos::ID &&
                get_match(ctx, m.id).is_ok_and(|row| row.state != MatchState::Live)) { return; }
        }
    }
    if elapsed >= m.time_limit_s {
        let outcome = mode_of(&m).time_up(&standings(ctx, m.id));
        end_match(ctx, m, outcome);
    } else {
        schedule_match_timer(ctx, m.id, TimerKind::TimeLimit, at_plus(due, 1.0));
    }
}

fn check_win(ctx: &ReducerContext, match_id: u64) {
    let Some(m) = ctx.db.game_match().id().find(match_id) else { return };
    if m.state != MatchState::Live {
        return;
    }
    if let Some(outcome) = mode_of(&m).check_win(&standings(ctx, m.id), m.kill_target) {
        end_match(ctx, m, outcome);
    }
}

fn end_match(ctx: &ReducerContext, m: GameMatch, outcome: Outcome) {
    let (winner_mp, winner_team) = match outcome {
        Outcome::Player(id) => (Some(id), None),
        Outcome::Team(t) => (None, Some(t)),
        Outcome::Draw => (None, None),
    };
    let live_at = m.state_changed_at;
    let close = at_plus(ctx.timestamp, rules::RESULTS_S);
    let m = ctx.db.game_match().id().update(GameMatch {
        state: MatchState::Results, state_changed_at: ctx.timestamp, phase_ends_at: Some(close),
        winner_mp, winner_team, ..m
    });
    let assisted = rivals::stop(ctx, m.id);
    // Persistent progress: XP is computed here, never from client-supplied numbers.
    let mut rows = players_in(ctx, m.id);
    if m.mode_id == duos::ID {
        duos::podium(&mut rows);
        duos::clear(ctx, m.id);
    } else if m.mode_id == royale::ID {
        // Most rounds have a single survivor. A timeout can leave several.
        rows.sort_by(|a, b| royale::best_first(&standing(a), &standing(b)));
        for (place, driver) in rows.iter_mut().filter(|p| p.alive).enumerate() {
            driver.score = -(place as i32 + 1);
        }
    }
    for mp in rows {
        let won = winner_mp == Some(mp.id) || (winner_team.is_some() && winner_team == Some(mp.team));
        if let Some(p) = ctx.db.player().identity().find(mp.identity)
            .filter(|p| (!assisted && m.mode_id != duos::ID) || (mp.connected && p.current_match == Some(m.id))) {
            let credited = if assisted { rivals::personal_kills(ctx, &mp) } else { mp.kills };
            let active = mp.connected && p.current_match == Some(m.id);
            let xp = p.xp + accounts::earned(ctx, p.identity, m.id, live_at,
                active, rules::match_xp(credited, won));
            let level = rules::level_for_xp(xp);
            if level > p.level {
                grant_unlocks(ctx, p.identity, level);
            }
            ctx.db.player().identity().update(Player { xp, level, ..p });
        }
        accounts::left(ctx, mp.identity, m.id);
        ctx.db.match_player().id().update(MatchPlayer { respawn_at: None, ..mp });
    }
    rivals::clear_credit(ctx, m.id);
    schedule_match_timer(ctx, m.id, TimerKind::ResultsDone, close);
}

/// Close a match: free the players and drop the per-match transient rows.
/// The match row, match_player rows (final scoreboard) and kill events stay as history.
fn finish_match(ctx: &ReducerContext, m: GameMatch) {
    let mid = m.id;
    rivals::close(ctx, mid);
    signatures::clear(ctx, mid);
    if m.mode_id == duos::ID { duos::clear(ctx, mid); }
    if m.mode_id == heatball::ID { heatball::close(ctx, mid); }
    let unplayed = matches!(m.state, MatchState::Lobby | MatchState::Countdown);
    if unplayed {
        // Every seat left before play. There is no round or score to retain.
        launch::unlist(ctx, mid);
        ctx.db.game_match().id().delete(mid);
    } else {
        set_state(ctx, m, MatchState::Finished, None);
    }
    for mp in players_in(ctx, mid) {
        // An earlier leaver may already be playing another round.
        if let Some(p) = active_player(ctx, &mp) {
            ctx.db.player().identity().update(Player { current_match: None, ..p });
        }
        mg_history::clear(ctx, mp.id);
        launch::clear_motion(ctx, mp.id);
    }
    if unplayed { ctx.db.match_player().match_id().delete(mid); }
    ctx.db.car_state().match_id().delete(mid);
    ctx.db.map_object().match_id().delete(mid);
    ctx.db.pickup_pad().match_id().delete(mid);
    ctx.db.salvage_drop().match_id().delete(mid);
    ctx.db.damage_event().match_id().delete(mid);
    ctx.db.car_upgrade().match_id().delete(mid);
    for f in ctx.db.fire_event().match_id().filter(mid).collect::<Vec<_>>() {
        delete_fire(ctx, f);
    }
}

fn delete_fire(ctx: &ReducerContext, fire: FireEvent) {
    let fire_id = fire.id;
    ctx.db.fire_event().id().delete(fire_id);
    ctx.db.hit_ledger().by_fire_victim().delete(fire_id);
    if fire.weapon == "napalm" { napalm::forget(ctx, fire_id); }
}

const LOBBY_GRACE_S: f32 = 180.0;
// After an outage, spread the writes for abandoned lobbies over multiple ticks.
// Each Wafra lobby alone carries 141 loot pads and up to 32 seats.
const LOBBY_CLEANUPS_PER_TICK: usize = 16;

/// Prune disconnected pre-game seats. The state index excludes live and historic
/// rounds. A reconnect restores connected, and another disconnect resets the clock.
fn expire_lobby_seats(ctx: &ReducerContext) {
    let cutoff = at_plus(ctx.timestamp, -LOBBY_GRACE_S);
    let lobbies = ctx.db.game_match().state().filter(MatchState::Lobby)
        .filter(|m| m.state_changed_at <= cutoff).collect::<Vec<_>>();
    let mut budget = LOBBY_CLEANUPS_PER_TICK;
    for m in lobbies {
        if ctx.db.rival_room().match_id().find(m.id).is_some() { continue; }
        let seats = players_in(ctx, m.id);
        let count = seats.len();
        let mut remaining = count;
        for mp in seats.into_iter().filter(|mp| !mp.connected) {
            if ctx.db.car_state().mp_id().find(mp.id).is_some_and(|c| c.updated_at > cutoff) {
                continue;
            }
            if let Some(p) = active_player(ctx, &mp) {
                ctx.db.player().identity().update(Player { current_match: None, ..p });
            }
            remove_seat(ctx, mp.id);
            remaining -= 1;
        }
        // Charge only rooms we modify, so long-lived connected lobbies never
        // crowd disconnected rooms out of the next sweep.
        if remaining == 0 {
            finish_match(ctx, m);
        } else if remaining == count {
            continue;
        } else {
            duos::pair(ctx, &m);
        }
        budget -= 1;
        if budget == 0 { break; }
    }
}

/// Every 5 s: prune old fire / damage events (the longest-lived shot is a 40 s mine).
#[spacetimedb::reducer]
pub fn housekeeping(ctx: &ReducerContext, _t: HousekeepingTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    launch::sweep(ctx);
    rivals::expire(ctx);
    // Late joiners need only shots that can still land. All current shots
    // except mines expire in < 10 s. Preserve slow flights and their ledgers
    // through the actual age limit + jitter, even after future tuning.
    let cutoff = at_plus(ctx.timestamp, -10.0);
    let expired = ctx.db.fire_event().fired_at().filter(..cutoff).filter(|f| {
        rules::weapon(&f.weapon).is_none_or(|w|
            secs_between(f.fired_at, ctx.timestamp) > w.max_age_s + rules::AGE_SLACK_S)
    }).take(8192).collect::<Vec<_>>();
    for fire in expired {
        delete_fire(ctx, fire);
    }
    ctx.db.damage_event().at().delete(..cutoff);
    expire_lobby_seats(ctx);
    Ok(())
}

// =============================================================================================
// Spawning
// =============================================================================================

/// Resolve the whole grid from one roster read, even in a full Wafra lobby.
fn spawn_grid(ctx: &ReducerContext, m: &GameMatch, players: Vec<MatchPlayer>) {
    if m.mode_id == heatball::ID {
        heatball::grid(ctx, m, players);
        return;
    }
    let mut players = players;
    if m.mode_id == duos::ID { players.sort_by_key(|mp| (mp.team, mp.id)); }
    let teams: Vec<_> = players.iter().map(|mp| mp.team).collect();
    let starts = grid::layout(map_of(m), mode_of(m), &teams, m.seed);
    let mut wing = None;
    for (index, (mp, (start, heading))) in players.into_iter().zip(starts).enumerate() {
        if m.mode_id == duos::ID && matches!(m.map_id.as_str(), "wafra" | "jal") {
            if let Some((pos, yaw)) = wing.take() {
                let site = maps::SpawnInfo { id: start.id, group: start.group, pos };
                place_car(ctx, m, mp, &site, yaw, rules::SPAWN_SHIELD_S);
                continue;
            }
            if index % 2 == 0 {
                wing = duos::wing_start(map_of(m), start.pos, heading.yaw).map(|p| (p, heading.yaw));
            }
        }
        place_car(ctx, m, mp, start, heading.yaw, rules::SPAWN_SHIELD_S);
    }
}

fn spawn(ctx: &ReducerContext, m: &GameMatch, mp: MatchPlayer) {
    if m.mode_id == heatball::ID {
        heatball::substitute(ctx, m, mp);
        return;
    }
    let candidates = map_of(m).spawns_in(mode_of(m).spawn_group(mp.team));
    let others: Vec<_> = players_in(ctx, m.id).iter()
        .filter(|o| o.id != mp.id && o.alive)
        .filter_map(|o| ctx.db.car_state().mp_id().find(o.id).map(|c| grid::Driver {
            pos: car_pos(&c), nose: rules::nose(c.qx, c.qy, c.qz, c.qw), team: o.team,
        })).collect();
    let points: Vec<_> = candidates.iter().map(|s| s.pos).collect();
    let salt = m.seed ^ (mp.id << 8) ^ mp.deaths as u64;
    let (index, shield) = grid::respawn(&points, mp.team, &others, salt);
    let start = candidates[index];
    let yaw = grid::heading(start.pos, mp.team, &others).yaw;
    place_car(ctx, m, mp, start, yaw, shield);
}

fn place_car(ctx: &ReducerContext, m: &GameMatch, mp: MatchPlayer, s: &maps::SpawnInfo, yaw: f32, shield: f32) {
    rivals::reset(ctx, mp.id);
    if m.mode_id != heatball::ID { signatures::reset(ctx, &mp); }
    if mp.deaths > 0 { mg_history::clear(ctx, mp.id); }
    let (qy, qw) = ((yaw * 0.5).sin(), (yaw * 0.5).cos());
    if let Some(c) = ctx.db.car_state().mp_id().find(mp.id) {
        ctx.db.car_state().mp_id().update(CarState {
            x: s.pos[0], y: s.pos[1], z: s.pos[2], qx: 0.0, qy, qz: 0.0, qw, vx: 0.0, vy: 0.0, vz: 0.0,
            updated_at: ctx.timestamp, spawn_seq: c.spawn_seq + 1, ..c
        });
    }
    ctx.db.match_player().id().update(MatchPlayer {
        alive: true, health: rules::match_car_stats(&m.mode_id, &mp.car_variant).0, heat: rules::MAX_HEAT, respawn_at: None,
        spawn_id: s.id.into(), shield_until: at_plus(ctx.timestamp, shield),
        frozen_until: epoch(), ..mp
    });
}

#[spacetimedb::reducer]
pub fn respawn_car(ctx: &ReducerContext, t: RespawnTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    let Some(mp) = ctx.db.match_player().id().find(t.mp_id) else { return Ok(()) };
    let Some(m) = ctx.db.game_match().id().find(mp.match_id) else { return Ok(()) };
    if m.state != MatchState::Live || royale::survival(&m.mode_id) || mp.alive || mp.respawn_at.is_none() {
        return Ok(());
    }
    spawn(ctx, &m, mp);
    Ok(())
}

// =============================================================================================
// Movement
// =============================================================================================

/// Owner reports its car pose at 15-20 Hz. Validated against the last accepted pose:
/// a little too far is clamped, a teleport is rejected; both bump `correction_seq`.
#[spacetimedb::reducer]
pub fn update_car_state(ctx: &ReducerContext, match_id: u64, x: f32, y: f32, z: f32,
                        qx: f32, qy: f32, qz: f32, qw: f32, vx: f32, vy: f32, vz: f32,
                        client_tick: u32) -> Result<(), String> {
    let mp = my_mp(ctx, match_id)?;
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live || !mp.alive {
        return Ok(()); // dropped silently: late packets around death / round end are normal
    }
    let Some(c) = ctx.db.car_state().mp_id().find(mp.id) else { return Ok(()) };
    let mut since = m.state_changed_at;
    if m.mode_id == heatball::ID {
        let Some(kickoff) = heatball::started(ctx, &m) else { return Ok(()) };
        since = kickoff;
    }
    if client_tick <= c.client_tick && c.client_tick != 0 {
        return Ok(()); // out of order
    }
    // No accumulating movement slack or aiming on the countdown grid.
    let dt = secs_between(c.updated_at.max(since), ctx.timestamp);
    if dt < rules::MIN_UPDATE_INTERVAL_S {
        return Ok(()); // rate limit
    }
    let q = [qx, qy, qz, qw];
    let ql = q.iter().map(|v| v * v).sum::<f32>().sqrt();
    if !ql.is_finite() || ql < 0.5 {
        return Err("bad rotation".into());
    }
    let map = map_of(&m);
    let up = upgrades(ctx, mp.id);
    let speed_mult = rules::speed_mult(up.speed) * rules::match_car_stats(&m.mode_id, &mp.car_variant).1;
    let frozen = us(mp.frozen_until) > us(ctx.timestamp);
    let speed_mult = if frozen { speed_mult * 0.3 } else { speed_mult };
    let verdict = rules::validate_move(car_pos(&c), [x, y, z], [vx, vy, vz], dt, speed_mult,
                                       map.bounds_radius, map.kill_floor_y);
    let verdict = launch::meter_motion(ctx, &c, dt, speed_mult, verdict);
    let verdict = if m.mode_id == heatball::ID {
        heatball_physics::contact_motion(verdict, car_pos(&c), dt)
    } else { verdict };
    let (q0, q1, q2, q3) = (qx / ql, qy / ql, qz / ql, qw / ql);
    match verdict {
        MoveVerdict::Accept { pos, vel } => {
            if !frozen && m.mode_id != heatball::ID {
                mg_history::record(ctx, &mp, c.spawn_seq, pos, vel, rules::nose(q0, q1, q2, q3));
            }
            ctx.db.car_state().mp_id().update(CarState {
                x: pos[0], y: pos[1], z: pos[2], qx: q0, qy: q1, qz: q2, qw: q3,
                vx: vel[0], vy: vel[1], vz: vel[2], client_tick, updated_at: ctx.timestamp, ..c
            });
        }
        MoveVerdict::Clamp { pos, vel } => {
            ctx.db.car_state().mp_id().update(CarState {
                x: pos[0], y: pos[1], z: pos[2], qx: q0, qy: q1, qz: q2, qw: q3,
                vx: vel[0], vy: vel[1], vz: vel[2], client_tick, updated_at: ctx.timestamp,
                correction_seq: c.correction_seq + 1, ..c
            });
        }
        MoveVerdict::Reject => {
            // The replicated correction is sufficient. Avoid one log entry per malformed pose.
            ctx.db.car_state().mp_id().update(CarState {
                client_tick, updated_at: ctx.timestamp, correction_seq: c.correction_seq + 1, ..c
            });
        }
    }
    Ok(())
}

// =============================================================================================
// Combat
// =============================================================================================

fn ammo_of(mp: &MatchPlayer, kind: &str) -> u32 {
    match kind {
        "homing" => mp.ammo_homing, "napalm" => mp.ammo_napalm, "power" => mp.ammo_power,
        "mines" => mp.ammo_mines, "freeze" => mp.ammo_freeze, _ => 0,
    }
}

fn with_ammo(mp: MatchPlayer, kind: &str, n: u32) -> MatchPlayer {
    match kind {
        "homing" => MatchPlayer { ammo_homing: n, ..mp },
        "napalm" => MatchPlayer { ammo_napalm: n, ..mp },
        "power" => MatchPlayer { ammo_power: n, ..mp },
        "mines" => MatchPlayer { ammo_mines: n, ..mp },
        "freeze" => MatchPlayer { ammo_freeze: n, ..mp },
        _ => mp,
    }
}

/// Record a shot. `shot_id` is chosen by the client (unique per match) so it can report hits
/// for it without waiting for the row. Checks: live, alive, cooldown, ammo / heat, muzzle position.
#[spacetimedb::reducer]
pub fn fire_weapon(ctx: &ReducerContext, match_id: u64, shot_id: u32, weapon: String,
                   ox: f32, oy: f32, oz: f32, dx: f32, dy: f32, dz: f32,
                   target_mp: Option<u64>) -> Result<(), String> {
    if shot_id & 0x8000_0000 != 0 { return Err("reserved shot".into()); }
    traffic::check_key(&weapon)?;
    let spec = rules::weapon(&weapon).ok_or_else(|| format!("unknown weapon {weapon}"))?;
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    let mp = my_mp(ctx, match_id)?;
    if !mp.alive {
        return Err("dead cars cannot fire".into());
    }
    require_armed(ctx, &m)?;
    if us(mp.frozen_until) > us(ctx.timestamp) {
        return Err("frozen".into());
    }
    if ctx.db.fire_event().by_shooter_shot().filter((mp.id, shot_id)).next().is_some() {
        return Err("duplicate shot_id".into());
    }
    let dir = rules::norm_dir([dx, dy, dz]).ok_or("bad direction")?;
    let c = ctx.db.car_state().mp_id().find(mp.id).ok_or("no car")?;
    if !rules::muzzle_ok(car_pos(&c), [ox, oy, oz]) {
        return Err("muzzle is not at your car".into());
    }
    record_fire(ctx, match_id, mp, shot_id, spec, [ox, oy, oz], dir, target_mp).map(|_| ())
}

fn record_fire(ctx: &ReducerContext, match_id: u64, mp: MatchPlayer, shot_id: u32,
               spec: &rules::WeaponSpec, [ox, oy, oz]: Vec3, dir: Vec3,
               target_mp: Option<u64>) -> Result<FireEvent, String> {
    let last = match spec.id { "mg" => mp.last_mg_at, "rocket" => mp.last_rocket_at, _ => mp.last_special_at };
    if spec.uses_ammo {
        signatures::rack_ready(ctx, &mp)?;
    } else if !rules::cooldown_ok(spec, secs_between(last, ctx.timestamp)) {
        return Err("weapon cooling down".into());
    }
    let mut mp = match spec.id {
        "mg" => MatchPlayer { last_mg_at: ctx.timestamp, ..mp },
        "rocket" => MatchPlayer { last_rocket_at: ctx.timestamp, ..mp },
        _ => MatchPlayer { last_special_at: ctx.timestamp, ..mp },
    };
    if spec.heat_cost > 0.0 {
        // Heat regenerates client-side in the game; the server credits 10 heat/s since the last shot.
        let regen = secs_between(last, ctx.timestamp).max(0.0) * 10.0;
        let heat = (mp.heat + regen).min(rules::MAX_HEAT);
        if heat < spec.heat_cost {
            return Err("not enough heat".into());
        }
        mp = MatchPlayer { heat: heat - spec.heat_cost, ..mp };
    }
    if spec.uses_ammo {
        // A live room may predate a cap reduction. Normalize on first use
        // without rewriting every player when the module is published.
        let have = ammo_of(&mp, spec.id).min(rules::ammo_cap(spec.id));
        if have == 0 {
            return Err(format!("no {} ammo", spec.id));
        }
        mp = with_ammo(mp, spec.id, have - 1);
    }
    let mp = ctx.db.match_player().id().update(mp);
    let fire = ctx.db.fire_event().insert(FireEvent {
        id: 0, match_id, shooter_mp: mp.id, shot_id, weapon: spec.id.into(), ox, oy, oz,
        dx: dir[0], dy: dir[1], dz: dir[2], target_mp, fired_at: ctx.timestamp,
    });
    rivals::warn(ctx, &fire);
    Ok(fire)
}

/// Shooter reports that its shot `shot_id` hit `victim_mp` for `damage` (the client computes
/// splash falloff). The server checks the shot, range / line / age, the victim's state, the
/// per-victim damage cap, armour and team rules, then applies damage and handles the kill.
#[spacetimedb::reducer]
pub fn report_hit(ctx: &ReducerContext, match_id: u64, shot_id: u32, victim_mp: u64,
                  damage: f32) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    require_armed(ctx, &m)?;
    if shot_id & 0x8000_0000 != 0 { return Err("reserved shot".into()); }
    let shooter = my_mp(ctx, match_id)?;
    let fire = ctx.db.fire_event().by_shooter_shot().filter((shooter.id, shot_id)).next()
        .ok_or("unknown shot")?;
    let spec = rules::weapon(&fire.weapon).ok_or("unknown weapon")?;
    let victim = get_mp(ctx, victim_mp)?;
    if victim.match_id != match_id || !victim.alive {
        return Err("victim is not alive in this match".into());
    }
    if victim.id == shooter.id && spec.id != "mines" && spec.id != "napalm" && spec.id != "rocket" {
        return Err("cannot hit yourself with that".into());
    }
    let mode = mode_of(&m);
    if !mode.friendly_fire() && victim.id != shooter.id && victim.team != 0 && victim.team == shooter.team {
        return Err("friendly fire is off".into());
    }
    let shielded = victim.shield_until > ctx.timestamp;
    if shielded && spec.id != "freeze" {
        return Ok(()); // shielded: valid hit, no damage
    }
    let vc = ctx.db.car_state().mp_id().find(victim.id).ok_or("victim has no car")?;
    // A bolt stops at first contact. Do not accept a second victim or a
    // split report for this shot, even if its damage budget wasn't spent.
    if spec.id == "freeze" && ctx.db.hit_ledger().by_fire_victim().filter(fire.id).next().is_some() {
        return Err("freeze bolt already spent".into());
    }
    let ledger = ctx.db.hit_ledger().by_fire_victim().filter((fire.id, victim.id)).next();
    let fp = rules::firepower_mult(upgrades(ctx, shooter.id).firepower);
    let already = launch::spent(ctx, &fire, ledger.as_ref(), fp, damage)?;
    let age = secs_between(fire.fired_at, ctx.timestamp);
    let mut res = rules::validate_hit(spec, [fire.ox, fire.oy, fire.oz], [fire.dx, fire.dy, fire.dz],
                                      car_pos(&vc), age, damage, already, fp);
    if res == Err(rules::HitError::OffLine) && spec.id == "mg" {
        // Mid-burst round: check it from the shooter's current pose instead (rules::MG_REAIM_CONE_DEG).
        if let Some(sc) = ctx.db.car_state().mp_id().find(shooter.id) {
            res = rules::validate_mg_reaim(spec, car_pos(&sc), rules::nose(sc.qx, sc.qy, sc.qz, sc.qw),
                                           car_pos(&vc), age, damage, already, fp);
            // A fast turn during flight can put the target outside both rays.
            // Retry the same validation once at the estimated emission pose.
            if res == Err(rules::HitError::OffLine) {
                if let Some((pos, nose)) = mg_history::at_emission(ctx, shooter.id, fire.fired_at,
                                                                  sc.spawn_seq, car_pos(&vc)) {
                    res = rules::validate_mg_reaim(spec, pos, nose, car_pos(&vc), age, damage, already, fp);
                }
            }
        }
    }
    if res == Err(rules::HitError::OffLine) && spec.id == "rocket" && fire.target_mp == Some(victim.id) {
        // Locked rocket that homed onto its declared target (rules::validate_rocket_homed).
        res = rules::validate_rocket_homed(spec, [fire.ox, fire.oy, fire.oz], [fire.dx, fire.dy, fire.dz],
                                           car_pos(&vc), age, damage, already, fp);
    }
    let dmg = res
        .map_err(|e| {
            let o = [fire.ox, fire.oy, fire.oz];
            let to = [vc.x - o[0], vc.y - o[1], vc.z - o[2]];
            let d = (to[0] * to[0] + to[1] * to[1] + to[2] * to[2]).sqrt();
            let along = to[0] * fire.dx + to[1] * fire.dy + to[2] * fire.dz;
            // Angle from the shooter's latest pose to the victim (what the MG re-aim check sees).
            let reaim = ctx.db.car_state().mp_id().find(shooter.id).map(|sc| {
                let n = rules::nose(sc.qx, sc.qy, sc.qz, sc.qw);
                let t = [vc.x - sc.x, vc.y - sc.y, vc.z - sc.z];
                let tl = (t[0] * t[0] + t[1] * t[1] + t[2] * t[2]).sqrt().max(0.001);
                ((t[0] * n[0] + t[1] * n[1] + t[2] * n[2]) / tl).clamp(-1.0, 1.0).acos().to_degrees()
            }).unwrap_or(-1.0);
            format!("hit rejected: {e:?} weapon={} d={d:.1} along={along:.1} lateral={:.1} age={:.2} reaim={reaim:.1} locked={}",
                    spec.id, (d * d - along * along).max(0.0).sqrt(), secs_between(fire.fired_at, ctx.timestamp),
                    fire.target_mp == Some(victim.id))
        })?;
    if spec.id == "napalm" {
        napalm::check_report(ctx, &fire, victim.id, ledger.is_none(), damage / fp)?;
    }
    // Even a shield consumes a valid bolt. A delayed repeat cannot steal
    // control once the shield drops or redirect the bolt to another car.
    if shielded {
        ctx.db.hit_ledger().insert(HitLedger { id: 0, fire_id: fire.id, victim_mp: victim.id, dealt: 0.0 });
        return Ok(());
    }
    match ledger {
        Some(l) => { ctx.db.hit_ledger().id().update(HitLedger { dealt: l.dealt + dmg, ..l }); }
        None => { ctx.db.hit_ledger().insert(HitLedger { id: 0, fire_id: fire.id, victim_mp: victim.id, dealt: dmg }); }
    }
    let victim = if spec.id == "freeze" && rules::freeze_ready(us(victim.frozen_until), us(ctx.timestamp)) {
        MatchPlayer { frozen_until: at_plus(ctx.timestamp, rules::FREEZE_S), ..victim }
    } else { victim };
    apply_damage(ctx, &m, victim, Some(shooter.id), spec.id, dmg);
    Ok(())
}

/// Report ramming `victim_mp` at `closing_speed` m/s. Checked against both cars' last poses.
#[spacetimedb::reducer]
pub fn report_ram(ctx: &ReducerContext, match_id: u64, victim_mp: u64, closing_speed: f32) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    require_armed(ctx, &m)?;
    let me = my_mp(ctx, match_id)?;
    let victim = get_mp(ctx, victim_mp)?;
    if !me.alive || !victim.alive || victim.match_id != match_id || victim.id == me.id {
        return Err("bad ram".into());
    }
    if secs_between(me.last_ram_at, ctx.timestamp) < rules::RAM_COOLDOWN_S {
        return Ok(());
    }
    if !mode_of(&m).friendly_fire() && victim.team != 0 && victim.team == me.team {
        return Ok(());
    }
    let a = ctx.db.car_state().mp_id().find(me.id).ok_or("no car")?;
    let b = ctx.db.car_state().mp_id().find(victim.id).ok_or("no car")?;
    let chassis = |car: &CarState, driver: &MatchPlayer| rules::Chassis {
        pos: car_pos(car), vel: car_vel(car), nose: rules::nose(car.qx, car.qy, car.qz, car.qw),
        max_health: rules::car_stats(&driver.car_variant).0,
    };
    let dmg = rules::validate_ram(chassis(&a, &me), chassis(&b, &victim), closing_speed)
        .ok_or("ram rejected")?;
    ctx.db.match_player().id().update(MatchPlayer { last_ram_at: ctx.timestamp, ..me });
    if us(victim.shield_until) <= us(ctx.timestamp) {
        apply_damage(ctx, &m, victim, Some(me.id), "ram", dmg);
    }
    Ok(())
}

/// The owner reports its own car was destroyed by the arena (kill floor, fire pool timeout...).
/// Counts as a suicide for scoring.
#[spacetimedb::reducer]
pub fn report_self_destruct(ctx: &ReducerContext, match_id: u64) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.mode_id == heatball::ID { return Err("Heatball has no knockouts".into()); }
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    let me = my_mp(ctx, match_id)?;
    if !me.alive {
        return Ok(());
    }
    let hp = me.health;
    apply_damage_raw(ctx, &m, me, None, "arena", hp + 1.0);
    Ok(())
}

fn apply_damage(ctx: &ReducerContext, m: &GameMatch, victim: MatchPlayer, attacker: Option<u64>, weapon: &str, raw: f32) {
    let amount = raw * rules::armor_mult(upgrades(ctx, victim.id).armor);
    apply_damage_raw(ctx, m, victim, attacker, weapon, amount);
}

fn apply_damage_raw(ctx: &ReducerContext, m: &GameMatch, victim: MatchPlayer, attacker: Option<u64>, weapon: &str, amount: f32) {
    if let Some(id) = attacker {
        rivals::grudge(ctx, victim.id, id);
        signatures::damage(ctx, &victim, id, weapon, amount);
    }
    let health = victim.health - amount;
    ctx.db.damage_event().insert(DamageEvent {
        id: 0, match_id: m.id, attacker_mp: attacker, victim_mp: victim.id, weapon: weapon.into(), amount, at: ctx.timestamp,
    });
    if health > 0.0 {
        ctx.db.match_player().id().update(MatchPlayer { health, ..victim });
        return;
    }
    signatures::reset(ctx, &victim);
    if m.mode_id == duos::ID {
        duos::lethal(ctx, m, victim, attacker, weapon);
        return;
    }
    record_kill(ctx, m, victim, attacker, weapon);
    check_win(ctx, m.id);
}

fn record_kill(ctx: &ReducerContext, m: &GameMatch, victim: MatchPlayer, attacker: Option<u64>, weapon: &str) {
    let mode = mode_of(m);
    let killer = attacker.filter(|a| *a != victim.id).and_then(|a| ctx.db.match_player().id().find(a));
    let (killer_delta, victim_delta) = mode.score_elimination(
        killer.as_ref().map(|k| k.team), victim.team, victim.id,
        &|| players_in(ctx, m.id).iter().filter(|p| p.alive).map(|p| (p.id, p.score)).collect(),
    );
    let respawn_at = (!royale::survival(&m.mode_id)).then(|| at_plus(ctx.timestamp, rules::RESPAWN_DELAY_S));
    let pos = ctx.db.car_state().mp_id().find(victim.id).map(|c| car_pos(&c)).unwrap_or([0.0; 3]);
    let vid = victim.id;
    ctx.db.match_player().id().update(MatchPlayer {
        health: 0.0, alive: false, deaths: victim.deaths + 1, score: mode.apply_score(victim.score, victim_delta),
        // Match local racks on a wreck. Respawns start with MG and Heat weapons.
        ammo_homing: 0, ammo_napalm: 0, ammo_power: 0, ammo_mines: 0, ammo_freeze: 0,
        frozen_until: epoch(),
        respawn_at, ..victim
    });
    if let Some(k) = killer {
        let kid = k.id;
        if !k.connected && !rivals::synthetic(k.identity) && rivals::controlled(ctx, kid) {
            rivals::substitute_kill(ctx, &k);
        }
        ctx.db.match_player().id().update(MatchPlayer { kills: k.kills + 1, score: mode.apply_score(k.score, killer_delta), ..k });
        ctx.db.kill_event().insert(KillEvent { id: 0, match_id: m.id, killer_mp: Some(kid), victim_mp: vid,
            weapon: weapon.into(), x: pos[0], y: pos[1], z: pos[2], at: ctx.timestamp });
    } else {
        ctx.db.kill_event().insert(KillEvent { id: 0, match_id: m.id, killer_mp: None, victim_mp: vid,
            weapon: weapon.into(), x: pos[0], y: pos[1], z: pos[2], at: ctx.timestamp });
    }
    ctx.db.salvage_drop().insert(SalvageDrop { id: 0, match_id: m.id, x: pos[0], y: pos[1], z: pos[2],
        amount: rules::SALVAGE_PER_DROP, dropped_at: ctx.timestamp });
    if let Some(at) = respawn_at {
        ctx.db.respawn_timer().insert(RespawnTimer { scheduled_id: 0, scheduled_at: ScheduleAt::Time(at), mp_id: vid });
    }
}

// =============================================================================================
// Pickups and salvage
// =============================================================================================

/// Drive-over pickup. First valid claim wins; later claims fail with "pad not ready".
#[spacetimedb::reducer]
pub fn claim_pickup(ctx: &ReducerContext, match_id: u64, pad_id: String) -> Result<(), String> {
    traffic::check_key(&pad_id)?;
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    let mp = my_mp(ctx, match_id)?;
    if !mp.alive {
        return Err("dead cars cannot pick up".into());
    }
    if m.mode_id == heatball::ID {
        if heatball::started(ctx, &m).is_none() { return Err("wait for kickoff".into()); }
    } else {
        require_armed(ctx, &m)?;
    }
    let pad = ctx.db.pickup_pad().match_id().filter(match_id).find(|p| p.pad_id == pad_id)
        .ok_or_else(|| format!("no pad {pad_id}"))?;
    if !pad.ready {
        return Err("pad not ready".into());
    }
    let c = ctx.db.car_state().mp_id().find(mp.id).ok_or("no car")?;
    if !rules::pad_in_reach(car_pos(&c), [pad.x, pad.y, pad.z], &pad.kind) {
        return Err("too far from the pad".into());
    }
    take_pad(ctx, mp, pad)
}

// Both callers already verified contact. Recheck availability since several
// pilots can reach the same pad within a single rival tick.
fn take_pad(ctx: &ReducerContext, mp: MatchPlayer, pad: PickupPad) -> Result<(), String> {
    if !pad.ready {
        return Err("pad not ready".into());
    }
    let mut mp = match pad.kind.as_str() {
        "heat" => MatchPlayer { heat: (mp.heat + 45.0).min(rules::MAX_HEAT), ..mp },
        // Match local drive-over semantics. A full car leaves the pad
        // available to the next driver. Heat also powers local boost.
        "repair" => {
            let cap = rules::car_stats(&mp.car_variant).0;
            if mp.health >= cap { return Ok(()); }
            MatchPlayer { health: (mp.health + 35.0).min(cap), ..mp }
        }
        "shield" => MatchPlayer { shield_until: mp.shield_until.max(at_plus(ctx.timestamp, 3.0)), ..mp },
        k => {
            let current = ammo_of(&mp, k);
            let n = (current + rules::pad_ammo(k)).min(rules::ammo_cap(k));
            if n <= current { return Ok(()); }
            with_ammo(mp, k, n)
        }
    };
    // A blocked pickup returned above. Only the winner of the pad can
    // collect charge. Ordinary Heat, including Heatball, never pays out.
    if pad.kind == "power" { signatures::power(ctx, &mp); }
    let mut cooldown = pad.respawn_s;
    if pad.kind == "heat" {
        let m = get_match(ctx, pad.match_id)?;
        if let Some((id, remaining)) = royale::supply_run(&m, secs_between(m.state_changed_at, ctx.timestamp)) {
            if id == pad.pad_id {
                mp.salvage += 2;
                signatures::supply(ctx, &mp);
                cooldown = cooldown.max(remaining + 0.1);
            }
        }
    }
    let who = mp.id;
    ctx.db.match_player().id().update(mp);
    let at = at_plus(ctx.timestamp, cooldown);
    let row = pad.id;
    ctx.db.pickup_pad().id().update(PickupPad { ready: false, respawn_at: Some(at), last_taken_by: Some(who), ..pad });
    ctx.db.pad_timer().insert(PadTimer { scheduled_id: 0, scheduled_at: ScheduleAt::Time(at), pad_row: row });
    Ok(())
}

#[spacetimedb::reducer]
pub fn pad_respawn(ctx: &ReducerContext, t: PadTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    if let Some(pad) = ctx.db.pickup_pad().id().find(t.pad_row) {
        // Heatball kickoffs may already have reset and reused this pad.
        if pad.respawn_at.map(ScheduleAt::Time) != Some(t.scheduled_at) { return Ok(()); }
        ctx.db.pickup_pad().id().update(PickupPad { ready: true, respawn_at: None, ..pad });
    }
    Ok(())
}

#[spacetimedb::reducer]
pub fn collect_salvage(ctx: &ReducerContext, match_id: u64, drop_id: u64) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    let mp = my_mp(ctx, match_id)?;
    if !mp.alive {
        return Err("dead cars cannot collect".into());
    }
    require_armed(ctx, &m)?;
    take_salvage(ctx, mp, drop_id)
}

fn take_salvage(ctx: &ReducerContext, mp: MatchPlayer, drop_id: u64) -> Result<(), String> {
    let match_id = mp.match_id;
    let d = ctx.db.salvage_drop().id().find(drop_id).filter(|d| d.match_id == match_id).ok_or("salvage is gone")?;
    let c = ctx.db.car_state().mp_id().find(mp.id).ok_or("no car")?;
    if rules::dist(car_pos(&c), [d.x, d.y, d.z]) > rules::SALVAGE_REACH_M {
        return Err("too far from the salvage".into());
    }
    ctx.db.salvage_drop().id().delete(d.id);
    ctx.db.match_player().id().update(MatchPlayer { salvage: mp.salvage + d.amount, ..mp });
    Ok(())
}

/// Spend salvage on an in-match upgrade: "armor", "speed" or "firepower" (max level 3, reset every match).
#[spacetimedb::reducer]
pub fn buy_upgrade(ctx: &ReducerContext, match_id: u64, stat: String) -> Result<(), String> {
    traffic::check_key(&stat)?;
    let mp = my_mp(ctx, match_id)?;
    if !mp.alive && royale::survival(&get_match(ctx, match_id)?.mode_id) {
        return Err("eliminated drivers cannot upgrade".into());
    }
    purchase(ctx, mp, stat)
}

fn purchase(ctx: &ReducerContext, mp: MatchPlayer, stat: String) -> Result<(), String> {
    let up = upgrades(ctx, mp.id);
    let level = match stat.as_str() {
        "armor" => up.armor, "speed" => up.speed, "firepower" => up.firepower,
        _ => return Err(format!("unknown upgrade {stat}")),
    };
    if level >= rules::UPGRADE_MAX_LEVEL {
        return Err("already at max level".into());
    }
    let cost = rules::upgrade_cost(level);
    if mp.salvage < cost {
        return Err(format!("needs {cost} salvage"));
    }
    ctx.db.match_player().id().update(MatchPlayer { salvage: mp.salvage - cost, ..mp });
    let up = match stat.as_str() {
        "armor" => CarUpgrade { armor: level + 1, ..up },
        "speed" => CarUpgrade { speed: level + 1, ..up },
        _ => CarUpgrade { firepower: level + 1, ..up },
    };
    ctx.db.car_upgrade().mp_id().update(up);
    Ok(())
}


// =============================================================================================
// Map objects: destructible landmarks and hazard zones (server-owned, replicated)
// =============================================================================================

fn obj_info(m: &GameMatch, key: &str) -> Result<&'static maps::ObjInfo, String> {
    traffic::check_key(key)?;
    map_of(m).objects.iter().find(|o| o.key == key).ok_or_else(|| format!("no map object {key}"))
}

fn find_object(ctx: &ReducerContext, match_id: u64, key: &str) -> Result<MapObject, String> {
    ctx.db.map_object().match_id().filter(match_id).find(|o| o.key == key)
        .ok_or_else(|| format!("no map object {key} in match {match_id}"))
}

/// Move an object to `state` (bumping seq) and schedule the end of that state, if any.
fn set_object(ctx: &ReducerContext, o: MapObject, state: u8, hp: f32, by: Option<u64>, lasts: Option<f32>) -> MapObject {
    let until = lasts.filter(|s| *s > 0.0).map(|s| at_plus(ctx.timestamp, s));
    let seq = o.seq + 1;
    let row = ctx.db.map_object().id().update(MapObject { state, hp, by_mp: by, changed_at: ctx.timestamp, until, seq, ..o });
    if let Some(at) = until {
        ctx.db.object_timer().insert(ObjectTimer { scheduled_id: 0, scheduled_at: ScheduleAt::Time(at), object_row: row.id, seq });
    }
    row
}

fn trigger_object(ctx: &ReducerContext, info: &maps::ObjInfo, o: MapObject, by: Option<u64>) {
    if o.state != objects::IDLE {
        return;
    }
    let (state, lasts) = objects::hazard_trigger(info.warn_s, info.active_s);
    set_object(ctx, o, state, 0.0, by, Some(lasts));
}

fn live_me(ctx: &ReducerContext, match_id: u64) -> Result<(GameMatch, MatchPlayer), String> {
    let m = get_match(ctx, match_id)?;
    if m.state != MatchState::Live {
        return Err("match is not live".into());
    }
    let me = my_mp(ctx, match_id)?;
    if !me.alive {
        return Err("dead cars cannot do that".into());
    }
    require_armed(ctx, &m)?;
    Ok((m, me))
}

/// Damage a destructible landmark (1 = one rocket; clamped). Breaking it sets off its chained
/// hazard (e.g. a wellhead's fire column) and starts the rebuild timer.
#[spacetimedb::reducer]
pub fn hit_object(ctx: &ReducerContext, match_id: u64, key: String, amount: f32) -> Result<(), String> {
    let (m, me) = live_me(ctx, match_id)?;
    let info = obj_info(&m, &key)?;
    let amount = objects::clamp_hit(amount).ok_or("bad amount")?;
    let o = find_object(ctx, match_id, &key)?;
    if o.kind != objects::DESTRUCTIBLE || o.state != objects::INTACT {
        return Ok(()); // already down: a normal race, not an error
    }
    let hp = o.hp - amount;
    if hp > 0.0 {
        ctx.db.map_object().id().update(MapObject { hp, ..o });
        return Ok(());
    }
    let lasts = if info.respawn_s > 0.0 { Some(info.respawn_s) } else { None };
    set_object(ctx, o, objects::BROKEN, 0.0, Some(me.id), lasts);
    if !info.chain.is_empty() {
        if let (Ok(ci), Ok(co)) = (obj_info(&m, info.chain), find_object(ctx, match_id, info.chain)) {
            trigger_object(ctx, ci, co, Some(me.id));
        }
    }
    Ok(())
}

/// Set off a hazard: standing on one of its plates, or an explosion next to one.
#[spacetimedb::reducer]
pub fn trigger_hazard(ctx: &ReducerContext, match_id: u64, key: String, by_explosion: bool) -> Result<(), String> {
    let (m, me) = live_me(ctx, match_id)?;
    let info = obj_info(&m, &key)?;
    if info.triggers.is_empty() {
        return Err("this hazard has no trigger plates".into());
    }
    let c = ctx.db.car_state().mp_id().find(me.id).ok_or("no car")?;
    let p = car_pos(&c);
    let near = info.triggers.iter().any(|t| {
        let d = rules::dist(p, [t[0], t[1], t[2]]);
        if by_explosion { d <= objects::EXPLOSION_TRIGGER_RANGE_M } else { d <= t[3] + objects::PLATE_SLACK_M }
    });
    if !near {
        return Err("too far from the trigger".into());
    }
    let o = find_object(ctx, match_id, &key)?;
    if o.kind != objects::HAZARD {
        return Err("not a hazard".into());
    }
    trigger_object(ctx, info, o, Some(me.id));
    Ok(())
}

/// A car reports damage it took from a landmark blast or an active hazard. Only ever damages the
/// caller, only while the object is dangerous, capped per report; the breaker gets the credit.
#[spacetimedb::reducer]
pub fn report_env_damage(ctx: &ReducerContext, match_id: u64, key: String, amount: f32) -> Result<(), String> {
    let (m, me) = live_me(ctx, match_id)?;
    let info = obj_info(&m, &key)?;
    if !amount.is_finite() || amount <= 0.0 {
        return Err("bad amount".into());
    }
    let o = find_object(ctx, match_id, &key)?;
    if !objects::env_damage_ok(o.kind, o.state, secs_between(o.changed_at, ctx.timestamp)) {
        return Err(format!("{key} is not dangerous right now"));
    }
    let attacker = o.by_mp.filter(|b| *b != me.id);
    if m.mode_id == duos::ID && attacker.is_some_and(|id| get_mp(ctx, id).is_ok_and(|p| p.team == me.team)) {
        return Ok(());
    }
    apply_damage(ctx, &m, me, attacker, info.weapon, amount.min(info.damage_cap));
    Ok(())
}

#[spacetimedb::reducer]
pub fn object_timer_fire(ctx: &ReducerContext, t: ObjectTimer) -> Result<(), String> {
    require_scheduler(ctx)?;
    let Some(o) = ctx.db.map_object().id().find(t.object_row) else { return Ok(()) };
    if o.seq != t.seq {
        return Ok(()); // superseded
    }
    let Some(m) = ctx.db.game_match().id().find(o.match_id) else { return Ok(()) };
    let info = obj_info(&m, &o.key)?;
    if o.kind == objects::DESTRUCTIBLE {
        if o.state == objects::BROKEN {
            set_object(ctx, o, objects::INTACT, info.max_hp, None, None);
        }
    } else if let Some((state, lasts)) = objects::hazard_next(o.state, info.active_s, info.cooldown_s) {
        let by = if state == objects::IDLE { None } else { o.by_mp };
        set_object(ctx, o, state, 0.0, by, Some(lasts));
    }
    Ok(())
}
