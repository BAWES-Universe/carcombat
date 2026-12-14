//! Pure game rules: weapon numbers, movement / hit validation, upgrades, progression and
//! per-mode scoring. Nothing here touches the database, so it is unit-tested natively.
//! Numbers mirror the Godot game (scripts/combat/*.gd, scripts/game/pickups.gd).

pub type Vec3 = [f32; 3];

pub fn sub(a: Vec3, b: Vec3) -> Vec3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
pub fn dot(a: Vec3, b: Vec3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
pub fn len(a: Vec3) -> f32 { dot(a, a).sqrt() }
pub fn dist(a: Vec3, b: Vec3) -> f32 { len(sub(a, b)) }
pub fn dist_xz(a: Vec3, b: Vec3) -> f32 { ((a[0] - b[0]).powi(2) + (a[2] - b[2]).powi(2)).sqrt() }
fn finite(v: Vec3) -> bool { v.iter().all(|x| x.is_finite()) }

// scripts/game/pickups.gd: badge's top edge at full bob plus car clearance.
fn pad_height(kind: &str) -> f32 { if kind == "power" { 4.75 } else { 3.8 } }

/// Only the server's last accepted pose counts for a proposal. Allow the
/// 20 Hz update interval but no additional reach below a platform. Stay
/// below even the souq roof at 4.32 m for the standard pad underneath it.
pub fn pad_in_reach(pos: Vec3, pad: Vec3, kind: &str) -> bool {
    let grace = if kind == "power" { 0.8 } else { 0.4 };
    (-1.0..=pad_height(kind) + grace).contains(&(pos[1] - pad[1]))
        && dist_xz(pos, pad) <= crate::maps::PICKUP_RADIUS + 1.6
}

/// At 10 Hz, a rival can cross a pad between two poses. Clip the segment
/// to the height band and find the closest horizontal point in that band.
/// No network allowance for server-controlled cars.
pub fn crosses_pad(start: Vec3, end: Vec3, pad: Vec3, kind: &str) -> bool {
    use crate::maps::PICKUP_RADIUS as R;
    if start[0].min(end[0]) > pad[0] + R || start[0].max(end[0]) < pad[0] - R
        || start[2].min(end[2]) > pad[2] + R || start[2].max(end[2]) < pad[2] - R {
        return false;
    }
    let max_y = pad_height(kind);
    let local = sub(start, pad);
    let y = end[1] - pad[1];
    if y.min(local[1]) > max_y || y.max(local[1]) < -1.0 { return false; }
    let [dx, dy, dz] = sub(end, start);
    let (lo, hi) = if dy == 0.0 { (0., 1.) } else {
        let a = (-1.0 - local[1]) / dy;
        let b = (max_y - local[1]) / dy;
        (a.min(b).clamp(0., 1.), a.max(b).clamp(0., 1.))
    };
    let d2 = dx * dx + dz * dz;
    let t = if d2 > 0. { (-(local[0] * dx + local[2] * dz) / d2).clamp(lo, hi) } else { hi };
    (local[0] + dx * t).powi(2) + (local[2] + dz * t).powi(2) <= R * R
}

// ---------------------------------------------------------------- match timing / combat constants
pub const COUNTDOWN_S: f32 = 3.0;
pub const RESULTS_S: f32 = 8.0;
pub const RESPAWN_DELAY_S: f32 = 2.0;
pub const SPAWN_SHIELD_S: f32 = 1.5;
pub const MAX_HEALTH: f32 = 100.0;
pub const MAX_HEAT: f32 = 100.0;
pub const MAX_PLAYERS: u32 = 8;
pub const DEFAULT_KILL_TARGET: u32 = 10;
pub const DEFAULT_TIME_LIMIT_S: u32 = 300;
pub const FREEZE_S: f32 = 1.3;
pub const THAW_GUARD_US: i64 = 4_500_000;

/// Humans and rivals share each victim's deadline. A protected hit does
/// chip damage but never moves that deadline in either direction.
pub fn freeze_ready(thaw_us: i64, now_us: i64) -> bool {
    thaw_us == 0 || now_us >= thaw_us.saturating_add(THAW_GUARD_US)
}

// ---------------------------------------------------------------- movement validation
/// Game top speed is 44-46 m/s; boost, flips, ramps and falls go above it. This is the hard cap.
pub const MAX_SPEED: f32 = 75.0;
/// Extra distance allowed per update for jitter / server-side dt error.
pub const MOVE_SLACK_M: f32 = 4.0;
/// Past this multiple of the allowed distance an update is rejected outright instead of clamped.
pub const REJECT_FACTOR: f32 = 3.0;
/// Updates closer together than this are dropped (client sends 15-20 Hz).
pub const MIN_UPDATE_INTERVAL_S: f32 = 0.03;
/// Biggest dt credited to one update (a stalled client cannot "bank" a teleport).
pub const MAX_CREDIT_DT_S: f32 = 1.0;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum MoveVerdict {
    Accept { pos: Vec3, vel: Vec3 },
    /// Accepted but moved back toward the last position (client must snap: correction).
    Clamp { pos: Vec3, vel: Vec3 },
    Reject,
}

/// Validate an owner-reported position against the last accepted one.
/// `speed_mult` comes from the speed upgrade. `bounds_radius` / `floor_y` from the map.
pub fn validate_move(last: Vec3, new_pos: Vec3, new_vel: Vec3, dt_s: f32, speed_mult: f32,
                     bounds_radius: f32, floor_y: f32) -> MoveVerdict {
    if !finite(new_pos) || !finite(new_vel) {
        return MoveVerdict::Reject;
    }
    let cap = MAX_SPEED * speed_mult;
    let dt = dt_s.clamp(0.0, MAX_CREDIT_DT_S);
    let allowed = cap * dt + MOVE_SLACK_M;
    let d = dist(last, new_pos);
    if d > allowed * REJECT_FACTOR {
        return MoveVerdict::Reject;
    }
    let mut clamped = false;
    let mut pos = new_pos;
    if d > allowed {
        let t = allowed / d;
        pos = [last[0] + (new_pos[0] - last[0]) * t, last[1] + (new_pos[1] - last[1]) * t,
               last[2] + (new_pos[2] - last[2]) * t];
        clamped = true;
    }
    // Arena containment: a little outside the wall is fine (wall push), far outside is not.
    let r = (pos[0] * pos[0] + pos[2] * pos[2]).sqrt();
    let rmax = bounds_radius + 6.0;
    if r > rmax {
        pos[0] *= rmax / r;
        pos[2] *= rmax / r;
        clamped = true;
    }
    if pos[1] < floor_y - 10.0 {
        pos[1] = floor_y - 10.0;
        clamped = true;
    }
    let mut vel = new_vel;
    let s = len(vel);
    if s > cap {
        vel = [vel[0] * cap / s, vel[1] * cap / s, vel[2] * cap / s];
    }
    if clamped { MoveVerdict::Clamp { pos, vel } } else { MoveVerdict::Accept { pos, vel } }
}

// ---------------------------------------------------------------- weapons
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Aim {
    /// Must be close to the fired ray: lateral miss <= max(min_m, distance * tan(cone)).
    Ray { cone_deg: f32, min_m: f32 },
    /// A simulated arc and the pool beneath an impact.
    Napalm,
    /// Guided: victim must be inside a wide cone at fire time-ish.
    Guided { cone_deg: f32 },
    /// Dropped (mines): victim must be within `radius` of the fire origin.
    Dropped { radius: f32 },
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct WeaponSpec {
    pub id: &'static str,
    /// Max total damage one fire event can do to one victim (direct + splash + burn).
    pub cap_per_victim: f32,
    /// Max distance from the fire origin to the victim when the hit is reported.
    pub range_m: f32,
    /// Hits are accepted up to this long after the shot (flight / fuse / burn time).
    pub max_age_s: f32,
    pub cooldown_s: f32,
    /// Ammo pickup kind this consumes (None = unlimited primary).
    pub uses_ammo: bool,
    /// Heat cost (rockets).
    pub heat_cost: f32,
    pub aim: Aim,
}

/// Machine gun: one fire event = one trigger burst of up to 1 s (11 rounds x 1.5).
pub const MG: WeaponSpec = WeaponSpec { id: "mg", cap_per_victim: 11.0 * 1.5 + 0.5, range_m: 150.0,
    max_age_s: 1.8, cooldown_s: 0.9, uses_ammo: false, heat_cost: 0.0,
    aim: Aim::Ray { cone_deg: 8.0, min_m: 4.0 } };
pub const WEAPONS: &[WeaponSpec] = &[
    MG,
    WeaponSpec { id: "rocket", cap_per_victim: 22.0 + 26.0, range_m: 150.0, max_age_s: 4.0, cooldown_s: 0.7,
        uses_ammo: false, heat_cost: 20.0, aim: Aim::Ray { cone_deg: 12.0, min_m: 8.5 } },
    WeaponSpec { id: "homing", cap_per_victim: 12.0 + 14.0, range_m: 190.0, max_age_s: 4.5, cooldown_s: 0.45,
        uses_ammo: true, heat_cost: 0.0, aim: Aim::Guided { cone_deg: 75.0 } },
    WeaponSpec { id: "power", cap_per_victim: 42.0 + 30.0, range_m: 180.0, max_age_s: 5.5, cooldown_s: 1.0,
        uses_ammo: true, heat_cost: 0.0, aim: Aim::Guided { cone_deg: 75.0 } },
    // napalm: up to 12 splash + 45 from 4.5 s exposure (one ignition per car)
    WeaponSpec { id: "napalm", cap_per_victim: 12.0 + 45.0, range_m: 90.0, max_age_s: 8.0, cooldown_s: 0.9,
        uses_ammo: true, heat_cost: 0.0, aim: Aim::Napalm },
    WeaponSpec { id: "mines", cap_per_victim: 32.0, range_m: 6.5 + 4.0, max_age_s: 41.0, cooldown_s: 0.55,
        uses_ammo: true, heat_cost: 0.0, aim: Aim::Dropped { radius: 6.5 + 4.0 } },
    WeaponSpec { id: "freeze", cap_per_victim: 6.0, range_m: 150.0, max_age_s: 3.0, cooldown_s: 1.0,
        uses_ammo: true, heat_cost: 0.0, aim: Aim::Guided { cone_deg: 60.0 } },
];

pub fn weapon(id: &str) -> Option<&'static WeaponSpec> { WEAPONS.iter().find(|w| w.id == id) }

/// Ammo granted by a weapon pad (SpecialWeapons.WEAPONS[kind].ammo), and the carry cap.
pub fn pad_ammo(kind: &str) -> u32 {
    match kind { "homing" => 4, "napalm" => 3, "power" => 1, "mines" => 3, "freeze" => 2, _ => 0 }
}
pub fn ammo_cap(kind: &str) -> u32 { pad_ammo(kind) * if kind == "homing" { 2 } else { 1 } }

/// Seconds a cooldown check tolerates for network jitter (fraction of the cooldown).
pub const COOLDOWN_TOLERANCE: f32 = 0.85;
/// Fire origin must be within this distance of the shooter's last accepted car position.
pub const MUZZLE_SLACK_M: f32 = 8.0;
/// Extra range for victim movement during flight + report latency.
pub const RANGE_SLACK_M: f32 = 12.0;
/// Extra age allowed for report latency.
pub const AGE_SLACK_S: f32 = 0.6;

pub fn cooldown_ok(spec: &WeaponSpec, since_last_s: f32) -> bool {
    since_last_s >= spec.cooldown_s * COOLDOWN_TOLERANCE
}

pub fn muzzle_ok(car_pos: Vec3, origin: Vec3) -> bool {
    finite(origin) && dist(car_pos, origin) <= MUZZLE_SLACK_M
}

/// Normalise a client direction; None if it is garbage.
pub fn norm_dir(d: Vec3) -> Option<Vec3> {
    let l = len(d);
    if !l.is_finite() || l < 1e-3 { None } else { Some([d[0] / l, d[1] / l, d[2] / l]) }
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum HitError { TooOld, OutOfRange, OffLine, NothingLeft, BadAmount }

// Match SpecialOrdnance and the private bot simulation. Checking a straight
// cone rejected burns just downhill of a long throw, yet let distant cars
// far to the side report damage. Sample the vertical spill along the arc.
// With 16 steps even the fastest point is within 4.6 m of a sample. The
// short 11 m tolerance covers the 6 m pool and pose sampling. All distances
// are relative to the recorded origin. No new table or per-frame simulation.
pub const NAPALM_SPEED: f32 = 54.;
pub const NAPALM_LIFE: f32 = 1.45;
pub const NAPALM_GRAVITY: f32 = 32.;
pub const NAPALM_SPILL: f32 = 12.;

fn near_napalm(to: Vec3, dir: Vec3, age_s: f32) -> bool {
    let last = (age_s + AGE_SLACK_S).clamp(0., NAPALM_LIFE);
    (0..=16).any(|step| {
        let t = last * step as f32 / 16.;
        let travel = NAPALM_SPEED * t;
        let dx = to[0] - dir[0] * travel;
        let dz = to[2] - dir[2] * travel;
        let y = to[1] - (dir[1] * travel - 0.5 * NAPALM_GRAVITY * t * t);
        let dy = y - y.clamp(-NAPALM_SPILL, 0.);
        dx * dx + dy * dy + dz * dz <= 11. * 11.
    })
}

/// Validate a reported hit and return the damage to apply (before armour / firepower).
/// `already` is what this fire event has already dealt to this victim.
pub fn validate_hit(spec: &WeaponSpec, origin: Vec3, dir: Vec3, victim_pos: Vec3, age_s: f32,
                    claimed: f32, already: f32, firepower_mult: f32) -> Result<f32, HitError> {
    if !claimed.is_finite() || claimed <= 0.0 {
        return Err(HitError::BadAmount);
    }
    if age_s > spec.max_age_s + AGE_SLACK_S || age_s < -AGE_SLACK_S {
        return Err(HitError::TooOld);
    }
    let to = sub(victim_pos, origin);
    let d = len(to);
    if d > spec.range_m + RANGE_SLACK_M {
        return Err(HitError::OutOfRange);
    }
    match spec.aim {
        Aim::Napalm => {
            if !near_napalm(to, dir, age_s) {
                return Err(HitError::OffLine);
            }
        }
        Aim::Ray { cone_deg, min_m } => {
            let along = dot(to, dir);
            let lateral = (d * d - along * along).max(0.0).sqrt();
            let allowed = min_m.max(along.max(0.0) * cone_deg.to_radians().tan());
            if along < -min_m || lateral > allowed {
                return Err(HitError::OffLine);
            }
        }
        Aim::Guided { cone_deg } => {
            // Close targets can be anywhere around (missile turns); far ones must be ahead.
            if d > 15.0 && dot(to, dir) / d < cone_deg.to_radians().cos() {
                return Err(HitError::OffLine);
            }
        }
        Aim::Dropped { radius } => {
            if d > radius {
                return Err(HitError::OutOfRange);
            }
        }
    }
    let cap = spec.cap_per_victim * firepower_mult;
    let left = cap - already;
    if left <= 0.01 {
        return Err(HitError::NothingLeft);
    }
    Ok(claimed.min(left))
}

/// Plain rockets steer weakly toward the lock the client declared at fire time
/// (Projectile.homing_rate = 1 rad/s, lock dropped past 60 deg off the nose). A rocket that has
/// turned at most ROCKET_HOMING_RAD_S * t lies within half that angle of its launch ray (the
/// chord of a constant-rate turn is the extreme case), so for the declared target only, the
/// launch-ray cone widens by that bend, capped at ROCKET_BEND_MAX_DEG.
pub const ROCKET_HOMING_RAD_S: f32 = 1.0;
pub const ROCKET_BEND_MAX_DEG: f32 = 45.0;

/// validate_hit for a plain rocket that hit the target it was locked on at launch.
pub fn validate_rocket_homed(spec: &WeaponSpec, origin: Vec3, dir: Vec3, victim_pos: Vec3, age_s: f32,
                             claimed: f32, already: f32, firepower_mult: f32) -> Result<f32, HitError> {
    let mut s = *spec;
    if let Aim::Ray { cone_deg, min_m } = spec.aim {
        let bend = (ROCKET_HOMING_RAD_S * age_s.max(0.0) * 0.5).to_degrees().min(ROCKET_BEND_MAX_DEG);
        s.aim = Aim::Ray { cone_deg: cone_deg + bend, min_m };
    }
    validate_hit(&s, origin, dir, victim_pos, age_s, claimed, already, firepower_mult)
}

/// MG bursts share one fire event (one shot_id per ~0.9 s burst), but the car keeps turning and
/// re-aiming while it fires, so later rounds leave the burst's first ray. Those rounds are
/// checked instead from the shooter's latest accepted pose: the victim must sit inside the game's
/// own MG aim-assist cone (Combatant.lock_cone_deg = 26) around the car's nose, plus slack. A
/// client can therefore only hit what an honest client's lock could have hit at that moment.
pub const MG_REAIM_CONE_DEG: f32 = 30.0;

/// Nose direction (-Z forward, Godot convention) of a car with rotation quaternion (x, y, z, w).
pub fn nose(qx: f32, qy: f32, qz: f32, qw: f32) -> Vec3 {
    [-2.0 * (qx * qz + qw * qy), -2.0 * (qy * qz - qw * qx), -(1.0 - 2.0 * (qx * qx + qy * qy))]
}

/// validate_hit for an MG round that left its burst's ray: same age / range / cap rules, aim
/// checked from `shooter_pos` along `shooter_nose` within MG_REAIM_CONE_DEG.
pub fn validate_mg_reaim(spec: &WeaponSpec, shooter_pos: Vec3, shooter_nose: Vec3, victim_pos: Vec3,
                         age_s: f32, claimed: f32, already: f32, firepower_mult: f32) -> Result<f32, HitError> {
    let mut s = *spec;
    s.aim = Aim::Ray { cone_deg: MG_REAIM_CONE_DEG, min_m: 4.0 };
    validate_hit(&s, shooter_pos, shooter_nose, victim_pos, age_s, claimed, already, firepower_mult)
}

pub const RAM_MIN_SPEED: f32 = 10.0;
pub const RAM_DMG_PER_MS: f32 = 0.62;
pub const RAM_MAX_DMG: f32 = 30.0;
pub const RAM_MAX_GAP_M: f32 = 9.0;
pub const RAM_COOLDOWN_S: f32 = 1.0;

pub struct Chassis {
    pub pos: Vec3,
    pub vel: Vec3,
    pub nose: Vec3,
    pub max_health: f32,
}

/// Each driver pays out only their share of the closing speed along the
/// contact axis. Grazing, falling and getting rear-ended do not deal damage.
/// Class mass uses base health, never current HP or in-match armor upgrades.
pub fn validate_ram(a: Chassis, b: Chassis, claimed_closing: f32) -> Option<f32> {
    if !claimed_closing.is_finite() || dist(a.pos, b.pos) > RAM_MAX_GAP_M {
        return None;
    }
    let n = norm_dir([b.pos[0] - a.pos[0], 0., b.pos[2] - a.pos[2]])?;
    // Allow 3 m/s of packet timing error on the projected relative velocity.
    let closing = claimed_closing.min(dot(sub(a.vel, b.vel), n) + 3.0);
    let thrust = dot(a.vel, n);
    if closing <= RAM_MIN_SPEED || thrust < 6.0 {
        return None;
    }
    let share = (thrust / closing).clamp(0., 1.);
    let mass = (a.max_health / b.max_health).sqrt().clamp(0.8, 1.25);
    let side = norm_dir([b.nose[0], 0., b.nose[2]])
        .map_or(1., |forward| 1. - dot(n, forward).abs().min(1.));
    Some(((closing - RAM_MIN_SPEED) * RAM_DMG_PER_MS * share * mass * (1. + 0.25 * side))
        .min(RAM_MAX_DMG))
}

// ---------------------------------------------------------------- in-match salvage upgrades (V8 style)
pub const UPGRADE_MAX_LEVEL: u8 = 3;
pub const SALVAGE_PER_DROP: u32 = 2;
pub const SALVAGE_REACH_M: f32 = 5.0;

pub fn upgrade_cost(current_level: u8) -> u32 { 2 + 2 * current_level as u32 }
/// Damage taken multiplier.
pub fn armor_mult(level: u8) -> f32 { 1.0 - 0.08 * level.min(UPGRADE_MAX_LEVEL) as f32 }
/// Damage dealt multiplier (raises the per-victim cap).
pub fn firepower_mult(level: u8) -> f32 { 1.0 + 0.06 * level.min(UPGRADE_MAX_LEVEL) as f32 }
/// Speed cap multiplier for movement validation.
pub fn speed_mult(level: u8) -> f32 { 1.0 + 0.05 * level.min(UPGRADE_MAX_LEVEL) as f32 }

// ---------------------------------------------------------------- lobby car choice
/// Only exact, canonical choices are accepted. The server assigns the chassis.
/// A finish cannot smuggle a stat or a different body into the simulation.
pub fn car_chassis(token: &str) -> Option<&'static str> {
    crate::roster::DRIVERS.iter().find(|d| d.tokens.contains(&token)).map(|d| d.chassis)
}

/// (max health, top-speed multiplier) per lobby car. Client mirror: OnlineLobby.stats.
pub fn car_stats(variant: &str) -> (f32, f32) {
    match car_chassis(variant).unwrap_or("balanced") {
        "speed" => (85.0, 1.10),
        "armor" => (125.0, 0.92),
        _ => (MAX_HEALTH, 1.0),
    }
}

/// On the pitch every car uses identical physics, including the server's
/// movement limits. The Garage choice is cosmetic even on later kickoffs.
pub fn match_car_stats(mode: &str, variant: &str) -> (f32, f32) {
    if mode == crate::heatball::ID { (MAX_HEALTH, 1.) } else { car_stats(variant) }
}

// ---------------------------------------------------------------- persistent progression
pub const XP_PER_MATCH: u64 = 100;
pub const XP_PER_KILL: u64 = 100;
pub const XP_WIN: u64 = 300;

pub fn match_xp(kills: u32, won: bool) -> u64 {
    XP_PER_MATCH + XP_PER_KILL * kills as u64 + if won { XP_WIN } else { 0 }
}

/// Level n needs 500 * n * (n - 1) total XP (1000 for L2, 3000 for L3, 6000 for L4...).
pub fn level_for_xp(xp: u64) -> u32 {
    let mut lvl = 1u32;
    while 500 * (lvl as u64 + 1) * lvl as u64 <= xp {
        lvl += 1;
    }
    lvl
}

/// Cosmetic unlocks by level. Cosmetics only: nothing here changes how a car performs.
pub const LEVEL_UNLOCKS: &[(u32, &str)] = &[
    (1, "paint_stock"), (2, "paint_rust"), (3, "decal_flames"), (5, "horn_air"),
    (8, "paint_chrome"), (10, "wheels_spiked"),
];

pub fn unlocks_up_to(level: u32) -> impl Iterator<Item = &'static str> {
    LEVEL_UNLOCKS.iter().filter(move |(l, _)| *l <= level).map(|(_, id)| *id)
}

// ---------------------------------------------------------------- modes
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Standing { pub mp_id: u64, pub team: u8, pub kills: u32, pub deaths: u32, pub score: i32, pub health: f32 }

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Outcome { Player(u64), Team(u8), Draw }

/// Per-mode hooks. Add a mode: implement this and list it in `mode()`.
pub trait ModeRules: Sync {
    fn id(&self) -> &'static str;
    /// 0 = free for all, otherwise the number of teams (team ids 1..=n).
    fn teams(&self) -> u8;
    fn spawn_group(&self, team: u8) -> &'static str {
        match team { 1 => "team_a", 2 => "team_b", _ => "ffa" }
    }
    fn friendly_fire(&self) -> bool { false }
    /// Score change for the killer (None = environment / suicide) and for the victim.
    fn on_kill(&self, killer_team: Option<u8>, victim_team: u8) -> (i32, i32) {
        let _ = (killer_team, victim_team);
        (1, 0)
    }
    /// A mode may need pre-elimination scores. Fetch them lazily so standard
    /// deathmatch and team modes still need no extra database reads.
    fn score_elimination(&self, killer_team: Option<u8>, victim_team: u8, _victim: u64,
                         _living: &dyn Fn() -> Vec<(u64, i32)>) -> (i32, i32) {
        self.on_kill(killer_team, victim_team)
    }
    fn apply_score(&self, current: i32, delta: i32) -> i32 { current + delta }
    /// Checked after every kill: Some(winner) ends the match.
    fn check_win(&self, standings: &[Standing], kill_target: u32) -> Option<Outcome>;
    /// Called when the clock runs out.
    fn time_up(&self, standings: &[Standing]) -> Outcome;
}

