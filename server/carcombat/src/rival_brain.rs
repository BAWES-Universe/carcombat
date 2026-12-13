//! One deterministic driver per server seat. All inputs belong to a single live
//! match snapshot. Only the caller reads tables, claims pads or resolves hits.
use super::{
    CarState, GameMatch, MatchPlayer, PickupPad, Timestamp, ammo_of, at_plus, car_pos,
    car_vel, map_of, rival_nav as nav, rivals::Pilot, royale, rules, secs_between, us,
};
use rules::{Vec3, dist_xz, dot, norm_dir, sub};
use std::cmp::Reverse;

const HEIGHT: f32 = 0.72;
const ZERO: Vec3 = [0.; 3];

// CarRoster.ORDER and NightShift's home-duel preferences. Pace only affects
// the driver's willingness to press the throttle, never the car's speed cap.
#[derive(Clone, Copy)]
struct Style {
    pace: f32,
    lane: f32,
    retreat: f32,
    preferred: &'static str,
}

fn style(driver: u8) -> Style {
    let (pace, lane, retreat, preferred) = match driver {
        0 => (0.94, 5., 0.29, "napalm"),  // Ghalia, sticks close and holds grudges
        1 => (1.00, 11., 0.42, "homing"), // Mishal, fast courier, wide overtakes
        2 => (0.86, 2., 0.25, "mines"),   // Rashed, heavy inside lane
        3 => (0.93, 15., 0.47, "freeze"), // Hessa, long sweeps, early escapes
        4 => (0.86, 7., 0.35, "freeze"),  // Bader pursues the leader
        _ => (0.92, 9., 0.40, "power"),   // Noor makes extra supply runs
    };
    Style { pace, lane, retreat, preferred }
}

fn add(p: Vec3, v: Vec3, t: f32) -> Vec3 {
    [p[0] + v[0] * t, p[1], p[2] + v[2] * t]
}

fn flat(v: Vec3) -> Vec3 { [v[0], 0., v[2]] }
fn side(v: Vec3) -> Vec3 { [-v[2], 0., v[0]] }
fn nose(c: &CarState) -> Vec3 { rules::nose(c.qx, c.qy, c.qz, c.qw) }

// Stable seat-dependent choices without a random stream or dependence on row order.
fn sample(seed: u64, phase: u64) -> f32 {
    let n = seed.wrapping_add(phase).wrapping_mul(0x9e3779b97f4a7c15);
    ((n ^ (n >> 32)) as u16) as f32 / 65536.
}

struct Ring {
    center: Vec3,
    radius: f32,
}

impl Ring {
    fn forecast(m: &GameMatch, elapsed: f32, driver: u8) -> Self {
        let bounds = map_of(m).bounds_radius;
        if !royale::survival(&m.mode_id) {
            return Self { center: ZERO, radius: bounds };
        }
        // Plan against the actual upcoming eye, including seed offset and
        // custom round durations. No advance knowledge of other players.
        let lead = if driver == 3 { 7. } else { 4. };
        let eye = royale::profile(&m.map_id).storm(
            m.seed, bounds, (elapsed + lead) as u32, m.time_limit_s.max(1),
        );
        Self { center: eye.center, radius: eye.radius }
    }

    fn inner(&self) -> f32 { (self.radius - 6.).max(self.radius * 0.65) }

    fn route(&self, pos: Vec3, vel: Vec3, goal: Vec3, hand: f32) -> Vec3 {
        // Carry speed into the prediction. Turn away before the wall,
        // taking separate lanes instead of converging on a single point.
        let ahead = add(pos, vel, 0.83);
        let from_center = sub(pos, self.center);
        let margin = (self.radius * 0.17).min(23.);
        if dist_xz(ahead, self.center) > self.radius - margin
            || dist_xz(pos, self.center) > self.inner()
        {
            let radial = norm_dir(flat(from_center)).unwrap_or([1., 0., 0.]);
            let depth = (self.radius * 0.65).min((dist_xz(pos, self.center) - 28.).max(0.));
            return add(add(self.center, radial, depth), side(radial), hand * depth.min(140.) * 0.22);
        }
        if dist_xz(goal, self.center) > self.inner() {
            let dir = norm_dir(flat(sub(goal, self.center))).unwrap_or(ZERO);
            return add(self.center, dir, self.radius * 0.78);
        }
        goal
    }

