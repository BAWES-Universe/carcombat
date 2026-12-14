//! Oil is a route denial tool. Each driver ignites once per pool, even if
//! they keep dipping across its edge. Charge for contact, never for the
//! flame tail on an escaping car. All damage still uses the shared armour,
//! team, charge, kill and fire-event paths.
use super::*;

pub(super) const TICKS: u8 = 18;
const PERIOD: f32 = 0.25;
const SPLASH: f32 = 12.;

pub(super) fn tick_damage(paid: u8) -> f32 {
    match paid {
        0 => 14.,       // oil catches
        1..=4 => 4.5,   // first second
        5..TICKS => 1., // smoulder
        _ => 0.,
    }
}

#[spacetimedb::table(accessor = oil_exposure,
    index(accessor = by_pool_driver, btree(columns = [fire_id, victim_mp])))]
struct OilExposure {
    #[primary_key]
    #[auto_inc]
    id: u64,
    fire_id: u64,
    victim_mp: u64,
    first_at: Timestamp,
    paid: u8,
}

pub(super) fn forget(ctx: &ReducerContext, fire_id: u64) {
    ctx.db.oil_exposure().by_pool_driver().delete(fire_id);
}

/// The first report can be splash (any falloff in 0..=12) or an ignition
/// (14). A second splash is never valid. A rejected report must not consume
/// a tick. Jitter slack applies to the elapsed total, never per interval.
fn allowed(paid: u8, since: f32, request: f32) -> bool {
    paid < TICKS && since + 0.14 >= f32::from(paid) * PERIOD &&
        request <= tick_damage(paid) + 0.001
}

fn contact(ctx: &ReducerContext, fire_id: u64, victim_mp: u64) -> OilExposure {
    ctx.db.oil_exposure().by_pool_driver().filter((fire_id, victim_mp)).next()
        .unwrap_or(OilExposure { id: 0, fire_id, victim_mp, first_at: ctx.timestamp, paid: 0 })
}

fn record(ctx: &ReducerContext, mut row: OilExposure) {
    row.paid += 1;
    if row.id == 0 {
        ctx.db.oil_exposure().insert(row);
    } else {
        ctx.db.oil_exposure().id().update(row);
    }
}

/// No extra reducer. Human shooters still submit the observed hit. Validate
/// the requested amount and cadence *after* arc, shield, age and team checks.
pub(super) fn check_report(ctx: &ReducerContext, fire: &FireEvent, victim: u64,
                           first: bool, base: f32) -> Result<(), String> {
    let age = secs_between(fire.fired_at, ctx.timestamp);
    if first && base <= SPLASH + 0.001 {
        if age > rules::NAPALM_LIFE + rules::AGE_SLACK_S {
            return Err("splash after impact window".into());
        }
        return Ok(());
    }
    if age > rules::NAPALM_LIFE + f32::from(TICKS) * PERIOD + rules::AGE_SLACK_S {
        return Err("oil has expired".into());
    }
    let row = contact(ctx, fire.id, victim);
    if !allowed(row.paid, secs_between(row.first_at, ctx.timestamp), base) {
        return Err("invalid oil exposure".into());
    }
    record(ctx, row);
    Ok(())
}

/// Server pilots already advance each oil pool at four samples per second.
/// Remember which driver has ignited independently of all the others.
pub(super) fn pilot_tick(ctx: &ReducerContext, fire: u64, victim: u64) -> f32 {
    let row = contact(ctx, fire, victim);
    let amount = tick_damage(row.paid);
    if amount > 0. { record(ctx, row); }
    amount
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ignition_is_once_per_driver_and_cannot_be_front_loaded() {
        assert!(allowed(0, 0., 14.));
        assert!(!allowed(0, 0., 57.));
        assert!(!allowed(1, 0., 4.5));
        assert!(!allowed(1, 3., 14.));
        assert!(allowed(1, 0.23, 4.5));
        assert!(!allowed(4, 0.5, 4.5));
        assert!(!allowed(5, 2., 4.5));
        assert!(allowed(17, 4.25, 1.));
        assert!(!allowed(18, 5., 1.));
        let pool: f32 = (0..TICKS).map(tick_damage).sum();
        assert_eq!(pool, 45.);
        assert_eq!(SPLASH + pool, rules::weapon("napalm").unwrap().cap_per_victim);
    }
}