pub struct Deathmatch;
pub struct TeamDeathmatch;

fn best_player(standings: &[Standing]) -> Outcome {
    let mut sorted: Vec<&Standing> = standings.iter().collect();
    sorted.sort_by(|a, b| b.score.cmp(&a.score).then(a.deaths.cmp(&b.deaths)));
    match sorted.as_slice() {
        [] => Outcome::Draw,
        [one] => Outcome::Player(one.mp_id),
        [a, b, ..] if a.score == b.score && a.deaths == b.deaths => Outcome::Draw,
        [a, ..] => Outcome::Player(a.mp_id),
    }
}

fn team_kills(standings: &[Standing], team: u8) -> i32 {
    standings.iter().filter(|s| s.team == team).map(|s| s.score.max(0)).sum()
}

impl ModeRules for Deathmatch {
    fn id(&self) -> &'static str { "deathmatch" }
    fn teams(&self) -> u8 { 0 }
    fn friendly_fire(&self) -> bool { true }
    fn on_kill(&self, killer_team: Option<u8>, _victim_team: u8) -> (i32, i32) {
        // Killed by the arena / yourself: lose a point, like Twisted Metal suicides.
        if killer_team.is_some() { (1, 0) } else { (0, -1) }
    }
    fn check_win(&self, standings: &[Standing], kill_target: u32) -> Option<Outcome> {
        standings.iter().find(|s| s.score >= kill_target as i32).map(|s| Outcome::Player(s.mp_id))
    }
    fn time_up(&self, standings: &[Standing]) -> Outcome { best_player(standings) }
}

