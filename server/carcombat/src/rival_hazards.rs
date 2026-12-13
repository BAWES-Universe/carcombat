//! Process server seats against the same active map_object rows as human
//! clients. Bake after map changes with server/tools/bake_rival_hazards.gd.
use super::*;

// One private ledger per object, replaced on a new activation and deleted
// with the room. A late arrival never takes a blast from an old event.
#[spacetimedb::table(accessor = rival_exposure)]
struct RivalExposure {
    #[primary_key]
    object: u64,
    #[index(btree)]
    match_id: u64,
    seq: u32,
    caught: Vec<u64>,
    sampled: Timestamp,
}

pub(super) fn clear(ctx: &ReducerContext, id: u64) {
    ctx.db.rival_exposure().match_id().delete(id);
}

#[derive(Clone, Copy)]
enum Effect {
    Blast { lift: f32, radius: f32, side: usize, offset: usize },
    Fire { radius: f32, height: f32, hit: f32, dps: f32 },
    Surge { half: f32, floor: f32, bank: f32, depth: f32, edge: f32, rise: f32, hit: f32 },
}

include!("nav/hazards.rs");

impl Effect {
    // Match Destructible.break_now, HazardZone._hurt and the map's inside()
    // predicate. The surge fills the channel itself, irrespective of the
    // location of the driver on the remote switch.
    fn damage(self, info: &maps::ObjInfo, pos: Vec3, first: bool, dt: f32) -> f32 {
        let [x, y, z] = rules::sub(pos, info.pos);
        match self {
            Self::Blast { lift, radius, side, offset } => {
                let dist = rules::dist([x, y - lift, z], [0.; 3]);
                if !first || dist > radius { return 0.; }
                // World-only visibility from the broken object's centre.
                // The destroyed collider was excluded from these rays.
                let voxel = |d: f32| ((d * 0.5).round() as i32 + (side / 2) as i32) as usize;
                let (u, v, w) = (voxel(x), voxel(y - 0.72), voxel(z));
                if u.max(v).max(w) >= side { return 0.; }
                let bit = u + side * (v + w * side);
                if COVER[offset + bit / 8] & (1 << (bit % 8)) != 0 { return 0.; }
                info.damage_cap * (1. - dist / radius).max(0.35)
            }
            Self::Fire { radius, height, hit, dps } => {
                if x*x + z*z >= radius*radius || y >= height { return 0.; }
                if first { hit } else { dps * dt }
            }
            Self::Surge { half, floor, bank, depth, edge, rise, hit } => {
                if !first { return 0.; }
                let d = (x.abs() - half).max(0.).hypot(z);
                let t = ((d - floor) / bank).clamp(0., 1.);
                let ground = -depth * (1. - t*t * (3. - 2.*t));
                if d < edge && y < ground + rise { hit } else { 0. }
            }
        }
    }
}

fn on_plate(info: &maps::ObjInfo, p: Vec3) -> bool {
    info.triggers.iter().any(|&[x, y, z, radius]| {
        (p[1] - y).abs() < 2.5 && rules::dist_xz(p, [x, y, z]) <= radius
    })
}

// An owner can catch their own blast. They receive no kill credit.
// Shielded or allied cars still consume the hazard's first-contact pulse.
fn protected(shielded: bool, team: u8, other_team: Option<u8>, friendly_fire: bool) -> bool {
    shielded || (!friendly_fire && team != 0 && other_team == Some(team))
}