    fn sweep(&self, pos: Vec3, forward: Vec3, hand: f32, seed: u64, age: f32) -> Vec3 {
        let radial = norm_dir(flat(sub(pos, self.center))).unwrap_or(forward);
        let depth = dist_xz(pos, self.center);
        let lane = sample(seed, (age / 8.) as u64);
        let arc = (self.radius * 0.52).min(150.);
        let r = if self.radius > 320. {
            // On Wafra raid the farms near the current sector.
            (depth + 110. * (lane - 0.59)).clamp(self.radius * 0.23, self.radius * 0.78)
        } else {
            self.radius * (0.28 + 0.35 * lane)
        };
        add(add(self.center, radial, r), side(radial), arc * hand)
    }
}

fn enemy(me: &MatchPlayer, other: &MatchPlayer, now: Timestamp) -> bool {
    me.id != other.id && other.alive && other.shield_until <= now
        && (me.team == 0 || me.team != other.team)
}

#[allow(clippy::too_many_arguments)]
fn choose_target<'a>(
    m: &GameMatch, me: &MatchPlayer, pos: Vec3, forward: Vec3, brain: &Pilot,
    field: &'a [(MatchPlayer, CarState)], now: Timestamp, ring: &Ring,
) -> Option<&'a (MatchPlayer, CarState)> {
    let mut best = None;
    let mut next = None;
    let mut first = (f32::INFINITY, u64::MAX);
    let mut second = first;
    // Match Bounty::score_elimination, including its stable positive-score tie break.
    let mut leader = (0, Reverse(u64::MAX));
    let clock = secs_between(m.state_changed_at, now);
    let open_frontier = ring.radius > 320. && royale::survival(&m.mode_id);
    // On the wide frontier, break off after a pass to raid and reposition.
    // A close ambush or recent hit can still interrupt this supply window.
    let regroup = (clock + sample(brain.seed, 0) * 17.) % 17. > 6. * style(brain.driver).pace;
    let mut wing = None;
    let mut closest = (80., u64::MAX);
    for (other, car) in field {
        if !other.alive { continue; }
        leader = leader.max((other.score, Reverse(other.id)));
        if me.team != 0 && me.team == other.team && other.id != me.id {
            let rank = (dist_xz(pos, car_pos(car)), other.id);
            if rank < closest {
                closest = rank;
                wing = Some((car_pos(car), nose(car)));
            }
        }
    }
    for entry @ (other, car) in field {
        if !enemy(me, other, now) { continue; }
        let to = sub(car_pos(car), pos);
        let d = dist_xz(to, ZERO);
        let grudge = other.id == brain.grudge && now < brain.grudge_until;
        // Never hunt a distant unseen player across the entire Frontier.
        let awareness = if grudge { 185. } else if regroup { 30. } else { 158. };
        if open_frontier && d > awareness {
            continue;
        }
        let mut cost = d + to[1].abs() * 2. - dot(forward, flat(to)) * 14. / d.max(1.);
        if other.id == brain.target { cost -= 13.; }
        if grudge { cost -= if brain.driver == 0 { 68. } else { 43. }; }
        if leader.0 > 0 && other.id == (leader.1).0 {
            // Bounty hunters and Bader break off to chase a runaway leader.
            cost -= if m.mode_id == "bounty" || brain.driver == 4 { 36. } else { 9. };
        }
        if let Some((ally, dir)) = wing {
            let line = sub(car_pos(car), ally);
            let range = dist_xz(line, ZERO);
            if range < 72. && dot(dir, line) > 0.88 * range {
                cost -= 26.; // support a teammate already lined up on this rival
            }
        }
        let rank = (cost, other.id);
        if rank < first {
            second = first;
            next = best;
            first = rank;
            best = Some(entry);
        } else if rank < second {
            second = rank;
            next = Some(entry);
        }
    }
    // At most two short sight checks per plan. The combat code independently
    // checks the actual shot. A rival behind cover is still worth pursuing.
    if let (Some((_, a)), Some((_, b))) = (best, next) {
        if second.0 - first.0 < 30. && dist_xz(pos, car_pos(a)) < 100.
            && dist_xz(pos, car_pos(b)) < 100. && !nav::clear(&m.map_id, pos, car_pos(a))
            && nav::clear(&m.map_id, pos, car_pos(b))
        {
            return next;
        }
    }
    best
}

