//! Dust Crown. The seed, Live start timestamp, duration and map radius already
//! travel with a match. Keep this curve in sync with the Godot storm renderer.

use crate::rules::{ModeRules, Outcome, Standing, Vec3, dist_xz};
use std::cmp::Ordering;

pub const ID: &str = "royale";
pub fn survival(id: &str) -> bool { matches!(id, ID | crate::duos::ID) }
#[derive(PartialEq)]
enum Track { Sprint, Farm, Ridge }

pub struct Profile {
    track: Track,
    pub seats: u32,
    pub duration: u32,
    pub truce: f32,
    // Seconds and fraction of original map radius, including stationary holds.
    radii: &'static [(f32, f32)],
    // Phase start in seconds and damage per one-second tick.
    damage: &'static [(f32, f32)],
}

const SPRINT: Profile = Profile {
    track: Track::Sprint,
    seats: 16,
    duration: 150,
    truce: 12.0,
    radii: &[
        (0., 1.), (20., 1.), (50., 0.67), (65., 0.67),
        (95., 0.36), (105., 0.36), (138., 0.08), (150., 0.),
    ],
    damage: &[(0., 5.), (65., 10.), (105., 20.)],
};

const WAFRA: Profile = Profile {
    track: Track::Farm,
    seats: 32,
    duration: 420,
    truce: 20.0,
    radii: &[
        (0., 1.), (60., 1.), (130., 0.72), (165., 0.72), (245., 0.42),
        (275., 0.42), (340., 0.19), (355., 0.19), (400., 0.045), (420., 0.),
    ],
    damage: &[(0., 2.), (165., 5.), (275., 10.), (355., 20.)],
};

const JAL: Profile = Profile { track: Track::Ridge, ..WAFRA };

pub fn profile(map_id: &str) -> &'static Profile {
    match map_id { "jal" => &JAL, "wafra" => &WAFRA, _ => &SPRINT }
}

/// Legacy arenas have too few FFA starts for a full sprint, so include
/// team starts too. Wafra has a dedicated widely dispersed royale grid.
pub fn starts(map: &crate::maps::MapInfo) -> Vec<&'static crate::maps::SpawnInfo> {
    if matches!(map.id, "wafra" | "jal") { map.spawns_in("ffa") } else { map.spawns.iter().collect() }
}

pub struct Storm {
    pub center: Vec3,
    pub radius: f32,
    pub damage: f32,
}

fn bearing(n: u64) -> (f32, f32) {
    use std::f32::consts::FRAC_1_SQRT_2 as D;
    [(1.,0.), (D,D), (0.,1.), (-D,D), (-1.,0.), (-D,-D), (0.,-1.), (D,-D)][(n & 7) as usize]
}

impl Profile {
    pub fn storm(&self, seed: u64, bounds: f32, elapsed: u32, duration: u32) -> Storm {
        // Scale both radius and damage phases for explicit short/custom games.
        let time = (elapsed.min(duration) * self.duration) as f32 / duration as f32;
        let mut fraction = 0.0;
        for pair in self.radii.windows(2) {
            let (start, from) = pair[0];
            let (end, to) = pair[1];
            if time <= end {
                fraction = from + (to - from) * ((time - start) / (end - start));
                break;
            }
        }
        let offset = (1.0 - fraction) * bounds * 0.25;
        let center = if self.track == Track::Ridge {
            // Bent path, nested circles. The last hold reaches one of the eight districts.
            let (x, z) = bearing(seed);
            let along = (1. - fraction) * bounds * (832. / 1400.);
            let bend = fraction.min(1. - fraction) * bounds * if seed & 8 == 0 { 0.44 } else { -0.44 };
            [x * along - z * bend, 0., z * along + x * bend]
        } else if self.track == Track::Farm && seed & 4 != 0 {
            // Four open yards around the market (frontier_stops.gd WAFRA).
            let (x, z): (f32, f32) = [(-320., -232.), (312., -232.), (304., 240.), (-320., 232.)][(seed & 3) as usize];
            let turn = if seed & 8 == 0 { 0.32 } else { -0.32 };
            let bend = fraction.min(1. - fraction) * bounds * turn / (x*x + z*z).sqrt();
            [x * (1. - fraction) + z * bend, 0., z * (1. - fraction) - x * bend]
        } else { match seed & 3 {
            0 => [offset, 0.0, 0.0],
            1 => [0.0, 0.0, offset],
            2 => [-offset, 0.0, 0.0],
            _ => [0.0, 0.0, -offset],
        }};
        let damage = self.damage.iter().rev().find(|(start, _)| time >= *start).unwrap().1;
        Storm { center, radius: bounds * fraction, damage }
    }
}

