//! Furnace Bay's server-owned sport. Reuse match membership, the single
//! scheduled match timer, correction stream and ready/rematch protocol.
//! The client can only propose its own car pose. No goal or ball RPC.
use super::*;
use heatball_physics::{Ball, Car, steer};

pub const ID: &str = "heatball";
pub const GOALS: u32 = 5;
pub struct Heatball;

impl rules::ModeRules for Heatball {
    fn id(&self) -> &'static str {
        ID
    }
    fn teams(&self) -> u8 {
        2
    }
    // The ball clock resolves regulation, overtime and the winning goal.
    fn check_win(&self, _: &[Standing], _: u32) -> Option<Outcome> {
        None
    }
    fn time_up(&self, _: &[Standing]) -> Outcome {
        Outcome::Draw
    }
}

// One short, match-scoped row per ball. Keep slower personal statistics
// separate so a spectator never needs a fire history to reconstruct a game.
#[spacetimedb::table(accessor = heatball_state, public)]
pub struct HeatballState {
    #[primary_key]
    pub match_id: u64,
    pub updated_at: Timestamp,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub vx: f32,
    pub vy: f32,
    pub vz: f32,
    pub cyan: u8,
    pub orange: u8,
    pub remaining: f32,
    pub overtime: bool,
    pub kickoff_until: Timestamp,
    pub celebrate_until: Timestamp,
    pub goal_team: u8,
    pub last_touch: u64,
    pub touch_no: u32,
    pub touch_at: Timestamp,
    pub assist: u64,
    pub assist_at: Timestamp,
    pub idle: f32,
}

#[spacetimedb::table(accessor = heatball_stats, public)]
pub struct HeatballStats {
    #[primary_key]
    pub mp_id: u64,
    #[index(btree)]
    pub match_id: u64,
    pub goals: u32,
    pub assists: u32,
    pub touches: u32,
    pub fastest: u32,
}

pub fn grid(ctx: &ReducerContext, m: &GameMatch, mut players: Vec<MatchPlayer>) {
    players.sort_by_key(|p| (p.team, p.id));
    let mut indices = [0usize; 2];
    for mp in players {
        // An explicit leaver in a players-only game keeps their result
        // line but must not become an immovable ghost on the next reset.
        if m.state == MatchState::Live && !mp.alive {
            continue;
        }
        let i = mp.team as usize - 1;
        place(ctx, m, mp, indices[i]);
        indices[i] += 1;
    }
}

fn place(ctx: &ReducerContext, m: &GameMatch, mp: MatchPlayer, index: usize) {
    let start = map_of(m).spawns_in(mode_of(m).spawn_group(mp.team))[index];
    place_car(ctx, m, mp, start, start.pos[0].atan2(start.pos[2]), 0.);
}

pub fn substitute(ctx: &ReducerContext, m: &GameMatch, mp: MatchPlayer) {
    let spots = map_of(m).spawns_in(mode_of(m).spawn_group(mp.team));
    let others = players_in(ctx, m.id);
    let free = spots
        .iter()
        .position(|s| !others.iter().any(|p| p.spawn_id == s.id));
    place(ctx, m, mp, free.unwrap_or(1));
}

pub fn close(ctx: &ReducerContext, id: u64) {
    ctx.db.heatball_state().match_id().delete(id);
    ctx.db.heatball_stats().match_id().delete(id);
}

pub fn started(ctx: &ReducerContext, m: &GameMatch) -> Option<Timestamp> {
    ctx.db
        .heatball_state()
        .match_id()
        .find(m.id)
        .filter(|b| b.goal_team == 0 && b.kickoff_until <= ctx.timestamp)
        .map(|b| b.kickoff_until.max(m.state_changed_at))
}

pub fn start(ctx: &ReducerContext, m: GameMatch) {
    let ends = at_plus(ctx.timestamp, m.time_limit_s as f32);
    let m = set_state(ctx, m, MatchState::Live, Some(ends));
    ctx.db.heatball_state().insert(HeatballState {
        match_id: m.id,
        updated_at: ctx.timestamp,
        x: 0.,
        y: heatball_physics::R,
        z: 0.,
        vx: 0.,
        vy: 0.,
        vz: 0.,
        cyan: 0,
        orange: 0,
        remaining: m.time_limit_s as f32,
        overtime: false,
        kickoff_until: epoch(),
        celebrate_until: epoch(),
        goal_team: 0,
        last_touch: 0,
        touch_no: 0,
        touch_at: epoch(),
        assist: 0,
        assist_at: epoch(),
        idle: 0.,
    });
    schedule_match_timer(
        ctx,
        m.id,
        TimerKind::TimeLimit,
        at_plus(ctx.timestamp, 0.05),
    );
}