fn supply(
    me: &MatchPlayer, pos: Vec3, pads: &[PickupPad], ring: &Ring,
    hp: f32, target_range: f32, driver: u8, now: Timestamp,
) -> Option<Vec3> {
    let style = style(driver);
    let hurt = hp < style.retreat;
    let reach = if ring.radius > 320. { 180. } else { 94. };
    let mut best = None;
    let mut rank = (f32::INFINITY, u64::MAX);
    for pad in pads {
        if !pad.ready { continue; }
        let p = [pad.x, pad.y, pad.z];
        let d = dist_xz(pos, p);
        if d > reach || dist_xz(p, ring.center) > ring.inner() { continue; }
        let kind = pad.kind.as_str();
        let urgent = hurt && matches!(kind, "repair" | "shield");
        if !urgent && d > (target_range * 0.38).max(8.) { continue; }
        let bonus = match kind {
            "repair" if hp < 0.85 => (1. - hp) * 100. + if hurt { 75. } else { 0. },
            "shield" if now >= me.shield_until => if hurt { 62. } else { 15. },
            "heat" if me.heat < 52. => 22.,
            k if ammo_of(me, k) < rules::ammo_cap(k) => {
                let mut utility = if ammo_of(me, k) == 0 { 20. } else { 4. };
                if k == style.preferred { utility += 16.; }
                if k == "power" { utility += 10.; }
                if driver == 5 { utility += 9.; }
                utility
            }
            _ => continue,
        };
        let score = (d + (p[1]-pos[1]).abs()*1.8 - bonus, pad.id);
        if score < rank {
            rank = score;
            best = Some(p);
        }
    }
    best
}

#[allow(clippy::too_many_arguments)]
fn intercept(
    pos: Vec3, forward: Vec3, enemy: Vec3, velocity: Vec3, hp: f32, skill: f32,
    driver: u8, hand: f32,
) -> Vec3 {
    let style = style(driver);
    let toward = norm_dir(flat(sub(enemy, pos))).unwrap_or(forward);
    let range = dist_xz(enemy, pos);
    if hp < style.retreat && range < 72. {
        return add(add(pos, toward, -48.), side(toward), hand * 29.);
    }
    // Finish the pass rather than circling the target's former position.
    // Rashed may keep the inside line if he has armour to spare.
    let charge = driver == 2 && hp > 0.62 && dot(toward, forward) > 0.78;
    if range < 14. && !charge {
        return add(add(pos, forward, 23.), side(forward), hand * 8.);
    }
    let prediction = (range / 58.).min(0.75) * (0.35 + 0.65 * skill);
    let lead = add(enemy, velocity, prediction);
    let lane = if charge { 0. } else { style.lane.min(range * 0.26) };
    add(lead, side(toward), hand * lane)
}

#[allow(clippy::too_many_arguments)]
fn plan(
    m: &GameMatch, now: Timestamp, me: &MatchPlayer, car: &CarState, brain: &mut Pilot,
    field: &[(MatchPlayer, CarState)], pads: &[PickupPad], skill: f32, live: bool,
) {
    let pos = car_pos(car);
    let forward = nose(car);
    let age = secs_between(m.state_changed_at, now);
    let ring = Ring::forecast(m, age, brain.driver);
    let hp = me.health / rules::car_stats(&me.car_variant).0;
    // Hold a lane for several seconds. Pairs arriving from the same direction
    // can box in a leader without repeatedly swapping sides.
    let hand = if brain.mp_id & 1 == 0 { 1. } else { -1. };
    let rival = if live {
        choose_target(m, me, pos, forward, brain, field, now, &ring)
    } else { None };
    let range = rival.map_or(f32::INFINITY, |(_, c)| dist_xz(pos,car_pos(c)));
    let pickup = if live { supply(me, pos, pads, &ring, hp, range, brain.driver, now) } else { None };
    // Commit a few nearby crews to the advertised supply run. A close
    // fight, emergency repair, rescue or retreat always takes priority.
    let run = if live && hp > 0.5 && range > 90. && brain.driver % 2 == 0 {
        royale::supply_run(m, age).and_then(|(id, left)| {
            let p = pads.iter().find(|p| p.ready && p.pad_id == id)?;
            let goal = [p.x, p.y, p.z];
            (dist_xz(pos, goal) < (left * 14.).min(500.)).then_some(goal)
        })
    } else { None };
    let pickup = run.or(pickup);
    brain.target = rival.map_or(0, |(p, _)| p.id);
    // Stay within one rescue run of the partner on the wide frontier.
    // Overwrite the plan to help a downed ally unless the eye is taking it.
    let partner = if m.mode_id == crate::duos::ID {
        field.iter().find(|(p, _)| p.team == me.team && p.id != me.id)
    } else { None };
    let rescue = partner.filter(|(p, c)| !p.alive && p.respawn_at.is_some()
        && dist_xz(car_pos(c), ring.center) <= ring.radius);
    let regroup = partner.filter(|(p, c)| p.alive && dist_xz(pos, car_pos(c)) > 85.);
    let goal = if let Some((p, ally)) = rescue {
        brain.target = p.id;
        car_pos(ally)
    } else if let Some((_, ally)) = regroup {
        add(car_pos(ally), side(nose(ally)), hand * 12.)
    } else if let Some(p) = pickup {
        p
    } else if let Some((_, other)) = rival {
        intercept(pos, forward, car_pos(other), car_vel(other), hp, skill, brain.driver, hand)
    } else {
        ring.sweep(pos, forward, hand, brain.seed, age)
    };
    brain.goal = if rescue.is_some() { goal } else { ring.route(pos, car_vel(car), goal, hand) }.into();
    brain.waypoint = nav::steer(&m.map_id, pos, brain.goal.into()).into();
    // One path query at most every 500 ms. Different reaction times spread
    // expensive searches over the room ticks, including immediately after spawn.
    let delay = 0.5 + 0.21 * (1. - skill) + 0.13 * sample(brain.seed, age as u64);
    brain.rethink = at_plus(now, delay);
}

