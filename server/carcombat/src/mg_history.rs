//! A mid-burst hit can arrive after the car turns away. Keep only the short
//! stretch of accepted movement in which a round could actually have left it.
use crate::{MatchPlayer, at_plus, rules::{self, Vec3}, secs_between};
use spacetimedb::{ReducerContext, Table, Timestamp};

// NetworkAuthority.on_shot and Combatant._fire_mg.
const BURST_S: f32 = 0.95;
const SPEED: f32 = 200.0;
const FLIGHT_S: f32 = 140.0 / SPEED;
// One 15 Hz pose interval plus a little jitter for collision / muzzle offsets.
const TIMING_SLACK_S: f32 = 0.075;

#[spacetimedb::table(accessor = mg_pose,
    index(accessor = by_shooter_time, btree(columns = [shooter_mp, at])))]
struct MgPose {
    #[primary_key]
    #[auto_inc]
    id: u64,
    shooter_mp: u64,
    at: Timestamp,
    // The cooldown guarantees one unique burst timestamp per shooter.
    fired_at: Timestamp,
    spawn_seq: u32,
    x: f32, y: f32, z: f32,
    vx: f32, vy: f32, vz: f32,
    nx: f32, ny: f32, nz: f32,
}

pub fn record(ctx: &ReducerContext, mp: &MatchPlayer, spawn_seq: u32, pos: Vec3, vel: Vec3, nose: Vec3) {
    if !(0.0..BURST_S).contains(&secs_between(mp.last_mg_at, ctx.timestamp)) {
        return;
    }
    // At most 26 rows per shooter with the 30 ms movement gate. Older bursts
    // can still be in flight when the next starts, so don't reset on trigger.
    let cutoff = at_plus(ctx.timestamp, -(FLIGHT_S + TIMING_SLACK_S));
    ctx.db.mg_pose().by_shooter_time().delete((mp.id, ..cutoff));
    ctx.db.mg_pose().insert(MgPose {
        id: 0, shooter_mp: mp.id, at: ctx.timestamp, fired_at: mp.last_mg_at, spawn_seq,
        x: pos[0], y: pos[1], z: pos[2], vx: vel[0], vy: vel[1], vz: vel[2],
        nx: nose[0], ny: nose[1], nz: nose[2],
    });
}

pub fn clear(ctx: &ReducerContext, mp_id: u64) {
    ctx.db.mg_pose().by_shooter_time().delete(mp_id);
}

pub fn at_emission(ctx: &ReducerContext, shooter_mp: u64, fired_at: Timestamp,
                   spawn_seq: u32, victim: Vec3) -> Option<(Vec3, Vec3)> {
    nearest(ctx.db.mg_pose().by_shooter_time().filter(shooter_mp),
            fired_at, spawn_seq, ctx.timestamp, victim)
}

fn nearest(poses: impl Iterator<Item = MgPose>, fired_at: Timestamp, spawn_seq: u32,
           now: Timestamp, victim: Vec3) -> Option<(Vec3, Vec3)> {
    // Select by time alone BEFORE testing the cone. Never search history for a
    // convenient angle. The projectile inherits the car's accepted velocity.
    poses.filter_map(|p| {
        let flight = secs_between(p.at, now);
        if p.spawn_seq != spawn_seq || p.fired_at != fired_at
            || !(0.0..BURST_S).contains(&secs_between(fired_at, p.at))
            || !(0.0..=FLIGHT_S + TIMING_SLACK_S).contains(&flight) {
            return None;
        }
        let pos = [p.x, p.y, p.z];
        let inherited = [p.vx * flight, p.vy * flight, p.vz * flight];
        let distance = rules::len(rules::sub(rules::sub(victim, pos), inherited));
        let error = (distance / SPEED - flight).abs();
        (error <= TIMING_SLACK_S).then_some((error, p.at, pos, [p.nx, p.ny, p.nz]))
    })
    .min_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)))
    .map(|(_, _, pos, nose)| (pos, nose))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{epoch, rules::{HitError, MG, validate_mg_reaim}};

    fn pose(seconds: f32) -> MgPose {
        MgPose {
            id: 1, shooter_mp: 10, at: at_plus(epoch(), seconds), fired_at: epoch(), spawn_seq: 2,
            x: 0., y: 0., z: 0., vx: 0., vy: 0., vz: 0., nx: 0., ny: 0., nz: -1.,
        }
    }

    #[test]
    fn mid_burst_turns_use_emission_angle_and_original_damage_budget() {
        for (age, distance, degrees) in [(0.70, 30.6, 31.7_f32), (0.88, 59.7, 38.3)] {
            let victim = [0., 0., -distance];
            let theta = degrees.to_radians();
            let turned = [theta.sin(), 0., -theta.cos()];
            let hit = |pos, nose, dealt| validate_mg_reaim(&MG, pos, nose, victim, age, 1.5, dealt, 1.);
            assert_eq!(hit([0.; 3], turned, 0.), Err(HitError::OffLine));
            let samples = [pose(age - distance / SPEED), MgPose { nx: turned[0], nz: turned[2], ..pose(age) }];
            let (pos, nose) = nearest(samples.into_iter(), epoch(), 2, at_plus(epoch(), age), victim).unwrap();
            assert_eq!(hit(pos, nose, 0.), Ok(1.5));
            assert_eq!(hit(pos, nose, MG.cap_per_victim - 1.), Ok(1.));
            assert_eq!(hit(pos, nose, MG.cap_per_victim), Err(HitError::NothingLeft));
        }
    }

    #[test]
    fn cannot_shop_for_a_better_angle_or_reuse_an_old_burst() {
        let victim = [0., 0., -50.];
        let blocked = MgPose { nx: 1., nz: 0., ..pose(0.45) };
        let samples = [pose(0.4), blocked, pose(0.51)];
        let now = at_plus(epoch(), 0.7);
        let (pos, nose) = nearest(samples.into_iter(), epoch(), 2, now, victim).unwrap();
        assert_eq!(validate_mg_reaim(&MG, pos, nose, victim, 0.7, 3.5, 0., 1.), Err(HitError::OffLine));
        for invalid in [
            pose(0.2), pose(0.6), pose(0.8),
            MgPose { spawn_seq: 1, ..pose(0.45) },
            MgPose { fired_at: at_plus(epoch(), -0.9), ..pose(0.45) },
        ] {
            assert!(nearest([invalid].into_iter(), epoch(), 2, now, victim).is_none());
        }
        let late = at_plus(epoch(), 1.25);
        assert!(nearest([pose(1.)].into_iter(), epoch(), 2, late, victim).is_none());
    }

    #[test]
    fn inherited_velocity_affects_timing_only() {
        let victim = [0., 0., -120.];
        let now = at_plus(epoch(), 1.);
        // 120 m in 0.5 s at 200 + 40 m/s. The next burst may already have begun.
        let moving = MgPose { vz: -40., ..pose(0.5) };
        assert!(nearest([pose(0.5)].into_iter(), epoch(), 2, now, victim).is_none());
        let (pos, nose) = nearest([moving].into_iter(), epoch(), 2, now, victim).unwrap();
        assert_eq!(validate_mg_reaim(&MG, pos, nose, victim, 3., 3.5, 0., 1.), Err(HitError::TooOld));
        assert_eq!(validate_mg_reaim(&MG, pos, nose, [0., 0., -165.], 1., 3.5, 0., 1.), Err(HitError::OutOfRange));
    }
}