// Same pad order, ranking and half-open windows as storm_rules.gd. Only
// publish through the existing pad transaction, never a client-supplied bonus.
const WINDOWS: [(u32,u32); 4] = [(28,78), (100,160), (180,240), (270,320)];

pub fn supply_run(m: &crate::GameMatch, age: f32) -> Option<(&'static str, f32)> {
    if !survival(&m.mode_id) || !matches!(m.map_id.as_str(), "jal" | "wafra") { return None; }
    let seconds = m.time_limit_s.max(1) as f32 / WAFRA.duration as f32;
    let phase = WINDOWS.iter().position(|&(a,b)| age >= a as f32 * seconds && age < b as f32 * seconds)?;
    let id = supply_pads(crate::map_of(m), m.seed)[phase];
    if id.is_empty() { return None; }
    Some((id, WINDOWS[phase].1 as f32 * seconds - age))
}

fn supply_pads(map: &crate::maps::MapInfo, seed: u64) -> [&'static str; 4] {
    let mut picks = [""; 4];
    let mut later = [f32::INFINITY; 3];
    for (phase, &(_, end)) in WINDOWS.iter().enumerate().rev() {
        let safe = profile(map.id).storm(seed, map.bounds_radius, end, WAFRA.duration);
        let mut score = -1;
        let mut location = [f32::INFINITY; 3];
        for (i, pad) in map.pads.iter().enumerate() {
            if pad.kind != "heat" || picks.contains(&pad.id) { continue; }
            if dist_xz(pad.pos, safe.center).round() + 40. > safe.radius.round() { continue; }
            // Prefer relays on runs 1 and 3, regular lanes on 2 and 4.
            // The first 32 pads are starter caches, not contest destinations.
            let mut rank = (((i + 1) * 1543 + phase * 2345) ^ ((seed as usize & 65535) * 13007)) as i32 % 8191;
            if i >= 32 { rank += 32768; }
            if (phase % 2 == 0) == pad.id.starts_with("relay_") { rank += 16384; }
            if dist_xz(pad.pos, later) >= 240. { rank += 8192; }
            if rank > score {
                score = rank;
                location = pad.pos;
                picks[phase] = pad.id;
            }
        }
        later = location;
    }
    picks
}

impl Storm {
    pub fn outside(&self, position: Vec3) -> bool {
        // Vertical shortcuts and jumping do not change storm exposure.
        dist_xz(position, self.center) > self.radius
    }
}

/// Resolve a timeout and simultaneous lethal ticks with the same ordering:
/// most remaining health, most KOs, then earliest joining driver.
pub fn best_first(a: &Standing, b: &Standing) -> Ordering {
    b.health.total_cmp(&a.health)
        .then(b.kills.cmp(&a.kills))
        .then(a.mp_id.cmp(&b.mp_id))
}

pub struct DustCrown;

impl ModeRules for DustCrown {
    fn id(&self) -> &'static str { ID }
    fn teams(&self) -> u8 { 0 }
    fn friendly_fire(&self) -> bool { true }

    // KOs are tracked independently. Score 0 means still racing. An elimination
    // locks in negative placement so descending sort and reconnects both work.
    fn score_elimination(&self, _killer_team: Option<u8>, _victim_team: u8, _victim: u64,
                         living: &dyn Fn() -> Vec<(u64, i32)>) -> (i32, i32) {
        (0, -(living().len() as i32))
    }

    fn check_win(&self, standings: &[Standing], _kill_target: u32) -> Option<Outcome> {
        let mut alive = standings.iter().filter(|p| p.deaths == 0);
        match (alive.next(), alive.next()) {
            (None, _) => Some(Outcome::Draw),
            (Some(p), None) => Some(Outcome::Player(p.mp_id)),
            _ => None,
        }
    }