impl ModeRules for TeamDeathmatch {
    fn id(&self) -> &'static str { "team_deathmatch" }
    fn teams(&self) -> u8 { 2 }
    // Losing a point to the arena can only spend points earned by this seat.
    // Treat negative pre-update seats as empty, including on their first KO.
    fn apply_score(&self, current: i32, delta: i32) -> i32 { (current.max(0) + delta).max(0) }
    fn on_kill(&self, killer_team: Option<u8>, victim_team: u8) -> (i32, i32) {
        match killer_team {
            Some(t) if t != victim_team => (1, 0),
            _ => (0, -1),
        }
    }
    fn check_win(&self, standings: &[Standing], kill_target: u32) -> Option<Outcome> {
        (1..=2u8).find(|t| team_kills(standings, *t) >= kill_target as i32).map(Outcome::Team)
    }
    fn time_up(&self, standings: &[Standing]) -> Outcome {
        let (a, b) = (team_kills(standings, 1), team_kills(standings, 2));
        if a > b { Outcome::Team(1) } else if b > a { Outcome::Team(2) } else { Outcome::Draw }
    }
}

/// Mark the living driver with the highest positive score. The smaller
/// match_player id wins ties so row order and reconnects never move the mark.
pub struct Bounty;

impl ModeRules for Bounty {
    fn id(&self) -> &'static str { "bounty" }
    fn teams(&self) -> u8 { 0 }
    fn friendly_fire(&self) -> bool { true }
    fn score_elimination(&self, killer_team: Option<u8>, _victim_team: u8, victim: u64,
                         living: &dyn Fn() -> Vec<(u64, i32)>) -> (i32, i32) {
        if killer_team.is_none() { return (0, 0); }
        let mark = living().into_iter()
            .filter(|&(_, score)| score > 0)
            .max_by_key(|&(id, score)| (score, std::cmp::Reverse(id)));
        if mark.map(|(id, _)| id) == Some(victim) { (3, 0) } else { (1, 0) }
    }
    fn check_win(&self, standings: &[Standing], kill_target: u32) -> Option<Outcome> {
        Deathmatch.check_win(standings, kill_target)
    }
    fn time_up(&self, standings: &[Standing]) -> Outcome {
        standings.iter()
            .min_by_key(|s| (std::cmp::Reverse(s.score), s.deaths, s.mp_id))
            .map_or(Outcome::Draw, |s| Outcome::Player(s.mp_id))
    }
}

