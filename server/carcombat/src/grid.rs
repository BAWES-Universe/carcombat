//! Spawn selection shared by the countdown grid, respawns and late joins.
//! These checks deliberately assume no cover. The authority knows the starts
//! and poses but does not simulate map geometry or line of sight.

use crate::maps::{MapInfo, SpawnInfo};
use crate::royale;
use crate::rules::{self, ModeRules, Vec3, dist_xz, dot, norm_dir};

const SAFE_GAP: f32 = 12.;
const EXPOSED_SHIELD: f32 = 4.;
// Cover the client lock cone (26 degrees, 130 m) out to the full MG budget.
const LOCK_COS: f32 = 0.898794;
const LOCK_RANGE: f32 = 150.;

pub struct Driver {
    pub pos: Vec3,
    pub nose: Vec3,
    pub team: u8,
}

fn hostile(team: u8, other: &Driver) -> bool {
    team == 0 || team != other.team
}

fn direction(from: Vec3, to: Vec3) -> Option<Vec3> {
    if dist_xz(from, to) > LOCK_RANGE { return None; }
    norm_dir([to[0] - from[0], 0., to[2] - from[2]])
}

pub struct Heading {
    pub yaw: f32,
    locked: bool,
}

/// Prefer a route along the rim angled 25 degrees inwards. Follow the
/// client's 32-way search. When every sample would give a free lock,
/// also test the midpoint of the largest gap between threats. This finds
/// a safe angle even if the open lane is narrower than one sample step.
pub fn heading(pos: Vec3, team: u8, others: &[Driver]) -> Heading {
    use std::f32::consts::TAU;
    let targets: Vec<_> = others.iter().filter(|d| hostile(team, d))
        .filter_map(|d| direction(pos, d.pos)).collect();
    let inward = pos[0].atan2(pos[2]);
    let preferred = inward + 65_f32.to_radians();
    if targets.is_empty() { return Heading { yaw: preferred, locked: false }; }
    let score = |yaw: f32| {
        // Godot yaw convention (-Z forward).
        let nose = [-yaw.sin(), 0., -yaw.cos()];
        let danger = targets.iter().map(|d| dot(*d, nose)).fold(0., f32::max);
        let outward = -(yaw - inward).cos();
        let route = (yaw - preferred).cos() - outward.max(0.) * 3. - danger * 0.4;
        if danger >= LOCK_COS { route - 100. - (danger - LOCK_COS) * 400. } else { route }
    };
    let mut best = preferred;
    let mut rank = score(best);
    for i in 1..32 {
        let yaw = preferred + TAU * i as f32 / 32.;
        let value = score(yaw);
        if value > rank { best = yaw; rank = value; }
    }
    if rank < -90. {
        let mut angles: Vec<_> = targets.iter().map(|d| (-d[0]).atan2(-d[2])).collect();
        angles.sort_by(f32::total_cmp);
        angles.push(angles[0] + TAU);
        let mut widest = 0.;
        for pair in angles.windows(2) {
            let width = pair[1] - pair[0];
            if width > widest {
                widest = width;
                let mid = pair[0] + 0.5 * width;
                let value = score(mid);
                if value > rank { best = mid; rank = value; }
            }
        }
    }
    Heading { yaw: best, locked: rank < -90. }
}

