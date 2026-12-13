//! Dust Crown Duos. A stranded driver is not a kill until their rescue window
//! expires or their partner is eliminated. One indexed row per active rescue.
use super::*;

pub const ID: &str = "duos";

#[spacetimedb::table(accessor = duos_rescue, public)]
pub struct DuosRescue {
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub deadline: Timestamp,
    pub started: Option<Timestamp>,
    pub attacker: Option<u64>,
    pub weapon: String,
}

// A team preference requires consent from both owners. Split-screen is two
// authenticated seats, never one identity allowed to control another's row.
#[spacetimedb::table(accessor = duos_request)]
struct DuosRequest {
    #[primary_key]
    mp_id: u64,
    #[index(btree)]
    match_id: u64,
    partner: u64,
}

#[spacetimedb::reducer]
pub fn duos_partner(ctx: &ReducerContext, match_id: u64, partner: u64) -> Result<(), String> {
    let m = get_match(ctx, match_id)?;
    if m.mode_id != ID || m.state != MatchState::Lobby {
        return Err("duos lobby only".into());
    }
    let me = my_mp(ctx, match_id)?;
    let other = get_mp(ctx, partner)?;
    if me.id == partner
        || other.match_id != match_id
        || !other.connected
        || rivals::synthetic(other.identity)
        || me.ready
        || other.ready
    {
        return Err("choose an available partner".into());
    }
    ctx.db
        .duos_request()
        .try_insert(DuosRequest { mp_id: me.id, match_id, partner })
        .map_err(|_| "partner already requested".to_string())?;
    if ctx.db.duos_request().mp_id().find(partner).is_some_and(|p| p.partner == me.id) {
        pair(ctx, &m);
    }
    Ok(())
}

pub fn pair(ctx: &ReducerContext, m: &GameMatch) {
    if m.mode_id != ID || m.state != MatchState::Lobby {
        return;
    }
    let links: Vec<_> = ctx.db.duos_request().match_id().filter(m.id).collect();
    let mut rows = players_in(ctx, m.id);
    // Keep reciprocal pairs together. Group remaining humans before filling
    // short-handed teams with AI. Every client sees the lobby's final grid.
    rows.sort_by_key(|p| {
        let buddy = links
            .iter()
            .find(|r| r.mp_id == p.id)
            .filter(|r| links.iter().any(|q| q.mp_id == r.partner && q.partner == p.id));
        match buddy {
            Some(r) => (0, p.id.min(r.partner), p.id),
            None => (if rivals::synthetic(p.identity) { 2 } else { 1 }, p.id, p.id),
        }
    });
    for (i, p) in rows.into_iter().enumerate() {
        let team = 1 + (i / 2) as u8;
        if p.team != team {
            ctx.db.match_player().id().update(MatchPlayer { team, ..p });
        }
    }
}

pub fn clear(ctx: &ReducerContext, id: u64) {
    ctx.db.duos_request().match_id().delete(id);
    ctx.db.duos_rescue().match_id().delete(id);
}

pub fn unseat(ctx: &ReducerContext, mp_id: u64) {
    if let Some(r) = ctx.db.duos_request().mp_id().find(mp_id) {
        ctx.db.duos_request().mp_id().delete(mp_id);
        if ctx.db.duos_request().mp_id().find(r.partner).is_some_and(|p| p.partner == mp_id) {
            ctx.db.duos_request().mp_id().delete(r.partner);
        }
    }
}

// Overall health, then total KOs, then earliest team. Count only mobile
// squads: neither a spectator nor a disabled car can keep a duo alive.
fn order(rows: &[Standing]) -> Vec<u8> {
    let mut squads: Vec<(u8, f32, u32)> = Vec::new();
    for p in rows {
        if let Some(team) = squads.iter_mut().find(|s| s.0 == p.team) {
            team.1 += p.health;
            team.2 += p.kills;
        } else {
            squads.push((p.team, p.health, p.kills));
        }
    }
    squads.retain(|s| s.1 > 0.);
    squads.sort_by(|a, b| b.1.total_cmp(&a.1).then(b.2.cmp(&a.2)).then(a.0.cmp(&b.0)));
    squads.into_iter().map(|s| s.0).collect()
}

pub struct Duos;
impl rules::ModeRules for Duos {
    fn id(&self) -> &'static str {
        ID
    }
    fn teams(&self) -> u8 {
        16
    }
    fn on_kill(&self, _: Option<u8>, _: u8) -> (i32, i32) {
        (0, 0)
    }
    fn check_win(&self, rows: &[Standing], _: u32) -> Option<Outcome> {
        match order(rows).as_slice() {
            [] => Some(Outcome::Draw),
            [team] => Some(Outcome::Team(*team)),
            _ => None,
        }
    }
    fn time_up(&self, rows: &[Standing]) -> Outcome {
        order(rows).first().map_or(Outcome::Draw, |team| Outcome::Team(*team))
    }
}

