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

pub struct MapInfo {
    pub id: &'static str,
    pub bounds_radius: f32,
    pub kill_floor_y: f32,
    pub modes: &'static [&'static str],
    pub spawns: &'static [SpawnInfo],
    pub pads: &'static [PadInfo],
}

pub use crate::map_data::{MAPS, PICKUP_RADIUS};

pub fn find(id: &str) -> Option<&'static MapInfo> {
    MAPS.iter().find(|m| m.id == id)
}

impl MapInfo {
    pub fn supports(&self, mode_id: &str) -> bool {
        self.modes.iter().any(|m| *m == mode_id)
    }

    pub fn spawns_in(&self, group: &str) -> Vec<&'static SpawnInfo> {
        let v: Vec<_> = self.spawns.iter().filter(|s| s.group == group).collect();
        if v.is_empty() { self.spawns.iter().collect() } else { v }
    }
}