type Layout = Vec<(&'static SpawnInfo, Heading)>;

/// Place the entire roster before deciding headings. A packed sprint
/// can surround a driver on all sides. In that case, try the next first
/// start and keep the layout exposing fewer opponents.
pub fn layout(map: &MapInfo, mode: &dyn ModeRules, teams: &[u8], salt: u64) -> Layout {
    let arrange = |seed| {
        let mut grid = Vec::with_capacity(teams.len());
        let mut occupied = Vec::with_capacity(teams.len());
        let mut starts = Vec::with_capacity(teams.len());
        for &team in teams {
            let candidates = if royale::survival(mode.id()) {
                royale::starts(map)
            } else {
                map.spawns_in(mode.spawn_group(team))
            };
            let points: Vec<_> = candidates.iter().map(|s| s.pos).collect();
            // The lobby grid arrives sorted into pairs for duos. On smaller
            // arenas keep the nearest unoccupied verified start for the wing.
            let paired = mode.id() == crate::duos::ID && occupied.len() % 2 == 1;
            let closest = if paired {
                points.iter().enumerate().filter(|(_, p)| occupied.iter().all(|&o| dist_xz(o, **p) >= 5.))
                    .min_by(|(_, a), (_, b)| {
                        let anchor = *occupied.last().unwrap();
                        dist_xz(**a, anchor).total_cmp(&dist_xz(**b, anchor))
                    }).map(|(i, _)| i)
            } else { None };
            let start = candidates[closest.unwrap_or_else(|| rules::pick_spawn(&points, &occupied, seed))];
            occupied.push(start.pos);
            grid.push(Driver { pos: start.pos, team, nose: [0.; 3] });
            starts.push(start);
        }
        starts.into_iter().zip(teams).map(|(start, &team)| {
            (start, heading(start.pos, team, &grid))
        }).collect::<Layout>()
    };
    let locks = |layout: &Layout| layout.iter().filter(|(_, h)| h.locked).count();
    let first = arrange(salt);
    if locks(&first) > 0 {
        let second = arrange(salt.wrapping_add(1));
        if locks(&second) < locks(&first) { return second; }
    }
    first
}

/// Keep clear of teammates too. Prefer a free start outside enemy gunsights
/// over a more distant one directly in the firing line.
pub fn respawn(points: &[Vec3], team: u8, others: &[Driver], salt: u64) -> (usize, f32) {
    if others.is_empty() {
        return (rules::pick_spawn(points, &[], salt), rules::SPAWN_SHIELD_S);
    }
    let mut best = (false, usize::MIN, f32::MIN);
    let mut index = 0;
    let mut shield = rules::SPAWN_SHIELD_S;
    for (i, pos) in points.iter().enumerate() {
        let mut gap = f32::MAX;
        let mut exposed = 0;
        for d in others {
            gap = gap.min(dist_xz(*pos, d.pos));
            if !hostile(team, d) { continue; }
            let Some(to) = direction(d.pos, *pos) else { continue };
            // When a car is pointing straight up, assume any aim is possible.
            let aim = norm_dir([d.nose[0], 0., d.nose[2]]);
            if aim.is_none_or(|nose| dot(nose, to) >= LOCK_COS) { exposed += 1; }
        }
        let score = (gap >= 5., others.len() - exposed, gap);
        if score > best {
            best = score;
            index = i;
            shield = if exposed > 0 || gap < SAFE_GAP { EXPOSED_SHIELD } else { rules::SPAWN_SHIELD_S };
        }
    }
    (index, shield)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn headings_avoid_the_car_across_the_arena() {
        let pos = [0., 0., 60.];
        let others = [
            Driver { pos: [0., 0., -60.], nose: [0.; 3], team: 0 },
            Driver { pos: [-60., 0., 30.], nose: [0.; 3], team: 0 },
        ];
        let yaw = heading(pos, 0, &others).yaw;
        let nose = rules::nose(0., (yaw * 0.5).sin(), 0., (yaw * 0.5).cos());
        assert!(nose[2] < 0.);
        for d in others { assert!(dot(nose, direction(pos, d.pos).unwrap()) < LOCK_COS); }
    }

    #[test]
    fn find_a_safe_lane_between_sample_headings() {
        // Every sample is in range of a target. The only lane is the
        // 2-degree gap between the first two cones, centred on +70 degrees.
        let others: Vec<_> = [43_f32, 97., 141., 185., 229., 273., 317., 361.].iter().map(|a| {
            let yaw = a.to_radians();
            Driver { pos: [-45. * yaw.sin(), 0., 60. - 45. * yaw.cos()], nose: [0.; 3], team: 0 }
        }).collect();
        let yaw = heading([0., 0., 60.], 0, &others).yaw;
        assert!((yaw.to_degrees() - 70.).abs() < 1.);
    }

    #[test]
    fn no_free_lock_from_any_grid_size_or_first_start() {
        for map in crate::maps::MAPS {
            for id in [royale::ID, "deathmatch", "team_deathmatch", "bounty"] {
                if !map.supports(id) { continue; }
                let mode = rules::mode(id).unwrap();
                let seats = if id == royale::ID { royale::profile(map.id).seats } else { rules::MAX_PLAYERS };
                let teams: Vec<_> = (0..seats).map(|i| if mode.teams() > 0 { 1 + (i % 2) as u8 } else { 0 }).collect();
                let count = if id == royale::ID { royale::starts(map).len() } else { map.spawns_in(mode.spawn_group(teams[0])).len() };
                for size in 2..=teams.len() {
                    for seed in 0..count {
                        let field = layout(map, mode, &teams[..size], seed as u64);
                        for (i, (start, face)) in field.iter().enumerate() {
                            let aim = rules::nose(0., (face.yaw * 0.5).sin(), 0., (face.yaw * 0.5).cos());
                            for (j, (other, _)) in field.iter().enumerate() {
                                if i == j { continue; }
                                assert_ne!(start.id, other.id, "{}: {} duplicate", map.id, id);
                                if teams[i] != 0 && teams[i] == teams[j] { continue; }
                                if let Some(to) = direction(start.pos, other.pos) {
                                    assert!(dot(aim, to) < LOCK_COS, "{}: {} sees {}", map.id, start.id, other.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn avoid_fire_lanes_and_overlapping_teammates_or_extend_shield() {
        let points = [[0., 0., -110.], [50., 0., 0.], [0., 0., 0.]];
        let others = [
            Driver { pos: [0.; 3], nose: [0., 0., -1.], team: 1 },
            Driver { pos: [49., 0., 0.], nose: [0., 0., -1.], team: 2 },
        ];
        assert_eq!(respawn(&points, 2, &others[..1], 0), (1, rules::SPAWN_SHIELD_S));
        assert_eq!(respawn(&points, 2, &others, 0), (0, 4.));
        assert_eq!(respawn(&points, 1, &others[..1], 0), (0, rules::SPAWN_SHIELD_S));
    }
}