    fn time_up(&self, standings: &[Standing]) -> Outcome {
        standings.iter().filter(|p| p.deaths == 0)
            .min_by(|a, b| best_first(a, b))
            .map_or(Outcome::Draw, |p| Outcome::Player(p.mp_id))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rules;

    #[test]
    fn distinct_starts_for_every_seat_on_every_royale_map() {
        for map in crate::maps::MAPS.iter().filter(|m| m.supports(ID)) {
            let points: Vec<_> = starts(map).iter().map(|spawn| spawn.pos).collect();
            let mut occupied = Vec::new();
            for driver in 0..profile(map.id).seats {
                let position = points[rules::pick_spawn(&points, &occupied, driver as u64)];
                assert!(occupied.iter().all(|p| dist_xz(*p, position) >= 5.0), "{}", map.id);
                assert!(dist_xz([0.; 3], position) <= map.bounds_radius, "{}", map.id);
                occupied.push(position);
            }
        }
    }

    #[test]
    fn ridge_stays_nested_and_supplies_are_distinct_and_reachable() {
        for id in ["jal", "wafra"] {
            let map = crate::maps::find(id).unwrap();
            let p = profile(id);
            for seed in 0..128 {
                let mut last = p.storm(seed, map.bounds_radius, 0, 420);
                for t in 1..=420 {
                    let s = p.storm(seed, map.bounds_radius, t, 420);
                    assert!(dist_xz(last.center, s.center) + s.radius <= last.radius + 0.001);
                    last = s;
                }
                if id == "jal" { assert!((dist_xz(last.center, [0.; 3]) - 832.).abs() < 0.01); }
                let pads = supply_pads(map, seed);
                assert!(pads[0].starts_with("relay_"), "open at a roadside contest");
                for (i, pad) in pads.iter().enumerate() {
                    assert!(!pad.is_empty() && !pads[..i].contains(pad), "{id} {seed} {pads:?}");
                    let at = map.pads.iter().find(|p| p.id == *pad).unwrap().pos;
                    let deadline = p.storm(seed, map.bounds_radius, WINDOWS[i].1, p.duration);
                    assert!(dist_xz(at, deadline.center) + 39. <= deadline.radius, "{id} {seed} {pad}");
                }
            }
            // Golden vector shared with tools/supply_run_test.gd.
            assert_eq!(supply_pads(map, 965), if id == "jal" {
                ["relay_121", "heat_114", "relay_118", "heat_080"]
            } else {
                ["relay_119", "heat_096", "relay_120", "heat_053"]
            });
        }
    }

    #[test]
    fn wafra_roadside_finales_match_the_client() {
        let map = crate::maps::find("wafra").unwrap();
        let forecast = WAFRA.storm(965, map.bounds_radius, 130, WAFRA.duration);
        assert!(dist_xz(forecast.center, [31.2222, 0., -140.4557]) < 0.01);
        for seed in 4..8 {
            let finish = WAFRA.storm(seed, map.bounds_radius, WAFRA.duration, WAFRA.duration);
            assert!(map.pads.iter().any(|p| dist_xz(p.pos, finish.center) < 0.01));
        }
    }

    #[test]
    fn wafra_starts_are_clear_of_enemy_lock_and_gun_range() {
        let map = crate::maps::find("wafra").unwrap();
        let sites = starts(map);
        assert_eq!(sites.len(), WAFRA.seats as usize);
        for (i, a) in sites.iter().enumerate() {
            assert_eq!(a.group, "ffa");
            for b in &sites[i + 1..] {
                assert!(dist_xz(a.pos, b.pos) > rules::MG.range_m + 12.);
            }
        }
    }

    #[test]
    fn storm_keyframes_and_damage() {
        for (second, radius, damage) in [(0, 100., 5.), (20, 100., 5.), (35, 83.5, 5.),
            (50, 67., 5.), (65, 67., 10.), (95, 36., 10.), (105, 36., 20.),
            (138, 8., 20.), (150, 0., 20.)] {
            let s = SPRINT.storm(2, 100., second, SPRINT.duration);
            assert!((s.radius - radius).abs() < 0.001);
            assert!((s.center[0] + (100. - radius) * 0.25).abs() < 0.001);
            assert_eq!(s.damage, damage);
        }
        let s = SPRINT.storm(u64::MAX, 180., 15, 30);
        assert!(s.center[2] < 0.0);
        assert!(!s.outside([0., 60., 0.]));
        assert!(s.outside([0., 60., 180.]));
    }

    #[test]
    fn wafra_holds_loot_and_hunt_windows_before_final_sprint() {
        let p = profile("wafra");
        assert_eq!((p.duration, p.seats, p.truce), (420, 32, 20.0));
        for (second, radius, damage) in [
            (0, 1050., 2.), (60, 1050., 2.), (130, 756., 2.), (164, 756., 2.),
            (165, 756., 5.), (245, 441., 5.), (275, 441., 10.), (340, 199.5, 10.),
            (355, 199.5, 20.), (400, 47.25, 20.), (420, 0., 20.),
        ] {
            let s = p.storm(1, 1050., second, p.duration);
            assert!((s.radius - radius).abs() < 0.001);
            assert_eq!(s.damage, damage);
        }
    }

    #[test]
    fn wafra_parked_field_survival_windows() {
        // Control for the optional WAFRA_SOAK CLI run, with all four winds.
        // No weapons, repairs or movement. Real driving can change these times.
        let map = crate::maps::find("wafra").unwrap();
        let field = starts(map);
        for seed in 0..4 {
            let mut health = vec![rules::MAX_HEALTH; field.len()];
            let mut deaths = Vec::new();
            for second in 1..=WAFRA.duration {
                let storm = WAFRA.storm(seed, map.bounds_radius, second, WAFRA.duration);
                for (start, hp) in field.iter().zip(health.iter_mut()) {
                    if *hp > 0. && storm.outside(start.pos) {
                        *hp -= storm.damage;
                        if *hp <= 0. { deaths.push(second); }
                    }
                }
            }
            assert!(deaths[0] >= 120);
            assert!((135..=155).contains(&deaths[field.len() / 2 - 1]));
            assert!((285..=315).contains(&deaths[field.len() - 2]));
        }
    }

    #[test]
    fn storm_discs_are_nested() {
        for (p, radius) in [(&SPRINT, 184.), (&WAFRA, 1050.)] {
            for seed in 0..4 {
                let mut prev = p.storm(seed, radius, 0, p.duration);
                for sec in 1..=p.duration {
                    let s = p.storm(seed, radius, sec, p.duration);
                    assert!(dist_xz(s.center, prev.center) + s.radius <= prev.radius + 0.001);
                    prev = s;
                }
                assert_eq!(prev.radius, 0.);
                assert_eq!(dist_xz(prev.center, [0.; 3]), radius * 0.25);
            }
        }
    }

    #[test]
    fn one_life_no_kill_target() {
        let mode = rules::mode(ID).unwrap();
        let a = Standing { mp_id: 5, team: 0, kills: 9, deaths: 0, score: 0, health: 45. };
        let b = Standing { mp_id: 7, kills: 0, health: 20., ..a };
        assert_eq!(mode.check_win(&[a, b], 1), None);
        let living = || vec![(5, 0), (7, 0)];
        assert_eq!(mode.score_elimination(Some(0), 0, 5, &living), (0, -2));
        assert_eq!(mode.score_elimination(None, 0, 5, &living), (0, -2));
        let wreck = Standing { deaths: 1, score: -2, health: 0., ..a };
        assert_eq!(mode.check_win(&[wreck, b], 1), Some(Outcome::Player(7)));
        assert_eq!(mode.time_up(&[b, wreck]), Outcome::Player(7));
    }

    #[test]
    fn ties_are_independent_of_row_order() {
        let a = Standing { mp_id: 5, team: 0, kills: 0, deaths: 0, score: 0, health: 20. };
        let mut b = Standing { mp_id: 2, ..a };
        assert_eq!(DustCrown.time_up(&[a, b]), Outcome::Player(2));
        assert_eq!(DustCrown.time_up(&[b, a]), Outcome::Player(2));
        b.health = 10.;
        b.kills = 4;
        assert_eq!(DustCrown.time_up(&[a, b]), Outcome::Player(5));
        b.health = 20.;
        assert_eq!(DustCrown.time_up(&[a, b]), Outcome::Player(2));
    }
}