fn update_stat(ctx: &ReducerContext, id: u64, mid: u64, edit: impl FnOnce(&mut HeatballStats)) {
    let mut line = ctx
        .db
        .heatball_stats()
        .mp_id()
        .find(id)
        .unwrap_or(HeatballStats {
            mp_id: id,
            match_id: mid,
            goals: 0,
            assists: 0,
            touches: 0,
            fastest: 0,
        });
    let fresh = line.touches == 0;
    edit(&mut line);
    if fresh {
        ctx.db.heatball_stats().insert(line);
    } else {
        ctx.db.heatball_stats().mp_id().update(line);
    }
}

fn touch(ctx: &ReducerContext, b: &mut HeatballState, id: u64, speed: f32) {
    if id == b.last_touch {
        if secs_between(b.touch_at, ctx.timestamp) < 0.15 {
            return;
        }
    } else {
        b.assist = b.last_touch;
        b.assist_at = b.touch_at;
    }
    b.last_touch = id;
    b.touch_at = ctx.timestamp;
    b.touch_no += 1;
    update_stat(ctx, id, b.match_id, |s| {
        s.touches += 1;
        s.fastest = s.fastest.max((speed * 3.6).round() as u32);
    });
}

fn goal(ctx: &ReducerContext, b: &mut HeatballState, team: u8, field: &[Car]) {
    if team == 1 {
        b.cyan += 1;
    } else {
        b.orange += 1;
    }
    b.goal_team = team;
    b.celebrate_until = at_plus(ctx.timestamp, 2.35);
    let same_team = |id| field.iter().any(|c| c.id == id && c.team == team);
    if same_team(b.last_touch) {
        update_stat(ctx, b.last_touch, b.match_id, |s| s.goals += 1);
        if same_team(b.assist) && secs_between(b.assist_at, ctx.timestamp) <= 6. {
            update_stat(ctx, b.assist, b.match_id, |s| s.assists += 1);
        } else {
            b.assist = 0;
        }
    } else {
        b.assist = 0;
    }
}

fn kickoff(ctx: &ReducerContext, m: GameMatch, b: HeatballState, players: Vec<MatchPlayer>) {
    grid(ctx, &m, players);
    let go = at_plus(ctx.timestamp, 2.);
    let end = at_plus(go, b.remaining);
    ctx.db.heatball_state().match_id().update(HeatballState {
        updated_at: ctx.timestamp,
        kickoff_until: go,
        goal_team: 0,
        last_touch: 0,
        celebrate_until: epoch(),
        assist: 0,
        idle: 0.,
        x: 0.,
        y: heatball_physics::R,
        z: 0.,
        vx: 0.,
        vy: 0.,
        vz: 0.,
        ..b
    });
    for pad in ctx
        .db
        .pickup_pad()
        .match_id()
        .filter(m.id)
        .collect::<Vec<_>>()
    {
        if !pad.ready {
            ctx.db.pickup_pad().id().update(PickupPad {
                ready: true,
                respawn_at: None,
                last_taken_by: None,
                ..pad
            });
        }
    }
    schedule_match_timer(ctx, m.id, TimerKind::TimeLimit, go);
    ctx.db.game_match().id().update(GameMatch {
        phase_ends_at: Some(end),
        ..m
    });
}