pub(super) fn advance(ctx: &ReducerContext, m: &GameMatch) {
    if m.state != MatchState::Live || !armed(m, ctx.timestamp) || map_of(m).objects.is_empty() {
        return;
    }
    // The largest map_object set has eight entries. Don't load the car
    // snapshot at all until a plate, active zone or fresh blast needs it.
    let mut cars = None;
    for o in ctx.db.map_object().match_id().filter(m.id) {
        let blast = o.kind == objects::DESTRUCTIBLE && o.state == objects::BROKEN
            && secs_between(o.changed_at, ctx.timestamp) <= objects::BLAST_WINDOW_S;
        let plate = o.kind == objects::HAZARD && o.state == objects::IDLE;
        let active = o.kind == objects::HAZARD && o.state == objects::ACTIVE
            && o.until.is_some_and(|until| until > ctx.timestamp);
        if !blast && !plate && !active { continue; }
        let Ok(info) = obj_info(m, &o.key) else { continue };
        if plate && info.triggers.is_empty() { continue; }
        let Some(shape) = effect(&m.map_id, &o.key) else { continue };
        let previous = ctx.db.rival_exposure().object().find(o.id);
        let exists = previous.is_some();
        let record = previous.filter(|r| r.seq == o.seq);
        if blast && record.is_some() { continue; }
        let drivers = cars.get_or_insert_with(|| {
            players_in(ctx, m.id).into_iter()
                .filter(|p| p.alive && rivals::controlled(ctx, p.id))
                .filter_map(|p| ctx.db.car_state().mp_id().find(p.id).map(|c| (p.id, car_pos(&c))))
                .collect::<Vec<_>>()
        });
        if plate {
            if let Some(by) = drivers.iter().filter(|(_, p)| on_plate(info, *p))
                .map(|(id, _)| *id).filter(|id| get_mp(ctx, *id).is_ok_and(|p| p.alive)).min()
            {
                trigger_object(ctx, info, o, Some(by));
            }
            continue;
        }
        let mut row = record.unwrap_or_else(|| RivalExposure {
            object: o.id, match_id: m.id, seq: o.seq, caught: Vec::new(), sampled: ctx.timestamp,
        });
        let dt = secs_between(row.sampled, ctx.timestamp).clamp(0., 0.1);
        let mut dirty = blast;
        let attacker = o.by_mp.and_then(|id| get_mp(ctx, id).ok()).filter(|a| a.match_id == m.id);
        for &(id, pos) in drivers.iter() {
            let first = !row.caught.contains(&id);
            let raw = shape.damage(info, pos, first, dt);
            if raw <= 0. { continue; }
            let Ok(victim) = get_mp(ctx, id) else { continue };
            if !victim.alive { continue; }
            if first { row.caught.push(id); }
            dirty = true;
            let source = attacker.as_ref().filter(|a| a.id != id);
            if protected(victim.shield_until > ctx.timestamp, victim.team,
                source.map(|a| a.team), mode_of(m).friendly_fire()) {
                continue;
            }
            let lethal = raw >= victim.health;
            apply_damage(ctx, m, victim, source.map(|a| a.id), info.weapon, raw);
            if lethal && !get_match(ctx, m.id).is_ok_and(|game| game.state == MatchState::Live) {
                return;
            }
        }
        if dirty {
            row.sampled = ctx.timestamp;
            if exists { ctx.db.rival_exposure().object().update(row); }
            else { ctx.db.rival_exposure().insert(row); }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hazard(map: &str, key: &str) -> (Effect, &'static maps::ObjInfo) {
        let info = maps::find(map).unwrap().objects.iter().find(|o| o.key == key).unwrap();
        (effect(map, key).unwrap(), info)
    }

    #[test]
    fn survey_covers_every_object() {
        for m in maps::MAPS {
            for info in m.objects {
                let zone = effect(m.id, info.key).unwrap();
                match zone {
                    Effect::Blast { radius, side, offset, .. } => {
                        assert!(radius > 0. && side % 2 == 1);
                        assert!(offset + (side.pow(3) + 7) / 8 <= COVER.len());
                        assert_eq!(info.kind, "destructible");
                    }
                    _ => assert_eq!(info.kind, "hazard"),
                }
            }
        }
    }

    #[test]
    fn blast_falloff_and_cover() {
        let (blast, pump) = hazard("wafra", "Pump5");
        let [x, _, z] = pump.pos;
        assert_eq!(blast.damage(pump, [x + 11., 2., z], true, 0.1), 17.5);
        assert_eq!(blast.damage(pump, [x + 22., 2., z], true, 0.1), 35. * 0.35);
        assert_eq!(blast.damage(pump, [x + 23., 2., z], true, 0.1), 0.);
        assert_eq!(blast.damage(pump, [x + 11., 2., z], false, 0.1), 0.);
        let (gate, info) = hazard("safat", "WestBaggage");
        let [x, _, z] = info.pos;
        assert!(gate.damage(info, [x + 4., 0.72, z], true, 0.1) > 0.);
        assert_eq!(gate.damage(info, [x + 10., 0.72, z], true, 0.1), 0.);
    }

    #[test]
    fn channel_catches_once_and_never_hits_the_bridge() {
        let (surge, info) = hazard("desal", "SurgeChannel");
        assert!(on_plate(info, [0., 0.72, 26.]));
        assert!(!on_plate(info, [0., 3., 26.]));
        assert!(!on_plate(info, [3.1, 1., -26.]));
        assert_eq!(surge.damage(info, [9., -2.2, 0.], true, 0.1), 30.);
        assert_eq!(surge.damage(info, [9., -2.2, 0.], false, 0.1), 0.);
        assert_eq!(surge.damage(info, [9., 4.8, 0.], true, 0.1), 0.);
        assert_eq!(surge.damage(info, [76., 1., 0.], true, 0.1), 0.);
    }

    #[test]
    fn fire_first_contact_and_team_protection() {
        let (fire, info) = hazard("flare_field", "Wellhead_45/Fire");
        let [x, _, z] = info.pos;
        assert_eq!(fire.damage(info, [x, 0.72, z], true, 0.1), 6.);
        assert_eq!(fire.damage(info, [x, 0.72, z], false, 0.1), 1.6);
        assert_eq!(fire.damage(info, [x + 5.6, 0.72, z], true, 0.1), 0.);
        assert_eq!(fire.damage(info, [x, 6., z], true, 0.1), 0.);
        assert!(protected(true, 0, None, true));
        assert!(protected(false, 1, Some(1), false));
        assert!(!protected(false, 1, Some(2), false));
        assert!(!protected(false, 1, None, false));
    }
}