// Godot car.gd::curvature through 1500 uu/s. The server follows a planar
// bicycle model with bounded grip and braking, not a second rigid body sim.
fn yaw_limit(speed: f32, slide: bool) -> f32 {
    let u = speed.abs() * (100. / 3.12);
    let curve = if u < 500. { 0.0069 - 5.84e-6 * u }
        else if u < 1000. { 0.00561 - 3.26e-6 * u }
        else if u < 1500. { 0.00430 - 1.95e-6 * u }
        else { 0.003025 - 1.1e-6 * u };
    (u * curve * if slide { 1.45 } else { 1. }).clamp(0., 3.2)
}

fn travel(map: &str, start: Vec3, motion: Vec3, dt: f32, bound: f32) -> (Vec3, bool) {
    let mut pos = start;
    // Subdivide in metres, even at 5 Hz. Never step through a thin wall
    // or switch from a tunnel to its roof because a destination was clear.
    let steps = (dist_xz(motion, ZERO) * dt).ceil().max(1.) as usize;
    for _ in 0..steps {
        let mut next = add(pos, motion, dt / steps as f32);
        if dist_xz(next, ZERO) > bound - 1.5 { return (pos, true); }
        let Some(height) = nav::surface(map, next) else { return (pos, true) };
        next[1] = height + HEIGHT;
        pos = next;
    }
    (pos, false)
}