fn advance(ctx: &ReducerContext, b: &mut HeatballState, players: &[MatchPlayer], dt: f32) {
    let mut ball = Ball {
        p: [b.x, b.y, b.z],
        v: [b.vx, b.vy, b.vz],
    };
    let mut field = Vec::new();
    let mut drivers = Vec::new();
    for p in players.iter().filter(|p| p.alive) {
        let Some(c) = ctx.db.car_state().mp_id().find(p.id) else {
            continue;
        };
        let v = if secs_between(c.updated_at, ctx.timestamp) > 0.15 {
            [0.; 3]
        } else {
            car_vel(&c)
        };
        let nose = rules::nose(c.qx, c.qy, c.qz, c.qw);
        field.push(Car {
            id: p.id,
            team: p.team,
            p: car_pos(&c),
            v,
            nose,
        });
        if rivals::controlled(ctx, p.id) {
            drivers.push((field.len() - 1, c));
        }
    }
    let skill = if drivers.is_empty() {
        0
    } else {
        ctx.db
            .rival_room()
            .match_id()
            .find(b.match_id)
            .map_or(1, |r| r.bot_skill)
    };
    // Reuse the existing guest grace/takeover policy. No rival_tick or
    // combat AI runs for this room. Split screen receives one shared ball.
    for (index, c) in drivers {
        let (p, v, yaw) = steer(&field[index], &field, &ball, dt, skill);
        let (qy, qw) = (yaw * 0.5).sin_cos();
        let player = &mut field[index];
        player.p = p;
        player.v = v;
        player.nose = rules::nose(0., qy, 0., qw);
        ctx.db.car_state().mp_id().update(CarState {
            x: p[0],
            y: p[1],
            z: p[2],
            vx: v[0],
            vy: v[1],
            vz: v[2],
            qx: 0.,
            qy,
            qz: 0.,
            qw,
            updated_at: ctx.timestamp,
            ..c
        });
    }
    // At most one metre of travel per integration step at full shot speed.
    let count = (dt * 60.).ceil() as i32;
    let step = dt / count as f32;
    for n in (0..count).rev() {
        for car in &field {
            if ball.strike(car, step * n as f32) {
                touch(ctx, b, car.id, rules::len(ball.v));
            }
        }
        let team = ball.step(step);
        if team != 0 {
            goal(ctx, b, team, &field);
            break;
        }
    }
    [b.x, b.y, b.z] = ball.p;
    [b.vx, b.vy, b.vz] = ball.v;
    b.idle = if rules::len(ball.v) < 0.6 {
        b.idle + dt
    } else {
        0.
    };
}

pub fn tick(ctx: &ReducerContext, m: GameMatch) {
    let Some(mut b) = ctx.db.heatball_state().match_id().find(m.id) else {
        return;
    };
    let players = players_in(ctx, m.id);
    let now = ctx.timestamp;
    let elapsed = secs_between(b.updated_at.max(b.kickoff_until), now).max(0.);
    let active = players
        .iter()
        .any(|p| !rivals::synthetic(p.identity) && p.connected);
    if !active {
        // Stop the busy loop on empty sockets. Bound abandonment even in a
        // players-only room with no rival disconnect watchdog.
        if elapsed > 60. {
            finish_match(ctx, m);
        } else {
            schedule_match_timer(ctx, m.id, TimerKind::TimeLimit, at_plus(now, 1.));
        }
        return;
    }
    if b.goal_team != 0 {
        if b.overtime || b.cyan.max(b.orange) as u32 >= m.kill_target {
            end_match(ctx, m, Outcome::Team(b.goal_team));
        } else {
            kickoff(ctx, m, b, players);
        }
        return;
    }
    if b.remaining <= elapsed {
        if b.cyan != b.orange {
            end_match(ctx, m, Outcome::Team(if b.cyan > b.orange { 1 } else { 2 }));
        } else if b.overtime {
            end_match(ctx, m, Outcome::Draw);
        } else {
            // Golden goal. Cap the extra period so parked cars cannot
            // create an unbounded scheduled job on Maincloud.
            b.remaining = 90.;
            b.overtime = true;
            kickoff(ctx, m, b, players);
        }
        return;
    }
    if b.idle > 12. {
        kickoff(ctx, m, b, players);
        return;
    }
    b.remaining -= elapsed;
    b.updated_at = now;
    if elapsed > 0. {
        advance(ctx, &mut b, &players, elapsed.min(0.12));
    }
    let next = if b.goal_team != 0 {
        b.celebrate_until
    } else {
        at_plus(now, 0.05)
    };
    ctx.db.heatball_state().match_id().update(b);
    schedule_match_timer(ctx, m.id, TimerKind::TimeLimit, next);
}
