//! Shared by the native graph compiler and the SpacetimeDB module.
//! V1 fields have a four-byte header (width, spacing, version). V2 adds
//! a zero and units per metre to support higher ground at the same size.
pub struct Field {
    pub data: &'static [u8],
    pub width: i32,
    pub cell: f32,
    blocks: usize,
    directory: usize,
    zero: f32,
    step: f32,
}

pub fn word(data: &[u8], i: usize) -> u16 {
    u16::from_le_bytes([data[i], data[i + 1]])
}

impl Field {
    pub fn read(data: &'static [u8]) -> Self {
        let width = word(data, 0) as i32;
        let (directory, zero, step) = match data[3] {
            1 => (4, 80., 0.2),
            2 => (6, data[4] as f32, 1. / data[5] as f32),
            _ => panic!("unsupported field format"),
        };
        let blocks = directory + 2 * (width / 8).pow(2) as usize;
        Self {
            data,
            width,
            cell: data[2] as f32,
            blocks,
            directory,
            zero,
            step,
        }
    }

    pub fn metres(&self, y: u8) -> f32 {
        (y as f32 - self.zero) * self.step
    }

    // Zero means blocked. A tile is constant, a single 8x8 height plane
    // or two planes for stacked roads (deck and underpass).
    pub fn layers(&self, x: i32, z: i32) -> [u8; 2] {
        if !(0..self.width).contains(&x) || !(0..self.width).contains(&z) {
            return [0, 0];
        }
        let tile = ((z / 8) * (self.width / 8) + x / 8) as usize;
        let tag = word(self.data, self.directory + tile * 2);
        if tag & 0x8000 != 0 {
            return [tag as u8, 0];
        }
        let i = self.blocks + (tag as usize & 0x3fff) * 64 + ((z & 7) * 8 + (x & 7)) as usize;
        [
            self.data[i],
            if tag & 0x4000 == 0 {
                0
            } else {
                self.data[i + 64]
            },
        ]
    }
}

// Restrict each local search to this many cells (96 m) along each axis.
pub const SIDE: i32 = 24;
pub const RISE: f32 = 2.51;