/// Preserve a knocked-out partner's placement even if the survivor wins.
pub fn podium(rows: &mut [MatchPlayer]) {
    let alive = order(&rows.iter().map(standing).collect::<Vec<_>>());
    for p in rows {
        if let Some(i) = alive.iter().position(|&team| team == p.team) {
            p.score = -(i as i32 + 1);
        }
    }
}

const WINDOW: f32 = 20.;
pub const RADIUS: f32 = 10.;
const HOLD: f32 = 3.;

fn mobile_partner(p: &MatchPlayer, team: u8, id: u64) -> bool {
    p.team == team && p.id != id && p.alive
}

/// Delay the normal kill, salvage and XP pipeline until rescue is ruled out.
/// The original attacker gets credit even if a different opponent kills the
/// partner. Storm, out-of-bounds and deliberate forfeits never create a beacon.
pub fn lethal(ctx: &ReducerContext, m: &GameMatch, victim: MatchPlayer, attacker: Option<u64>, weapon: &str) {
    let team = victim.team;
    let field = players_in(ctx, m.id);
    let paired = field.iter().any(|p| mobile_partner(p, team, victim.id));
    if paired && !matches!(weapon, "arena" | "storm" | "forfeit") {
        let deadline = at_plus(ctx.timestamp, WINDOW);
        ctx.db.duos_rescue().insert(DuosRescue {
            mp_id: victim.id,
            match_id: m.id,
            deadline,
            started: None,
            attacker,
            weapon: weapon.into(),
        });
        // An inert chassis remains where the server last saw it. All ordinary
        // proposal reducers reject !alive. No respawn timer is scheduled.
        if let Some(c) = ctx.db.car_state().mp_id().find(victim.id) {
            ctx.db.car_state().mp_id().update(CarState {
                vx: 0.,
                vy: 0.,
                vz: 0.,
                updated_at: ctx.timestamp,
                correction_seq: c.correction_seq + 1,
                ..c
            });
        }
        ctx.db.match_player().id().update(MatchPlayer {
            alive: false,
            health: 0.,
            respawn_at: Some(deadline),
            shield_until: epoch(),
            frozen_until: epoch(),
            ..victim
        });
        return;
    }
    // A deliberate exit while down must consume the knock and preserve credit.
    if let Some(r) = ctx.db.duos_rescue().mp_id().find(victim.id) {
        expire(ctx, m, victim, r);
    } else {
        record_kill(ctx, m, victim, attacker, weapon);
    }
    if !paired {
        let points = -(order(&field.iter().map(standing).collect::<Vec<_>>()).len() as i32);
        for seat in field.into_iter().filter(|p| p.team == team) {
            if let Some(r) = ctx.db.duos_rescue().mp_id().find(seat.id) {
                if let Ok(p) = get_mp(ctx, seat.id) {
                    expire(ctx, m, p, r);
                }
            }
            if let Ok(p) = get_mp(ctx, seat.id) {
                ctx.db.match_player().id().update(MatchPlayer { score: points, ..p });
            }
        }
        check_win(ctx, m.id);
    }
}

fn expire(ctx: &ReducerContext, m: &GameMatch, p: MatchPlayer, r: DuosRescue) {
    ctx.db.duos_rescue().mp_id().delete(p.id);
    record_kill(ctx, m, p, r.attacker, &r.weapon);
}

fn can_help(map: &str, target: Vec3, responder: &CarState) -> bool {
    let pos = car_pos(responder);
    rules::dist(target, pos) <= RADIUS
        && (target[1] - pos[1]).abs() < 3.
        && rules::len(car_vel(responder)) <= 5.
        && rival_nav::clear(map, pos, target)
}

