//! Admission, active discovery and bounds shared by both online clients.
//! A directory entry is a lookup key. Joining still goes through join_match.
use super::*;

/// Partner operations can set a ceiling (including zero for a drain) by
/// writing the single private row through owner SQL. No gameplay reducer
/// can change this table. Missing policy preserves the old deployment.
#[spacetimedb::table(accessor = fleet_limits)]
struct FleetLimits {
    #[primary_key]
    slot: u8,
    max_rooms: u32,
    max_ai_rooms: u32,
}

/// SQL does not support filtering this module's MatchState sum type.
/// Project the small indexed key set instead of subscribing to history.
#[spacetimedb::table(accessor = open_room, public)]
pub struct OpenRoom {
    #[primary_key]
    pub match_id: u64,
    #[index(btree)]
    pub playlist: String,
}

#[spacetimedb::table(accessor = directory_ready)]
struct DirectoryReady {
    #[primary_key]
    slot: u8,
}

pub fn list(ctx: &ReducerContext, m: &GameMatch) {
    ctx.db.open_room().insert(OpenRoom {
        match_id: m.id,
        playlist: m.mode_id.clone(),
    });
}

pub fn unlist(ctx: &ReducerContext, id: u64) {
    ctx.db.open_room().match_id().delete(id);
}

/// Init isn't rerun on in-place publication. Restore listings for existing
/// lobbies once on the first 5 s sweep, skipping already advertised rooms.
pub fn sweep(ctx: &ReducerContext) {
    ctx.db.host_meter().clear_at().delete(..=ctx.timestamp);
    if ctx.db.directory_ready().slot().find(1).is_none() {
        for m in ctx.db.game_match().state().filter(MatchState::Lobby) {
            if ctx.db.open_room().match_id().find(m.id).is_none() {
                list(ctx, &m);
            }
        }
        ctx.db.directory_ready().insert(DirectoryReady { slot: 1 });
    }
}

#[spacetimedb::table(accessor = host_meter)]
struct HostMeter {
    #[primary_key]
    host: Identity,
    #[index(btree)]
    clear_at: Timestamp,
}

// A single successful creation may allocate 144 pickups, 32 cars and
// their pilots. Allow rapid menu changes but bound sustained room churn.
fn charge_host(now: Timestamp, clear_at: Timestamp) -> Result<Timestamp, String> {
    let due = at_plus(clear_at.max(now), 12.0);
    if due > at_plus(now, 6.0 * 12.0) {
        return Err("hosting too quickly".into());
    }
    Ok(due)
}

pub fn admit_host(ctx: &ReducerContext) -> Result<(), String> {
    let host = ctx.sender();
    let prior = ctx.db.host_meter().host().find(host);
    let clear_at = charge_host(
        ctx.timestamp,
        prior.as_ref().map_or(ctx.timestamp, |p| p.clear_at),
    )?;
    if let Some(lim) = ctx.db.fleet_limits().slot().find(1) {
        // Count only active phases on the state index. Exclude all history.
        let capacity = lim.max_rooms as usize;
        let active = [
            MatchState::Live,
            MatchState::Countdown,
            MatchState::Lobby,
            MatchState::Results,
        ]
        .into_iter()
        .flat_map(|state| ctx.db.game_match().state().filter(state))
        .take(capacity)
        .count();
        if active == capacity {
            return Err("room capacity reached".into());
        }
    }
    let row = HostMeter { host, clear_at };
    if prior.is_some() {
        ctx.db.host_meter().host().update(row);
    } else {
        ctx.db.host_meter().insert(row);
    }
    Ok(())
}

pub fn admit_ai(ctx: &ReducerContext) -> Result<(), String> {
    if let Some(lim) = ctx.db.fleet_limits().slot().find(1) {
        if ctx.db.rival_room().count() >= lim.max_ai_rooms as u64 {
            return Err("rival capacity reached".into());
        }
    }
    Ok(())
}

/// Keep jitter tolerance across packets rather than granting four extra
/// metres at every single update. No constant-rate writes for clean poses.
#[spacetimedb::table(accessor = motion_debt)]
struct MotionDebt {
    #[primary_key]
    mp_id: u64,
    spawn_seq: u32,
    metres: f32,
}

pub fn clear_motion(ctx: &ReducerContext, id: u64) {
    ctx.db.motion_debt().mp_id().delete(id);
}