static BOUNTY: Bounty = Bounty;
static DEATHMATCH: Deathmatch = Deathmatch;
static TEAM_DEATHMATCH: TeamDeathmatch = TeamDeathmatch;

pub fn mode(id: &str) -> Option<&'static dyn ModeRules> {
    match id {
        crate::royale::ID => Some(&crate::royale::DustCrown),
        crate::duos::ID => Some(&crate::duos::Duos),
        "deathmatch" => Some(&DEATHMATCH),
        crate::heatball::ID => Some(&crate::heatball::Heatball),
        "bounty" => Some(&BOUNTY),
        "team_deathmatch" => Some(&TEAM_DEATHMATCH),
        _ => None,
    }
}

/// Team for a new joiner: the smaller team (ties -> team 1). 0 in free-for-all.
pub fn pick_team(teams: u8, counts: &[u32]) -> u8 {
    if teams == 0 { return 0; }
    (1..=teams).min_by_key(|t| counts.get((*t - 1) as usize).copied().unwrap_or(0)).unwrap_or(1)
}

/// Choose the first start by seed, then maximize the distance to the closest occupied start.
pub fn pick_spawn(candidates: &[Vec3], enemies: &[Vec3], salt: u64) -> usize {
    if candidates.is_empty() { return 0; }
    if enemies.is_empty() { return (salt % candidates.len() as u64) as usize; }
    let mut best = 0;
    let mut best_d = f32::MIN;
    for (i, c) in candidates.iter().enumerate() {
        let d = enemies.iter().map(|e| dist(*c, *e)).fold(f32::MAX, f32::min);
        if d > best_d + 0.01 { best_d = d; best = i; }
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;

    const R: f32 = 98.0;

    #[test]
    fn napalm_validates_a_downhill_pool_and_rejects_sideways_or_early_claims() {
        let spec = weapon("napalm").unwrap();
        let dir = norm_dir([0., 0.45, -1.]).unwrap();
        let check = |v, age, prior| validate_hit(spec, [0.; 3], dir, v, age, 2.5, prior, 1.);
        assert_eq!(check([0., -3., -68.], 3., 12.), Ok(2.5));
        assert_eq!(check([0., -12., -68.], 5., 54.5), Ok(2.5));
        assert_eq!(check([0., -12., -68.], 5., 57.), Err(HitError::NothingLeft));
        assert_eq!(check([22., 1., -68.], 3., 0.), Err(HitError::OffLine));
        assert_eq!(check([0., -38., -68.], 3., 0.), Err(HitError::OffLine));
        assert_eq!(check([0., -3., -68.], 0.1, 0.), Err(HitError::OffLine));
    }

    #[test]
    fn wing_requires_a_real_jump_but_grants_an_airborne_crossing() {
        let wing = [108., 11.57, 67.];
        for y in [0.9, 10., 18., 32.] {
            assert!(!pad_in_reach([108., y, 67.], wing, "power"));
        }
        assert!(pad_in_reach([108., 16.07, 67.], wing, "power"));
        assert!(!pad_in_reach([114., 13., 67.], wing, "power"));
        assert!(!pad_in_reach([0., 4.32, 0.], [0.; 3], "freeze"));
        assert!(crosses_pad([108., 15.1, 63.], [108., 16.4, 71.], wing, "power"));
        assert!(!crosses_pad([108., 0.9, 63.], [108., 0.9, 71.], wing, "power"));
        assert!(!crosses_pad([108., 16.2, 60.], [108., 17., 67.], wing, "power"));
        assert!(!crosses_pad([111.5, 13., 63.], [111.5, 13., 71.], wing, "power"));
    }

    #[test]
    fn move_normal_is_accepted() {
        let v = validate_move([0.0, 1.0, 0.0], [2.0, 1.0, 0.0], [40.0, 0.0, 0.0], 0.05, 1.0, R, -5.0);
        assert!(matches!(v, MoveVerdict::Accept { .. }));
    }

    #[test]
    fn move_slightly_too_far_is_clamped() {
        // allowed = 75 * 0.1 + 4 = 11.5 m; 20 m -> clamp to 11.5 m
        match validate_move([0.0, 1.0, 0.0], [20.0, 1.0, 0.0], [0.0; 3], 0.1, 1.0, R, -5.0) {
            MoveVerdict::Clamp { pos, .. } => assert!((pos[0] - 11.5).abs() < 0.01),
            v => panic!("{v:?}"),
        }
    }

    #[test]
    fn teleport_is_rejected() {
        let v = validate_move([0.0, 1.0, 0.0], [80.0, 1.0, 0.0], [0.0; 3], 0.1, 1.0, R, -5.0);
        assert_eq!(v, MoveVerdict::Reject);
        // a stalled client cannot bank time: 10 s of silence still only credits 1 s
        let v = validate_move([0.0, 1.0, 0.0], [0.0, 1.0, 300.0], [0.0; 3], 10.0, 1.0, R, -5.0);
        assert_eq!(v, MoveVerdict::Reject);
    }

    #[test]
    fn move_rejects_nan_and_clamps_speed_and_bounds() {
        assert_eq!(validate_move([0.0; 3], [f32::NAN, 0.0, 0.0], [0.0; 3], 0.1, 1.0, R, -5.0), MoveVerdict::Reject);
        match validate_move([0.0; 3], [1.0, 0.0, 0.0], [500.0, 0.0, 0.0], 0.1, 1.0, R, -5.0) {
            MoveVerdict::Accept { vel, .. } => assert!((len(vel) - MAX_SPEED).abs() < 0.01),
            v => panic!("{v:?}"),
        }
        match validate_move([100.0, 1.0, 0.0], [106.0, 1.0, 0.0], [0.0; 3], 0.1, 1.0, R, -5.0) {
            MoveVerdict::Clamp { pos, .. } => assert!((pos[0] - (R + 6.0)).abs() < 0.01),
            v => panic!("{v:?}"),
        }
    }

    #[test]
    fn speed_upgrade_raises_the_cap() {
        // 12 m in 0.1 s: over 11.5 base, under 75*1.15*0.1+4 = 12.6 with speed level 3
        assert!(matches!(validate_move([0.0; 3], [12.0, 0.0, 0.0], [0.0; 3], 0.1, 1.0, R, -5.0), MoveVerdict::Clamp { .. }));
        assert!(matches!(validate_move([0.0; 3], [12.0, 0.0, 0.0], [0.0; 3], 0.1, speed_mult(3), R, -5.0), MoveVerdict::Accept { .. }));
    }

    fn rocket() -> &'static WeaponSpec { weapon("rocket").unwrap() }

    #[test]
    fn rocket_hit_on_line_is_capped_per_victim() {
        let dmg = validate_hit(rocket(), [0.0; 3], [0.0, 0.0, -1.0], [0.5, 0.0, -30.0], 0.6, 100.0, 0.0, 1.0);
        assert_eq!(dmg, Ok(48.0));
        let again = validate_hit(rocket(), [0.0; 3], [0.0, 0.0, -1.0], [0.5, 0.0, -30.0], 0.7, 10.0, 48.0, 1.0);
        assert_eq!(again, Err(HitError::NothingLeft));
    }

    #[test]
    fn mg_reaim_follows_the_shooters_nose() {
        let mg = weapon("mg").unwrap();
        // identity rotation: nose is -Z
        let n = nose(0.0, 0.0, 0.0, 1.0);
        assert!((n[2] + 1.0).abs() < 1e-5 && n[0].abs() < 1e-5);
        // turned 90 deg left (yaw +90 about Y): nose is -X
        let h = std::f32::consts::FRAC_PI_4;
        let n = nose(0.0, h.sin(), 0.0, h.cos());
        assert!((n[0] + 1.0).abs() < 1e-4, "{n:?}");
        // 20 deg off the nose at 25 m: inside the aim-assist cone
        let v = [-25.0 * 20f32.to_radians().sin(), 0.0, -25.0 * 20f32.to_radians().cos()];
        assert!(validate_mg_reaim(mg, [0.0; 3], nose(0.0, 0.0, 0.0, 1.0), v, 0.5, 3.5, 0.0, 1.0).is_ok());
        // 60 deg off, or behind: still rejected
        let v = [-25.0 * 60f32.to_radians().sin(), 0.0, -25.0 * 60f32.to_radians().cos()];
        assert_eq!(validate_mg_reaim(mg, [0.0; 3], nose(0.0, 0.0, 0.0, 1.0), v, 0.5, 3.5, 0.0, 1.0), Err(HitError::OffLine));
        assert_eq!(validate_mg_reaim(mg, [0.0; 3], nose(0.0, 0.0, 0.0, 1.0), [0.0, 0.0, 25.0], 0.5, 3.5, 0.0, 1.0), Err(HitError::OffLine));
    }

    #[test]
    fn hits_behind_or_off_line_or_far_or_late_are_rejected() {
        let r = rocket();
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, 40.0], 0.5, 10.0, 0.0, 1.0), Err(HitError::OffLine));
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [40.0, 0.0, -40.0], 0.5, 10.0, 0.0, 1.0), Err(HitError::OffLine));
        // Homing bend (logged smoke-test rejections): a locked rocket 31.7 deg off its launch ray
        // after 1.57 s, and 12.1 deg after 0.87 s, are honest hits on the declared target.
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [45.4, 0.0, -73.5], 1.57, 10.0, 0.0, 1.0), Err(HitError::OffLine));
        assert!(validate_rocket_homed(r, [0.0; 3], [0.0, 0.0, -1.0], [45.4, 0.0, -73.5], 1.57, 10.0, 0.0, 1.0).is_ok());
        assert!(validate_rocket_homed(r, [0.0; 3], [0.0, 0.0, -1.0], [12.0, 0.0, -56.2], 0.87, 10.0, 0.0, 1.0).is_ok());
        // ...but the bend is bounded by time: 45 deg off after 0.5 s (max 12 + 14.3) is still refused,
        // and nothing gets past 12 + 45 deg however long it flew.
        assert_eq!(validate_rocket_homed(r, [0.0; 3], [0.0, 0.0, -1.0], [50.0, 0.0, -50.0], 0.5, 10.0, 0.0, 1.0), Err(HitError::OffLine));
        assert_eq!(validate_rocket_homed(r, [0.0; 3], [0.0, 0.0, -1.0], [60.0, 0.0, -30.0], 3.9, 10.0, 0.0, 1.0), Err(HitError::OffLine));
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, -400.0], 0.5, 10.0, 0.0, 1.0), Err(HitError::OutOfRange));
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, -20.0], 9.0, 10.0, 0.0, 1.0), Err(HitError::TooOld));
        assert_eq!(validate_hit(r, [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, -20.0], 0.5, -5.0, 0.0, 1.0), Err(HitError::BadAmount));
    }

    #[test]
    fn splash_near_the_shooter_is_allowed() {
        // victim 3 m to the side of a point-blank rocket: inside the 8.5 m splash allowance
        assert!(validate_hit(rocket(), [0.0; 3], [0.0, 0.0, -1.0], [3.0, 0.0, -2.0], 0.1, 20.0, 0.0, 1.0).is_ok());
    }

    #[test]
    fn guided_and_mines() {
        let h = weapon("homing").unwrap();
        // homing can curve onto a target 45 degrees off
        assert!(validate_hit(h, [0.0; 3], [0.0, 0.0, -1.0], [40.0, 0.0, -40.0], 1.5, 26.0, 0.0, 1.0).is_ok());
        assert_eq!(validate_hit(h, [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, 60.0], 1.5, 26.0, 0.0, 1.0), Err(HitError::OffLine));
        let m = weapon("mines").unwrap();
        assert!(validate_hit(m, [0.0; 3], [0.0, 0.0, -1.0], [5.0, 0.0, 5.0], 20.0, 32.0, 0.0, 1.0).is_ok());
        assert_eq!(validate_hit(m, [0.0; 3], [0.0, 0.0, -1.0], [30.0, 0.0, 0.0], 20.0, 32.0, 0.0, 1.0), Err(HitError::OutOfRange));
    }

    #[test]
    fn firepower_raises_the_cap() {
        let d = validate_hit(rocket(), [0.0; 3], [0.0, 0.0, -1.0], [0.0, 0.0, -10.0], 0.2, 100.0, 0.0, firepower_mult(3));
        assert!((d.unwrap() - 48.0 * 1.18).abs() < 0.01);
    }

    #[test]
    fn freeze_window_is_owned_by_the_target() {
        assert!(freeze_ready(0, 1));
        let thaw = 10_000_000 + (FREEZE_S * 1_000_000.) as i64;
        for at in [10_000_000, 11_000_000, thaw, 12_000_000, 13_000_000, 15_799_999] {
            assert!(!freeze_ready(thaw, at));
        }
        assert!(freeze_ready(thaw, 15_800_000));
    }

    #[test]
    fn only_light_seekers_stack_two_pickups() {
        for (kind, expected) in [("power", 1), ("freeze", 2), ("napalm", 3), ("mines", 3), ("homing", 8)] {
            assert_eq!(ammo_cap(kind), expected);
            assert!(pad_ammo(kind) > 0 && pad_ammo(kind) <= expected);
        }
    }

    #[test]
    fn cooldowns_and_muzzle() {
        let r = rocket();
        assert!(!cooldown_ok(r, 0.3));
        assert!(cooldown_ok(r, 0.65));
        assert!(muzzle_ok([0.0; 3], [0.0, 1.0, -2.4]));
        assert!(!muzzle_ok([0.0; 3], [0.0, 0.0, -30.0]));
        assert!(norm_dir([0.0; 3]).is_none());
    }

    #[test]
    fn ram_rules() {
        let car = |x, vx| Chassis { pos: [x, 0., 0.], vel: [vx, 0., 0.], nose: [1., 0., 0.], max_health: 100. };
        assert_eq!(validate_ram(car(0., 5.), car(4., 0.), 6.), None);
        assert_eq!(validate_ram(car(0., 30.), car(40., 0.), 30.), None);
        assert_eq!(validate_ram(car(0., 30.), car(4., 0.), f32::NAN), None);
        let d = validate_ram(car(0., 30.), car(4., -10.), 40.).unwrap();
        assert!((d - 13.95).abs() < 0.01);
        // Claiming more closing speed than the velocities allow is clamped.
        let d = validate_ram(car(0., 20.), car(4., 0.), 500.).unwrap();
        assert!((d - 13. * 0.62 * 20. / 23.).abs() < 0.01);
        assert_eq!(validate_ram(car(0., 0.), car(4., -44.), 44.), None);
        assert_eq!(validate_ram(car(0., 30.), car(0., -30.), 60.), None);
        let glance = Chassis { vel: [6., -40., 50.], ..car(0., 0.) };
        assert_eq!(validate_ram(glance, car(4., 0.), 60.), None);
        let head_on = validate_ram(car(0., 44.), car(4., -44.), 88.).unwrap();
        assert!((head_on - 24.18).abs() < 0.01);
        let side = || Chassis { nose: [0., 0., 1.], ..car(4., 0.) };
        assert!((validate_ram(car(0., 44.), side(), 44.).unwrap() - 26.35).abs() < 0.01);
        let truck = Chassis { max_health: 125., ..car(0., 44.) };
        let light = Chassis { max_health: 85., ..side() };
        assert_eq!(validate_ram(truck, light, 44.), Some(30.));
    }

    #[test]
    fn mg_burst_has_a_seventeen_point_ceiling() {
        assert_eq!(MG.cap_per_victim, 17.);
    }

    #[test]
    fn deathmatch_scoring() {
        let dm = mode("deathmatch").unwrap();
        assert_eq!(dm.on_kill(Some(0), 0), (1, 0));
        assert_eq!(dm.on_kill(None, 0), (0, -1));
        let s = [Standing { mp_id: 1, team: 0, kills: 2, deaths: 0, score: 2, health: MAX_HEALTH },
                 Standing { mp_id: 2, team: 0, kills: 3, deaths: 1, score: 3, health: MAX_HEALTH }];
        assert_eq!(dm.check_win(&s, 3), Some(Outcome::Player(2)));
        assert_eq!(dm.check_win(&s, 5), None);
        assert_eq!(dm.time_up(&s), Outcome::Player(2));
        let tie = [Standing { mp_id: 1, team: 0, kills: 1, deaths: 1, score: 1, health: MAX_HEALTH },
                   Standing { mp_id: 2, team: 0, kills: 1, deaths: 1, score: 1, health: MAX_HEALTH }];
        assert_eq!(dm.time_up(&tie), Outcome::Draw);
        // fewer deaths breaks a score tie
        let tb = [Standing { mp_id: 1, team: 0, kills: 1, deaths: 2, score: 1, health: MAX_HEALTH },
                  Standing { mp_id: 2, team: 0, kills: 1, deaths: 0, score: 1, health: MAX_HEALTH }];
        assert_eq!(dm.time_up(&tb), Outcome::Player(2));
    }

    #[test]
    fn team_deathmatch_scoring() {
        let tdm = mode("team_deathmatch").unwrap();
        assert!(!tdm.friendly_fire());
        assert_eq!(tdm.on_kill(Some(1), 2), (1, 0));
        assert_eq!(tdm.on_kill(Some(1), 1), (0, -1));
        let penalty = tdm.on_kill(None, 1).1;
        assert_eq!(tdm.apply_score(0, penalty), 0);
        assert_eq!(tdm.apply_score(2, penalty), 1);
        assert_eq!(tdm.apply_score(-1, 1), 1);
        assert_eq!(Deathmatch.apply_score(0, penalty), -1);
        let s = [Standing { mp_id: 1, team: 1, kills: 3, deaths: 0, score: 3, health: MAX_HEALTH },
                 Standing { mp_id: 2, team: 1, kills: 2, deaths: 0, score: 2, health: MAX_HEALTH },
                 Standing { mp_id: 3, team: 2, kills: 4, deaths: 0, score: 4, health: MAX_HEALTH }];
        assert_eq!(tdm.check_win(&s, 5), Some(Outcome::Team(1)));
        assert_eq!(tdm.time_up(&s), Outcome::Team(1));
        let mut legacy = s;
        legacy[0].score = -1;
        assert_eq!(team_kills(&legacy, 1), 2);
        assert_eq!(pick_team(2, &[2, 1]), 2);
        assert_eq!(pick_team(2, &[1, 1]), 1);
        assert_eq!(pick_team(0, &[]), 0);
        assert!(mode("car_soccer").is_none());
    }

    #[test]
    fn bounty_award_uses_living_leader_before_knockout() {
        let mode = mode("bounty").unwrap();
        assert_eq!(mode.teams(), 0);
        assert_eq!(mode.spawn_group(0), "ffa");
        let live = || vec![(9, 5), (3, 5), (1, 2)];
        assert_eq!(mode.score_elimination(Some(0), 0, 3, &live), (3, 0));
        assert_eq!(mode.score_elimination(Some(0), 0, 9, &live), (1, 0));
        assert_eq!(mode.score_elimination(None, 0, 3, &live), (0, 0));
        assert_eq!(mode.score_elimination(Some(0), 0, 2, &|| vec![(2, 0), (4, 0)]), (1, 0));
        assert_eq!(mode.score_elimination(Some(0), 0, 9, &|| vec![(1, 2), (9, 5)]), (3, 0));
        assert_eq!(Deathmatch.score_elimination(None, 0, 3, &|| unreachable!()), (0, -1));
        assert_eq!(TeamDeathmatch.score_elimination(Some(2), 1, 3, &|| unreachable!()), (1, 0));
    }

    #[test]
    fn bounty_orders_by_points_then_deaths_then_id() {
        let mut s = [
            Standing { mp_id: 2, team: 0, kills: 4, deaths: 2, score: 10, health: MAX_HEALTH },
            Standing { mp_id: 1, team: 0, kills: 8, deaths: 1, score: 8, health: MAX_HEALTH },
        ];
        assert_eq!(Bounty.check_win(&s, 9), Some(Outcome::Player(2)));
        assert_eq!(Bounty.time_up(&s), Outcome::Player(2));
        assert_eq!(Bounty.check_win(&s, 11), None);
        s[1].score = 10;
        assert_eq!(Bounty.time_up(&s), Outcome::Player(1));
        s[1].deaths = 3;
        assert_eq!(Bounty.time_up(&s), Outcome::Player(2));
        s[1].deaths = 2;
        assert_eq!(Bounty.time_up(&s), Outcome::Player(1));
        assert_eq!(Bounty.time_up(&[]), Outcome::Draw);
    }

    #[test]
    fn progression() {
        assert_eq!(level_for_xp(0), 1);
        assert_eq!(level_for_xp(999), 1);
        assert_eq!(level_for_xp(1000), 2);
        assert_eq!(level_for_xp(3000), 3);
        assert_eq!(match_xp(3, true), 100 + 300 + 300);
        assert_eq!(unlocks_up_to(3).collect::<Vec<_>>(), vec!["paint_stock", "paint_rust", "decal_flames"]);
        assert_eq!(upgrade_cost(0), 2);
        assert_eq!(upgrade_cost(2), 6);
        assert!((armor_mult(5) - armor_mult(3)).abs() < 1e-6);
    }

    #[test]
    fn spawn_picks_far_from_enemies() {
        let c = [[0.0, 0.0, 0.0], [50.0, 0.0, 0.0], [-50.0, 0.0, 0.0]];
        assert_eq!(pick_spawn(&c, &[[45.0, 0.0, 0.0]], 0), 2);
        assert_eq!(pick_spawn(&c, &[], 4), 1);
    }

    #[test]
    fn lobby_cars_trade_health_for_speed() {
        let (hb, sb) = car_stats("balanced");
        let (hs, ss) = car_stats("speed");
        let (ha, sa) = car_stats("armor");
        assert!(hs < hb && hb < ha);
        assert!(sa < sb && sb < ss);
        assert_eq!(car_stats("nonsense"), car_stats("balanced"));
        for d in crate::roster::DRIVERS {
            for v in d.tokens { assert!(car_stats(v).0 > 0.0); }
        }
    }

    #[test]
    fn garage_finishes_preserve_the_car_and_heatball_uses_a_level_field() {
        let mut seen = std::collections::HashSet::new();
        for old in ["balanced", "speed", "armor"] {
            assert_eq!(car_chassis(old), Some(old));
        }
        for d in crate::roster::DRIVERS {
            assert!(!d.name.is_empty());
            assert!(!d.tokens.is_empty());
            for token in d.tokens {
                assert!(seen.insert(token));
                assert_eq!(car_chassis(token), Some(d.chassis));
                assert_eq!(match_car_stats("duos", token), car_stats(d.chassis));
                assert_eq!(match_car_stats("heatball", token), (100., 1.));
            }
        }
        assert_eq!(car_stats("toxic_night"), (85., 1.1));
        assert_eq!(car_stats("police_pearl"), (125., 0.92));
        for bad in ["", "SPEED", "armor_pearl", "toxic_night_speed", "police ", "custom", "speed+1"] {
            assert!(car_chassis(bad).is_none());
        }
    }
}
