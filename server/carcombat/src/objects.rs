//! Map objects owned by the server (step 8): destructible landmarks and hazard zones.
//! The game's map scripts build the visuals; the server keeps their state (hp, broken / hazard
//! phase, timers, who set them off) and every client replays it from `map_object` rows.
//! Pure rules here (unit-tested); reducers in lib.rs.

pub const DESTRUCTIBLE: u8 = 1;
pub const HAZARD: u8 = 2;

// destructible states
pub const INTACT: u8 = 0;
pub const BROKEN: u8 = 1;
// hazard states (HazardZone.IDLE/WARN/ACTIVE/COOLDOWN)
pub const IDLE: u8 = 0;
pub const WARN: u8 = 1;
pub const ACTIVE: u8 = 2;
pub const COOLDOWN: u8 = 3;

/// One rocket = 1, a big blast = 3: a single report can never take more.
pub const MAX_HIT_PER_REPORT: f32 = 3.0;
/// A broken landmark's blast can be reported this long after the break (latency).
pub const BLAST_WINDOW_S: f32 = 1.0;
/// Hazard damage reports may trail the end of the active phase by this much.
pub const ACTIVE_GRACE_S: f32 = 0.4;
/// Standing on a trigger plate: its radius plus this slack (positions are 50 ms old).
pub const PLATE_SLACK_M: f32 = 6.0;
/// An explosion can set a plate off from at most this far from the shooter's car.
pub const EXPLOSION_TRIGGER_RANGE_M: f32 = 120.0;

/// Phase a hazard enters when triggered, and how long it lasts.
pub fn hazard_trigger(warn_s: f32, active_s: f32) -> (u8, f32) {
    if warn_s <= 0.0 { (ACTIVE, active_s) } else { (WARN, warn_s) }
}

/// Phase after `state` runs out. IDLE has no end.
pub fn hazard_next(state: u8, active_s: f32, cooldown_s: f32) -> Option<(u8, f32)> {
    match state {
        WARN => Some((ACTIVE, active_s)),
        ACTIVE => Some((COOLDOWN, cooldown_s)),
        COOLDOWN => Some((IDLE, 0.0)),
        _ => None,
    }
}

/// May a car report damage from this object now? `since_s` = time since its last state change.
pub fn env_damage_ok(kind: u8, state: u8, since_s: f32) -> bool {
    match kind {
        DESTRUCTIBLE => state == BROKEN && since_s <= BLAST_WINDOW_S,
        HAZARD => state == ACTIVE || (state == COOLDOWN && since_s <= ACTIVE_GRACE_S),
        _ => false,
    }
}

/// Clamp a reported landmark hit to (0, MAX_HIT_PER_REPORT]; None for junk.
pub fn clamp_hit(amount: f32) -> Option<f32> {
    if amount.is_finite() && amount > 0.0 { Some(amount.min(MAX_HIT_PER_REPORT)) } else { None }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hazard_cycle() {
        assert_eq!(hazard_trigger(1.5, 1.0), (WARN, 1.5));
        assert_eq!(hazard_trigger(0.0, 8.0), (ACTIVE, 8.0));
        assert_eq!(hazard_next(WARN, 1.0, 12.0), Some((ACTIVE, 1.0)));
        assert_eq!(hazard_next(ACTIVE, 1.0, 12.0), Some((COOLDOWN, 12.0)));
        assert_eq!(hazard_next(COOLDOWN, 1.0, 12.0), Some((IDLE, 0.0)));
        assert_eq!(hazard_next(IDLE, 1.0, 12.0), None);
    }

    #[test]
    fn env_damage_only_while_dangerous() {
        assert!(env_damage_ok(DESTRUCTIBLE, BROKEN, 0.2));
        assert!(!env_damage_ok(DESTRUCTIBLE, BROKEN, 5.0));
        assert!(!env_damage_ok(DESTRUCTIBLE, INTACT, 0.0));
        assert!(env_damage_ok(HAZARD, ACTIVE, 3.0));
        assert!(env_damage_ok(HAZARD, COOLDOWN, 0.1));
        assert!(!env_damage_ok(HAZARD, COOLDOWN, 2.0));
        assert!(!env_damage_ok(HAZARD, WARN, 0.0));
        assert!(!env_damage_ok(HAZARD, IDLE, 0.0));
    }

    #[test]
    fn landmark_hits_are_clamped() {
        assert_eq!(clamp_hit(1.0), Some(1.0));
        assert_eq!(clamp_hit(50.0), Some(MAX_HIT_PER_REPORT));
        assert_eq!(clamp_hit(-1.0), None);
        assert_eq!(clamp_hit(f32::NAN), None);
    }
}