#[allow(clippy::too_many_arguments)]
fn steer_car(
    m: &GameMatch, now: Timestamp, dt: f32, me: &MatchPlayer, car: &mut CarState, brain: &mut Pilot,
    skill: f32, live: bool, field: &[(MatchPlayer, CarState)],
) {
    let pos = car_pos(car);
    let forward = nose(car);
    let old_speed = dot(forward, car_vel(car));
    let to = flat(sub(brain.waypoint.into(), pos));
    let d = dist_xz(to, ZERO);
    let mut desired = norm_dir(to).unwrap_or(forward);
    // Roll once per warning, not once per steering tick. A novice can miss
    // the cue, and all dodges still have to turn through a drivable arc.
    let dodge = now < brain.evade_until
        && sample(brain.seed, us(brain.evade_until) as u64) < 0.15 + 0.8 * skill;
    if dodge { desired = add(desired, brain.evade.into(), 1.55); }
    if me.team != 0 || !live {
        // Give a teammate merging into our lane room. Opposing cars still
        // have to weigh up a real collision after the rollout ends.
        let right = side(forward);
        let mut nearest = (14., 0);
        let mut avoid = 0.;
        for (other, c) in field {
            if other.id == me.id || (live && other.team != me.team) { continue; }
            let gap = sub(car_pos(c), pos);
            let along = dot(gap, forward);
            let across = dot(gap, right);
            if along > 0. && (along, other.id) < nearest && across.abs() < 3.6 && gap[1].abs() < 1.8 {
                nearest = (along, other.id);
                avoid = if across > 0. { -1. } else { 1. };
            }
        }
        desired = add(desired, right, avoid * (1. - nearest.0 / 14.) * 1.6);
    }
    let mut error = (-dot(side(forward), desired)).atan2(dot(forward, desired));
    let recovering = brain.reverse != 0.;
    if recovering {
        // Reverse with the opposite wheel lock to keep swinging the nose.
        error = brain.reverse.signum() * 1.6;
        brain.reverse = brain.reverse.signum() * (brain.reverse.abs() - dt).max(0.);
    }
    let cap = 44. * rules::car_stats(&me.car_variant).1;
    let cruise = cap * style(brain.driver).pace * (0.66 + 0.34 * skill);
    let mut demand = if live { cruise } else { cruise * 0.65 };
    // Look through fast straightaways and trail brake for the next corner.
    demand = demand.min(8. + d * 0.75).min(9. + 34. / (1. + 4. * error.abs()));
    if d < 2. { demand = 6.; }
    if recovering { demand = -9.; }
    let mut stopped_for_partner = false;
    if m.mode_id == crate::duos::ID {
        if let Some((_, c)) = field.iter().find(|(p, _)| p.id == brain.target && p.team == me.team && !p.alive) {
            let gap = rules::dist(pos, car_pos(c));
            if gap < crate::duos::RADIUS * 0.8 && nav::clear(&m.map_id, pos, car_pos(c)) {
                stopped_for_partner = true;
                brain.reverse = 0.;
                demand = 0.;
            } else if !recovering {
                demand = demand.min((gap * 0.68).max(5.));
            }
        }
    }
    let accel = if old_speed * demand < 0. || old_speed.abs() > demand.abs() {
        26.
    } else if recovering { 10. } else { 15.5 };
    let speed = (old_speed + (demand - old_speed).clamp(-accel*dt, accel*dt)).clamp(-10., cap);
    let slide = error.abs() > 1.15 && speed > 10.;
    let limit = yaw_limit(speed, slide) * dt;
    let turn = (error * (dt * (3.4 + skill * 1.55)).min(1.)).clamp(-limit, limit);
    // Half-angle quaternion composition. No angle wrap when passing north.
    let (s, c) = (turn * 0.5).sin_cos();
    let (qy, qw) = (car.qy * c + car.qw * s, car.qw * c - car.qy * s);
    let length = (qy * qy + qw * qw).sqrt().max(0.001);
    car.qx = 0.;
    car.qy = qy / length;
    car.qz = 0.;
    car.qw = qw / length;
    let direction = nose(car);
    let slip = if slide { 0.45 } else { 0.15 };
    let roll = norm_dir(add(direction, sub(forward, direction), slip)).unwrap_or(direction);
    let motion = add(ZERO, roll, speed);
    let (p, blocked) = travel(&m.map_id, pos, motion, dt, map_of(m).bounds_radius);
    car.x = p[0];
    car.y = p[1];
    car.z = p[2];
    car.vx = if blocked { 0. } else { motion[0] };
    car.vy = ((p[1] - pos[1]) / dt).clamp(-22.,22.);
    car.vz = if blocked { 0. } else { motion[2] };
    if stopped_for_partner {
        brain.stuck = 0.;
    } else if blocked && recovering {
        brain.reverse = 0.;
        brain.stuck = 0.;
    } else if !recovering && (blocked || speed.abs() < 1.) {
        brain.stuck += dt;
        if brain.stuck >= 0.3 {
            // Commit to one side for the entire recovery manoeuvre. If the
            // approach is straight, vary the lock between repeated attempts.
            let turn_left = if error.abs() > 0.5 { error > 0. }
                else { sample(brain.seed, us(now) as u64) < 0.5 };
            brain.reverse = if turn_left { 1.08 } else { -1.08 };
            brain.stuck = 0.;
        }
    } else {
        brain.stuck = 0.;
    }
}

// A disconnected human may have left the car mid-flip, including upside
// down. Preserve its heading, then fall towards the first surface below it.
// The bot never teleports from an upper deck through to a lower one.
fn settle_handoff(map: &str, car: &mut CarState, dt: f32) -> bool {
    if car.qx != 0. || car.qz != 0. || car.qy * car.qy + car.qw * car.qw < 0.9 {
        let f = norm_dir(flat(nose(car))).unwrap_or([0., 0., -1.]);
        car.qx = 0.;
        car.qz = 0.;
        (car.qy, car.qw) = (0.5 * (-f[0]).atan2(-f[2])).sin_cos();
    }
    let mut probe = car_pos(car);
    if nav::surface(map, probe).is_some() { return false; }
    for _ in 0..16 {
        probe[1] -= 2.;
        if let Some(ground) = nav::surface(map, probe) {
            car.vx = 0.;
            car.vz = 0.;
            car.vy = (car.vy.min(0.) - 15.7 * dt).max(-34.);
            car.y = (car.y + car.vy * dt).max(ground + HEIGHT);
            return true;
        }
    }
    false
}