pub fn meter_motion(
    ctx: &ReducerContext,
    c: &CarState,
    dt: f32,
    speed_mult: f32,
    verdict: MoveVerdict,
) -> MoveVerdict {
    if verdict == MoveVerdict::Reject {
        return verdict;
    }
    let old = ctx.db.motion_debt().mp_id().find(c.mp_id);
    let debt = old
        .as_ref()
        .filter(|p| p.spawn_seq == c.spawn_seq)
        .map_or(0.0, |p| p.metres);
    let (result, metres) = spend(car_pos(c), dt, speed_mult, debt, verdict);
    if metres > 0.0 {
        let row = MotionDebt {
            mp_id: c.mp_id,
            spawn_seq: c.spawn_seq,
            metres,
        };
        if old.is_none() {
            ctx.db.motion_debt().insert(row);
        } else if metres != debt {
            ctx.db.motion_debt().mp_id().update(row);
        }
    } else if old.is_some() {
        clear_motion(ctx, c.mp_id);
    }
    result
}

fn spend(
    last: Vec3,
    dt: f32,
    speed_mult: f32,
    debt: f32,
    verdict: MoveVerdict,
) -> (MoveVerdict, f32) {
    let (pos, vel) = match verdict {
        MoveVerdict::Accept { pos, vel } | MoveVerdict::Clamp { pos, vel } => (pos, vel),
        MoveVerdict::Reject => return (verdict, debt),
    };
    let normal = rules::MAX_SPEED * speed_mult * dt.clamp(0., rules::MAX_CREDIT_DT_S);
    let distance = rules::dist(last, pos);
    let limit = normal + (rules::MOVE_SLACK_M - debt);
    let next = (debt + distance - normal).clamp(0., rules::MOVE_SLACK_M);
    if distance <= limit + 0.0001 {
        return (verdict, next);
    }
    let mut bounded = last;
    for i in 0..3 {
        bounded[i] += (pos[i] - last[i]) * (limit / distance);
    }
    (MoveVerdict::Clamp { pos: bounded, vel }, next)
}

/// A real burst can sweep across several cars. It can't deal eleven
/// rounds of damage to *each* of them. A rocket may splash many cars but
/// only one contact receives a direct-hit bonus.
pub fn spent(
    ctx: &ReducerContext,
    fire: &FireEvent,
    ledger: Option<&HitLedger>,
    fp: f32,
    amount: f32,
) -> Result<f32, String> {
    let previous = ledger.map_or(0., |p| p.dealt);
    let hits = || ctx.db.hit_ledger().by_fire_victim().filter(fire.id);
    match fire.weapon.as_str() {
        "mg" => {
            if amount < 1.0 {
                return Err("invalid burst damage".into());
            }
            let used = hits().map(|hit| hit.dealt).sum::<f32>();
            if used >= rules::MG.cap_per_victim * fp {
                return Err("hit rejected: NothingLeft".into());
            }
            Ok(used)
        }
        "rocket" | "power" | "homing" | "mines" => {
            // Projectile._explode reports a single contact per car, including
            // direct damage and falloff together. Preserve the prior error.
            if ledger.is_some() {
                return Err("hit rejected: NothingLeft".into());
            }
            let splash = match fire.weapon.as_str() {
                "rocket" => 26.,
                "homing" => 14.,
                "power" => 30.,
                _ => 32.,
            } * fp;
            if amount > splash && hits().any(|h| h.dealt > splash) {
                return Err("direct impact already spent".into());
            }
            Ok(0.)
        }
        _ => Ok(previous),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn backpressure_recharges_with_server_time() {
        let mut clear = epoch();
        for _ in 0..6 {
            clear = charge_host(epoch(), clear).unwrap();
        }
        assert!(charge_host(at_plus(epoch(), 11.99), clear).is_err());
        assert!(charge_host(at_plus(epoch(), 12.), clear).is_ok());
        assert_eq!(
            charge_host(at_plus(epoch(), 100.), clear).unwrap(),
            at_plus(epoch(), 112.)
        );
    }

    #[test]
    fn jitter_is_a_reserve_not_a_packet_bonus() {
        let advance = |x| MoveVerdict::Accept {
            pos: [x, 0., 0.],
            vel: [0.; 3],
        };
        let (ok, debt) = spend([0.; 3], 0.04, 1., 0., advance(6.));
        assert_eq!(ok, advance(6.));
        assert_eq!(debt, 3.);
        let (ok, debt) = spend([0.; 3], 0.08, 1., debt, advance(3.));
        assert_eq!(ok, advance(3.));
        assert_eq!(debt, 0.);
        for (dt, n) in [(0.05, 20), (0.04, 25), (0.1, 10)] {
            let mut x = 0.;
            let mut debt = 0.;
            for _ in 0..n {
                let (res, rem) = spend(
                    [x, 0., 0.],
                    dt,
                    1.,
                    debt,
                    advance(x + rules::MAX_SPEED * dt + 4.),
                );
                debt = rem;
                match res {
                    MoveVerdict::Accept { pos, .. } | MoveVerdict::Clamp { pos, .. } => x = pos[0],
                    _ => panic!("unexpected rejection"),
                }
            }
            assert!((x - (rules::MAX_SPEED + rules::MOVE_SLACK_M)).abs() < 0.01);
        }
    }
}
