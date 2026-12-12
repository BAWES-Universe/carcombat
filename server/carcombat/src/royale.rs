//! Dust Crown. The seed, Live start timestamp, duration and map radius already
//! travel with a match. Keep this curve in sync with the Godot storm renderer.

use crate::rules::{ModeRules, Outcome, Standing, Vec3, dist_xz};
use std::cmp::Ordering;

pub const ID: &str = "royale";
pub const SEATS: u32 = 16;
pub const DURATION: u32 = 150;

pub struct Storm {
    pub center: Vec3,
    pub radius: f32,
    pub damage: f32,
}

impl Storm {
    pub fn at(seed: u64, bounds: f32, elapsed: u32, duration: u32) -> Self {
        // Hold at full size, then move, hold, move, hold and close completely.
        // Interpolating the focus along the same curve keeps every new disc
        // inside its predecessor, even on the larger Safat airfield.
        let time = (elapsed.min(duration) * DURATION) as f32 / duration as f32;
        let keys = [
            (0.0, 1.0), (20.0, 1.0), (50.0, 0.67), (65.0, 0.67),
            (95.0, 0.36), (105.0, 0.36), (138.0, 0.08), (150.0, 0.0),
        ];
        let mut fraction = 0.0;
        for pair in keys.windows(2) {
            let (start, from) = pair[0];
            let (end, to) = pair[1];
            if time <= end {
                fraction = from + (to - from) * ((time - start) / (end - start));
                break;
            }
        }
        let offset = (1.0 - fraction) * bounds * 0.25;
        let center = match seed & 3 {
            0 => [offset, 0.0, 0.0],
            1 => [0.0, 0.0, offset],
            2 => [-offset, 0.0, 0.0],
            _ => [0.0, 0.0, -offset],
        };
        let damage = if time < 65.0 { 5.0 } else if time < 105.0 { 10.0 } else { 20.0 };
        Self { center, radius: bounds * fraction, damage }
    }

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
    fn sixteen_distinct_starts_on_every_royale_map() {
        for map in crate::maps::MAPS.iter().filter(|m| m.supports(ID)) {
            let points: Vec<_> = map.spawns.iter().map(|spawn| spawn.pos).collect();
            let mut occupied = Vec::new();
            for driver in 0..SEATS {
                let position = points[rules::pick_spawn(&points, &occupied, driver as u64)];
                assert!(occupied.iter().all(|p| dist_xz(*p, position) >= 5.0), "{}", map.id);
                assert!(dist_xz([0.; 3], position) <= map.bounds_radius, "{}", map.id);
                occupied.push(position);
            }
        }
    }

    #[test]
    fn storm_keyframes_and_damage() {
        for (second, radius, damage) in [(0, 100., 5.), (20, 100., 5.), (35, 83.5, 5.),
            (50, 67., 5.), (65, 67., 10.), (95, 36., 10.), (105, 36., 20.),
            (138, 8., 20.), (150, 0., 20.)] {
            let s = Storm::at(2, 100., second, DURATION);
            assert!((s.radius - radius).abs() < 0.001);
            assert!((s.center[0] + (100. - radius) * 0.25).abs() < 0.001);
            assert_eq!(s.damage, damage);
        }
        let s = Storm::at(u64::MAX, 180., 15, 30);
        assert!(s.center[2] < 0.0);
        assert!(!s.outside([0., 60., 0.]));
        assert!(s.outside([0., 60., 180.]));
    }

    #[test]
    fn storm_discs_are_nested() {
        for seed in 0..4 {
            let mut prev = Storm::at(seed, 184., 0, DURATION);
            for sec in 1..=DURATION {
                let s = Storm::at(seed, 184., sec, DURATION);
                assert!(dist_xz(s.center, prev.center) + s.radius <= prev.radius + 0.001);
                prev = s;
            }
            assert_eq!(prev.radius, 0.);
            assert_eq!(dist_xz(prev.center, [0.; 3]), 46.);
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