/// Reuse the storm clock. Only writes on entry, interruption and completion.
/// No client RPC grants health or controls how long the interaction took.
pub fn rescues(ctx: &ReducerContext, m: &GameMatch, eye: &royale::Storm) {
    let pending = ctx.db.duos_rescue().match_id().filter(m.id).collect::<Vec<_>>();
    if pending.is_empty() {
        return;
    }
    let field = players_in(ctx, m.id);
    for r in pending {
        let Ok(victim) = get_mp(ctx, r.mp_id) else { continue };
        let Some(car) = ctx.db.car_state().mp_id().find(victim.id) else { continue };
        let point = car_pos(&car);
        if r.deadline <= ctx.timestamp || eye.outside(point) {
            expire(ctx, m, victim, r);
            continue;
        }
        let helping = field
            .iter()
            .find(|p| mobile_partner(p, victim.team, victim.id))
            .filter(|p| p.frozen_until <= ctx.timestamp && (p.connected || rivals::controlled(ctx, p.id)))
            .and_then(|p| ctx.db.car_state().mp_id().find(p.id))
            .is_some_and(|ally| can_help(&m.map_id, point, &ally));
        if helping != r.started.is_some() {
            ctx.db.duos_rescue().mp_id().update(DuosRescue { started: helping.then_some(ctx.timestamp), ..r });
        } else if r.started.is_some_and(|at| secs_between(at, ctx.timestamp) >= HOLD) {
            ctx.db.duos_rescue().mp_id().delete(victim.id);
            rivals::reset(ctx, victim.id);
            mg_history::clear(ctx, victim.id);
            // Return on the spot with retained inventory, no teleport or ammo refill.
            let forward = rules::nose(car.qx, car.qy, car.qz, car.qw);
            let (qy, qw) = (0.5 * (-forward[0]).atan2(-forward[2])).sin_cos();
            ctx.db.car_state().mp_id().update(CarState {
                qx: 0.,
                qy,
                qz: 0.,
                qw,
                updated_at: ctx.timestamp,
                spawn_seq: car.spawn_seq + 1,
                ..car
            });
            ctx.db.match_player().id().update(MatchPlayer {
                alive: true,
                health: rules::car_stats(&victim.car_variant).0 * 0.4,
                shield_until: at_plus(ctx.timestamp, rules::SPAWN_SHIELD_S),
                respawn_at: None,
                ..victim
            });
        }
    }
}

/// Wafra and Jal solo starts are hundreds of metres apart. On the Frontier choose a
/// parallel clear lane at each duo's anchor on the baked driveable surface.
/// Fall back to the original distinct start on any unverified patch.
pub fn wing_start(map: &maps::MapInfo, anchor: Vec3, yaw: f32) -> Option<Vec3> {
    if !matches!(map.id, "wafra" | "jal") {
        return None;
    }
    for i in 0..8 {
        let angle = yaw + (i % 2) as f32 * std::f32::consts::PI + (i / 2) as f32 * std::f32::consts::FRAC_PI_4;
        let mut pos = [anchor[0] + angle.cos() * 8., anchor[1], anchor[2] - angle.sin() * 8.];
        let Some(y) = rival_nav::surface(map.id, pos) else { continue };
        pos[1] = y + 0.85;
        if rules::dist_xz(pos, [0.; 3]) >= map.bounds_radius - 6. || !rival_nav::clear(map.id, anchor, pos) {
            continue;
        }
        if [[3., 0.], [-3., 0.], [0., 3.], [0., -3.]]
            .iter()
            .all(|d| rival_nav::surface(map.id, [pos[0] + d[0], pos[1], pos[2] + d[1]]).is_some())
        {
            return Some(pos);
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rules::ModeRules;

    #[test]
    fn winning_duo_carries_knocked_out_partner_and_breaks_ties_on_combined_kos() {
        let a = Standing { mp_id: 1, team: 1, kills: 1, deaths: 0, score: 0, health: 80. };
        let b = Standing { mp_id: 2, health: 0., deaths: 1, ..a };
        let c = Standing { mp_id: 3, team: 2, health: 40., ..a };
        let d = Standing { mp_id: 4, kills: 2, ..c };
        assert!(!Duos.friendly_fire());
        assert_eq!(Duos.check_win(&[a, b, c, d], 0), None);
        assert_eq!(Duos.time_up(&[a, b, c, d]), Outcome::Team(2));
        assert_eq!(Duos.time_up(&[d, a, c, b]), Outcome::Team(2));
        let stranded = Standing { health: 0., ..d };
        assert_eq!(Duos.check_win(&[a, b, stranded], 0), Some(Outcome::Team(1)));
        assert_eq!(Duos.check_win(&[b, stranded], 0), Some(Outcome::Draw));
    }

    #[test]
    fn wing_cars_have_a_clear_lane_near_every_frontier_start() {
        for map in maps::MAPS.iter().filter(|m| matches!(m.id, "wafra" | "jal")) {
            for s in royale::starts(map) {
                let yaw = grid::heading(s.pos, 1, &[]).yaw;
                let p = wing_start(map, s.pos, yaw).unwrap_or_else(|| panic!("missing wing lane at {}", s.id));
                assert!((7.9..8.1).contains(&rules::dist_xz(s.pos, p)));
            }
        }
    }
}