/// Motion runs at 10 Hz near humans, 5 Hz elsewhere. A goal can also be a
/// repair or escape lane while the driver opportunistically tracks a rival.
#[allow(clippy::too_many_arguments)]
pub fn drive(
    m: &GameMatch, now: Timestamp, dt: f32, me: &MatchPlayer, car: &mut CarState, brain: &mut Pilot,
    field: &[(MatchPlayer, CarState)], pads: &[PickupPad], skill: f32,
) -> Option<u64> {
    if !me.alive || dt <= 0. || !dt.is_finite() { return None; }
    let dt = dt.min(0.25);
    if me.frozen_until > now {
        car.vx = 0.;
        car.vy = 0.;
        car.vz = 0.;
        return None;
    }
    if brain.take_over_at > super::epoch() && settle_handoff(&m.map_id, car, dt) {
        return None;
    }
    let skill = skill.clamp(0., 1.);
    let live = super::armed(m, now);
    if now >= brain.rethink {
        plan(m, now, me, car, brain, field, pads, skill, live);
    }
    steer_car(m, now, dt, me, car, brain, skill, live, field);
    if live && brain.target != 0
        && field.iter().any(|(p, _)| p.id == brain.target && enemy(me, p, now))
    {
        Some(brain.target)
    } else { None }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Identity, MatchState, epoch, maps, rivals::new_pilot};

    fn room(map: &str, mode: &str) -> GameMatch {
        GameMatch {
            id: 1, map_id: map.into(), mode_id: mode.into(), state: MatchState::Live,
            host: Identity::ZERO, seed: 967, kill_target: 10, time_limit_s: 420,
            min_players: 2, max_players: 32, created_at: epoch(), state_changed_at: epoch(),
            phase_ends_at: None, winner_mp: None, winner_team: None,
        }
    }

    fn seat(id: u64, team: u8, x: f32, z: f32) -> (MatchPlayer, CarState) {
        let player = MatchPlayer {
            id, match_id: 1, identity: Identity::ZERO, name: String::new(), team,
            car_variant: "balanced".into(), ready: true, connected: true, alive: true,
            health: 100., heat: 100., kills: 0, deaths: 0, score: 0, salvage: 0,
            ammo_homing: 0, ammo_napalm: 0, ammo_power: 0, ammo_mines: 0, ammo_freeze: 0,
            shield_until: epoch(), frozen_until: epoch(), respawn_at: None, spawn_id: String::new(),
            last_mg_at: epoch(), last_rocket_at: epoch(), last_special_at: epoch(), last_ram_at: epoch(),
        };
        let car = CarState {
            mp_id: id, match_id: 1, owner: Identity::ZERO, x, y: HEIGHT, z,
            qx: 0., qy: 0., qz: 0., qw: 1., vx: 0., vy: 0., vz: 0.,
            client_tick: 0, updated_at: epoch(), spawn_seq: 1, correction_seq: 0,
        };
        (player, car)
    }

    fn pad(id: u64, kind: &str, z: f32) -> PickupPad {
        PickupPad {
            id, match_id: 1, pad_id: kind.into(), kind: kind.into(), x: 0., y: 0., z,
            respawn_s: 12., ready: true, respawn_at: None, last_taken_by: None,
        }
    }

    #[test]
    fn duos_bot_parks_to_recover_partner_then_resumes_pursuit() {
        let m = room("wafra", crate::duos::ID);
        let (me, mut car) = seat(1, 3, 0., 200.);
        let mut brain = new_pilot(me.id, 1, 1, 965);
        let mut field = [seat(2, 3, 0., 173.), seat(3, 2, 0., 155.)];
        field[0].0.alive = false;
        field[0].0.respawn_at = Some(at_plus(epoch(), 55.));
        for t in 0..110 {
            assert_eq!(drive(&m, at_plus(epoch(), 30. + t as f32 * 0.1), 0.1, &me, &mut car, &mut brain, &field, &[], 0.5), None);
        }
        assert!(rules::dist(car_pos(&car),car_pos(&field[0].1)) < crate::duos::RADIUS);
        assert_eq!(car_vel(&car), ZERO);
        field[0].0.alive = true;
        field[0].0.respawn_at = None;
        assert_eq!(drive(&m, at_plus(epoch(), 44.), 0.1, &me, &mut car, &mut brain, &field, &[], 0.5), Some(3));
    }

    #[test]
    fn scout_then_acquire_without_pursuing_shields_or_teammates() {
        let room = room("wafra", "team_deathmatch");
        let (me, mut car) = seat(1, 1, 0., 200.);
        let mut brain = new_pilot(me.id, 1, 1, 965);
        let mut field = [seat(2, 1, 5., 190.), seat(3, 2, 0., 155.)];
        let pads = [pad(1, "homing", 175.)];
        let scout = at_plus(epoch(), 1.);
        assert_eq!(drive(&room, scout, 0.1, &me, &mut car, &mut brain, &field, &pads, 0.8), None);
        assert_ne!(Vec3::from(brain.goal), [0., 0., 175.]);
        assert!(dist_xz(car_vel(&car), ZERO) > 0.);
        let live = at_plus(epoch(), 13.);
        assert_eq!(drive(&room, live, 0.1, &me, &mut car, &mut brain, &field, &pads, 0.8), Some(3));
        let next = brain.rethink;
        assert!(secs_between(live, next) >= 0.5);
        field[1].0.shield_until = at_plus(live, 2.);
        assert_eq!(drive(&room, at_plus(live, 0.1), 0.1, &me, &mut car, &mut brain, &field, &pads, 0.8), None);
        assert_eq!(brain.rethink, next);
    }

    #[test]
    fn grudges_expire_bounties_break_ties_and_allies_focus_together() {
        let mut room = room("wafra", "deathmatch");
        let now = at_plus(epoch(), 30.);
        let ring = Ring::forecast(&room, 30., 0);
        let (mut me, car) = seat(1, 0, 0., 200.);
        let mut field = [seat(3, 0, 0., 170.), seat(2, 0, 26., 160.)];
        let mut brain = new_pilot(1, 1, 0, 123);
        let target = |m: &GameMatch, p: &MatchPlayer, b: &Pilot, f: &[(MatchPlayer, CarState)]| {
            choose_target(m, p, car_pos(&car), nose(&car), b, f, now, &ring).unwrap().0.id
        };
        assert_eq!(target(&room, &me, &brain, &field), 3);
        brain.grudge = 2;
        brain.grudge_until = at_plus(now, 1.);
        assert_eq!(target(&room, &me, &brain, &field), 2);
        brain.grudge_until = now;
        assert_eq!(target(&room, &me, &brain, &field), 3);
        room.mode_id = "bounty".into();
        field[0].0.score = 2;
        field[1].0.score = 2;
        assert_eq!(target(&room, &me, &brain, &field), 2);
        field.reverse();
        assert_eq!(target(&room, &me, &brain, &field), 2);
        room.mode_id = "team_deathmatch".into();
        me.team = 1;
        let wing = [seat(3, 2, 0., 170.), seat(2, 2, 26., 160.), seat(4, 1, 26., 200.)];
        assert_eq!(target(&room, &me, &brain, &wing), 2);
    }

    #[test]
    fn six_drivers_choose_different_lines_and_supplies() {
        let (mut me, _) = seat(1, 0, 0., 0.);
        let pads = [pad(1, "repair", -47.), pad(2, "napalm", -20.), pad(3, "homing", -21.)];
        let ring = Ring { center: ZERO, radius: 98. };
        let pick = |driver, player: &MatchPlayer| {
            supply(player, ZERO, &pads, &ring, player.health / 100., 80., driver, epoch()).unwrap()[2]
        };
        assert_eq!(pick(0, &me), -20.);
        assert_eq!(pick(1, &me), -21.);
        me.ammo_homing = rules::ammo_cap("homing");
        assert_eq!(pick(1, &me), -20.);
        me.health = 20.;
        assert_eq!(pick(1, &me), -47.);
        let line = |driver, hp| intercept(ZERO, [0.,0.,-1.], [0.,0.,-50.], ZERO, hp, 0.5, driver, 1.);
        for i in 0..6 {
            assert!(line(i, 0.15)[2] > 0.);
            for j in 0..i { assert_ne!(line(i, 1.), line(j, 1.)); }
        }
    }

    #[test]
    fn frontier_limits_sensing_and_exits_the_forecast_danger_lane() {
        let m = room("wafra", royale::ID);
        let (me, car) = seat(1, 0, 920., 96.);
        let mut brain = new_pilot(1, 1, 3, 965);
        let field = [seat(2, 0, 320., 100.)];
        plan(&m, at_plus(epoch(), 90.), &me, &car, &mut brain, &field, &[], 0.75, true);
        assert_eq!(brain.target, 0);
        let ring = Ring::forecast(&m, 90., 3);
        assert!(dist_xz(brain.goal.into(), ring.center) < ring.inner());
        assert!(dist_xz(brain.goal.into(), ring.center) > 0.5 * ring.radius);
    }

    #[test]
    fn bounded_motion_across_all_baked_maps_at_both_cadences() {
        for map in maps::MAPS {
            let m = room(map.id, "deathmatch");
            let spawn = map.spawns.iter().find(|p| p.group == "ffa").unwrap();
            for dt in [0.1, 0.2] {
                let (me, mut car) = seat(1, 0, spawn.pos[0], spawn.pos[2]);
                car.y = spawn.pos[1];
                let mut pilot = new_pilot(1, 1, 1, 42);
                let mut driven = 0.;
                for i in 1..=120 {
                    let now = at_plus(epoch(), i as f32 * dt);
                    let before = car_pos(&car);
                    drive(&m, now, dt, &me, &mut car, &mut pilot, &[], &[], 1.);
                    let p = car_pos(&car);
                    let moved = dist_xz(before, p);
                    driven += moved;
                    assert!(moved <= 44. * dt + 0.001 && dist_xz(p,ZERO) <= map.bounds_radius);
                    assert!((rules::len(nose(&car))-1.).abs() < 0.001);
                    assert!(nav::surface(map.id, p).is_some(), "{} {:?}", map.id, p);
                }
                assert!(driven > 40., "{} moved {driven} at dt={dt}", map.id);
            }
        }
    }

    #[test]
    fn recovery_backs_out_without_crossing_the_terminal_wall() {
        let m = room("safat", "deathmatch");
        let (me, mut car) = seat(1, 0, 20., -34.);
        let mut pilot = new_pilot(1, 1, 0, 32);
        // Simulate a stale path through a wall. Normal planning routes around it.
        pilot.rethink = at_plus(epoch(), 100.);
        pilot.waypoint = [20., HEIGHT, -86.].into();
        let mut reversed = false;
        for tick in 0..65 {
            let now = at_plus(epoch(), 12. + tick as f32 * 0.1);
            drive(&m, now, 0.1, &me, &mut car, &mut pilot, &[], &[], 0.7);
            assert!(nav::surface("safat", car_pos(&car)).is_some());
            reversed |= dot(car_vel(&car), nose(&car)) < -1.;
        }
        assert!(reversed);
    }

    #[test]
    fn harder_drivers_commit_more_throttle_and_respond_to_the_same_warning() {
        let m = room("wafra", "deathmatch");
        let cue = at_plus(epoch(), 19.);
        let seed = (0..100).find(|s| (0.2..0.9).contains(&sample(*s, us(cue) as u64))).unwrap();
        let run = |skill| {
            let (me, mut car) = seat(1, 0, 0., 200.);
            let mut pilot = new_pilot(1, 1, 1, seed);
            pilot.rethink = at_plus(epoch(), 100.);
            pilot.waypoint = [0., HEIGHT, 0.].into();
            for i in 0..25 {
                let now = at_plus(epoch(), 15. + i as f32 * 0.1);
                drive(&m, now, 0.1, &me, &mut car, &mut pilot, &[], &[], skill);
            }
            pilot.evade_until = cue;
            pilot.evade = [1., 0., 0.].into();
            drive(&m, at_plus(epoch(), 18.5), 0.1, &me, &mut car, &mut pilot, &[], &[], skill);
            (dist_xz(car_vel(&car), ZERO), car.x)
        };
        let easy = run(0.);
        let hard = run(1.);
        assert!(easy.0 < hard.0 && hard.0 <= 44.);
        assert!(easy.1.abs() < 0.01 && hard.1 > 0.1);
    }

    #[test]
    fn handoff_falls_onto_the_roof_and_freeze_holds_position() {
        let m = room("souq", "deathmatch");
        let (mut me, mut car) = seat(1, 0, 0., 0.);
        car.y = 14.;
        car.qx = 1.;
        car.qw = 0.;
        let mut pilot = new_pilot(1, 1, 0, 12);
        pilot.take_over_at = at_plus(epoch(), 5.);
        for tick in 0..10 {
            let now = at_plus(epoch(), 6. + tick as f32 * 0.1);
            drive(&m, now, 0.1, &me, &mut car, &mut pilot, &[], &[], 0.7);
        }
        assert!((car.y - 8. - HEIGHT).abs() < 0.1);
        assert!((rules::len(nose(&car)) - 1.).abs() < 0.001);
        let pos = car_pos(&car);
        me.frozen_until = at_plus(epoch(), 30.);
        let target = drive(&m, at_plus(epoch(), 20.), 0.1, &me, &mut car, &mut pilot, &[], &[], 0.7);
        assert_eq!(target, None);
        assert_eq!(car_pos(&car), pos);
        assert_eq!(car_vel(&car), ZERO);
    }
}
