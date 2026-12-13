//! Static map knowledge the server needs: spawn and pickup pad ids and positions.
//! The data itself is generated from the game's `MapRegistry` (see `map_data.rs`).

pub struct SpawnInfo {
    pub id: &'static str,
    pub group: &'static str,
    pub pos: [f32; 3],
}

pub struct PadInfo {
    pub id: &'static str,
    pub kind: &'static str,
    pub pos: [f32; 3],
    pub respawn_s: f32,
}

/// A destructible landmark or hazard zone, keyed by its node path under the map's world node.
pub struct ObjInfo {
    pub key: &'static str,
    /// "destructible" or "hazard"
    pub kind: &'static str,
    pub pos: [f32; 3],
    pub max_hp: f32,
    /// Destructible: seconds until it is rebuilt (<= 0: stays broken).
    pub respawn_s: f32,
    pub warn_s: f32,
    pub active_s: f32,
    pub cooldown_s: f32,
    /// Most damage one report may claim (blast damage / hazard hit + half a second of dps).
    pub damage_cap: f32,
    pub weapon: &'static str,
    /// Hazard set off instantly when this destructible breaks ("" = none).
    pub chain: &'static str,
    /// Hazard trigger plates: [x, y, z, radius].
    pub triggers: &'static [[f32; 4]],
}

pub struct MapInfo {
    pub id: &'static str,
    pub bounds_radius: f32,
    pub kill_floor_y: f32,
    pub modes: &'static [&'static str],
    pub spawns: &'static [SpawnInfo],
    pub pads: &'static [PadInfo],
    pub objects: &'static [ObjInfo],
}

pub use crate::map_data::{MAPS, PICKUP_RADIUS};

pub fn find(id: &str) -> Option<&'static MapInfo> {
    MAPS.iter().find(|m| m.id == id)
}

impl MapInfo {
    pub fn supports(&self, mode_id: &str) -> bool {
        let mode_id = if mode_id == crate::duos::ID { crate::royale::ID } else { mode_id };
        self.modes.iter().any(|m| *m == mode_id)
    }

    pub fn spawns_in(&self, group: &str) -> Vec<&'static SpawnInfo> {
        let v: Vec<_> = self.spawns.iter().filter(|s| s.group == group).collect();
        if v.is_empty() { self.spawns.iter().collect() } else { v }
    }
}
