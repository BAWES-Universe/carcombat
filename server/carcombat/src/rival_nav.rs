//! Baked world collision for server-controlled rivals only. No Godot runtime,
//! path cache, table scans or per-map decompression. Regenerate the fields
//! with server/tools/bake_rival_nav.gd when static map collision changes.
//!
//! Coordinates are metres. Gates remain closed in this approximation.
//! The survey excludes moving props, jumps and changing hazard state.
//! Wafra and Jal use 4 m cells. Smaller maps use 2 m cells. The little-endian
//! header is width (u16), spacing (u8), format version (u8), followed
//! by one u16 per tile and the indexable 64-byte height blocks.

use std::cmp::Reverse;
use std::collections::BinaryHeap;

type Point = [f32; 3];

struct Field {
    data: &'static [u8],
    width: i32,
    cell: f32,
    blocks: usize,
}

fn word(data: &[u8], i: usize) -> u16 {
    u16::from_le_bytes([data[i], data[i + 1]])
}

fn field(map: &str) -> Option<Field> {
    let data: &[u8] = match map {
        "junkyard" => include_bytes!("nav/junkyard.nav"),
        "canyon" => include_bytes!("nav/canyon.nav"),
        "corniche" => include_bytes!("nav/corniche.nav"),
        "desal" => include_bytes!("nav/desal.nav"),
        "flare_field" => include_bytes!("nav/flare_field.nav"),
        "furnace" => include_bytes!("nav/furnace.nav"),
        "mutla" => include_bytes!("nav/mutla.nav"),
        "safat" => include_bytes!("nav/safat.nav"),
        "shuwaikh" => include_bytes!("nav/shuwaikh.nav"),
        "souq" => include_bytes!("nav/souq.nav"),
        "jal" => include_bytes!("nav/jal.nav"),
        "wafra" => include_bytes!("nav/wafra.nav"),
        _ => return None,
    };
    let width = word(data, 0) as i32;
    let blocks = 4 + 2 * (width / 8).pow(2) as usize;
    Some(Field { data, width, cell: data[2] as f32, blocks })
}

fn metres(y: u8) -> f32 {
    (y as f32 - 80.) * 0.2
}

impl Field {
    // Each 8x8 tile is constant, a single height plane, or two stacked
    // planes. Zero means blocked / absent. Other heights are in 20 cm units.
    fn layers(&self, x: i32, z: i32) -> [u8; 2] {
        if !(0..self.width).contains(&x) || !(0..self.width).contains(&z) {
            return [0, 0];
        }
        let tile = ((z / 8) * (self.width / 8) + x / 8) as usize;
        let tag = word(self.data, 4 + tile * 2);
        if tag & 0x8000 != 0 {
            return [tag as u8, 0];
        }
        let i = self.blocks + (tag as usize & 0x3fff) * 64 + ((z & 7) * 8 + (x & 7)) as usize;
        [self.data[i], if tag & 0x4000 == 0 { 0 } else { self.data[i + 64] }]
    }

    fn cell_at(&self, p: Point) -> Option<(i32, i32)> {
        let half = self.width / 2;
        if !p.iter().all(|n| n.is_finite())
            || p[0].abs().max(p[2].abs()) > half as f32 * self.cell
        {
            return None;
        }
        Some(((p[0] / self.cell).round() as i32 + half, (p[2] / self.cell).round() as i32 + half))
    }

    fn closest(&self, x: i32, z: i32, y: f32) -> Option<f32> {
        let [low, high] = self.layers(x, z);
        if low == 0 {
            return None;
        }
        let h = if high != 0 && y > (metres(low) + metres(high)) * 0.5 { high } else { low };
        Some(metres(h))
    }

    fn climb(&self) -> f32 {
        if self.cell == 4. { 3.01 } else { 1.21 }
    }

    fn connected(&self, x: i32, z: i32, y: f32) -> Option<f32> {
        self.closest(x, z, y).filter(|h| (*h - y).abs() <= self.climb())
    }

    // Only interpolate neighbours on the same road. Never blend a deck
    // through its underside or let the interpolation make a wall passable.
    fn floor(&self, p: Point) -> Option<f32> {
        let (x, z) = self.cell_at(p)?;
        let y = self.closest(x, z, p[1] - 0.8)?;
        let dx = p[0] / self.cell - (x - self.width / 2) as f32;
        let dz = p[2] / self.cell - (z - self.width / 2) as f32;
        let u = x + if dx < 0. { -1 } else { 1 };
        let v = z + if dz < 0. { -1 } else { 1 };
        let a = self.connected(u, z, y);
        let b = self.connected(x, v, y);
        let c = self.closest(u, v, y).filter(|h| {
            a.is_some_and(|a| (h - a).abs() <= self.climb())
                || b.is_some_and(|b| (h - b).abs() <= self.climb())
        });
        let (dx, dz) = (dx.abs(), dz.abs());
        let mut weight = (1. - dx) * (1. - dz);
        let mut sum = y * weight;
        for (h, w) in [(a, dx * (1. - dz)), (b, dz * (1. - dx)), (c, dx * dz)] {
            if let Some(value) = h {
                weight += w;
                sum += value * w;
            }
        }
        let h = sum / weight;
        (h <= p[1] + 0.85 && h >= p[1] - 2.6).then_some(h)
    }
}

/// Ground Y under a rival's next position, or no viable step. Keep the
/// previous chassis height in p[1] and subdivide fast motion at <= 1 metre.
pub fn surface(map_id: &str, p: Point) -> Option<f32> {
    field(map_id)?.floor(p)
}

/// Conservative muzzle-height line of sight. A car can see along an
/// underpass but cannot see through the deck or the side of a ridge.
pub fn clear(map_id: &str, from: Point, to: Point) -> bool {
    let Some(f) = field(map_id) else { return false };
    f.trace(from, to, 2 * f.width + 1, |x, z, entry, exit| {
        let y = from[1] + (to[1] - from[1]) * entry + 0.45;
        let next = from[1] + (to[1] - from[1]) * exit + 0.45;
        let [low, high] = f.layers(x, z);
        low != 0 && y.min(next) > metres(low) + 0.1
            && (high == 0 || y.max(next) < metres(high) - 1.2 || y.min(next) > metres(high) + 0.1)
    })
}

/// Return the goal while the approach is drivable or a short-lived
/// waypoint. Refresh on a planning tick rather than every motion substep.
pub fn steer(map_id: &str, from: Point, goal: Point) -> Point {
    let Some(f) = field(map_id) else { return from };
    let goal = approach(map_id, from, goal);
    let (Some(start), Some(end)) = (f.cell_at(from), f.cell_at(goal)) else { return from };
    let Some(y) = f.closest(start.0, start.1, from[1] - 0.8) else { return from };
    if f.lane(from, y, goal, if f.cell == 4. { 12 } else { 15 }) {
        return goal;
    }
    f.route(from, start, y, end, goal[1]).unwrap_or(from)
}

// Jal has a continuous ring road, eight spokes and sheer cliffs along the
// southern approaches. Pick a short-term aim in constant space. The same
// bounded local planner handles the actual terrain, cover and overpasses.
fn jal_road([x, y, z]: Point, goal: Point) -> Point {
    const BELT: f32 = 832.;
    let [gx, gy, gz] = goal;
    // Don't divert close fights, the final circle or trips along the open
    // northern plateau. The highway is for crossing between districts.
    let dx = gx - x;
    let dz = gz - z;
    if dx * dx + dz * dz < 265. * 265. || (z < -235. && gz < -235.) {
        return goal;
    }
    let r = (x * x + z * z).sqrt();
    let g = (gx * gx + gz * gz).sqrt();
    if r < 265. || g < 200. || r.max(g) < 548. {
        return goal;
    }
    let along = x * gx + z * gz;
    let spoke = x.abs().min(z.abs()).min((x.abs() - z.abs()).abs());
    if r.max(g) < 740. && spoke < 30. && along < 0.84 * r * g {
        return [128. * x / r, 0., 128. * z / r]; // cut through Gate 80
    }

    // Unit direction of the belt junction. Stay 40 m beside Sabiya Span
    // when turning onto the belt. On the southern bluffs, use the gentle
    // shoulders about six degrees off the cardinal roads.
    let junction = |x: f32, y: f32, z: f32, r: f32| {
        if z > 0. && x.abs() < 56. && y < 8. {
            (0.048 * x.signum(), 0.99885)
        } else if z < 0. || y < 8. {
            (x / r, z / r)
        } else if x.abs() > z {
            (0.9945 * x.signum(), 0.105)
        } else {
            (0.105 * x.signum(), 0.9945)
        }
    };
    let (tx, tz) = junction(gx, gy, gz, g);
    let on_belt = (r - BELT).abs() <= 30.;
    if tx * x + tz * z > 0.9997 * r {
        // Aligned to within 20 m. Clear the outer cliff before turning.
        if (802.0..956.0).contains(&r) && g > 964. {
            return [964. * tx, y, 964. * tz];
        }
        if on_belt && g < 700. {
            return [700. * tx, 0., 700. * tz];
        }
    }
    if !on_belt {
        let (sx, sz) = junction(x, y, z, r);
        let same_side = (r - BELT) * (g - BELT) > 0.;
        if same_side && (along > 0.982 * r * g || tx * sx + tz * sz > 0.995) {
            return goal;
        }
        // Reach the shoulder on the high side before descending.
        let high = z > 0. && y > 8. && sx * x + sz * z < 0.999 * r;
        let lane = if high { BELT + 139. * (r - BELT).signum() } else { BELT };
        return [lane * sx, y, lane * sz];
    }
    // Advance 30 m around the shorter arc, without trig or a waypoint list.
    let s = BELT / r;
    let v = 0.036 * (x * tz - z * tx).signum();
    [s * (0.99935 * x - v * z), y, s * (0.99935 * z + v * x)]
}

// Long detours that start outside the local search window. Follow the
// ramp toes and underpass mouths from the corresponding MapDef.route.
// These are aims only: the collision field still validates every step.
fn approach(map: &str, [x, y, z]: Point, goal: Point) -> Point {
    let [gx, gy, gz] = goal;
    let sign = |v: f32| if v < 0. { -1. } else { 1. };
    let high = gy - y > 0.7;
    let ramp = |lane: f32, base: f32, lip: f32, top: f32| {
        if (x - lane).abs() < 5. && (z - lip) * (base - lip) > 0. {
            [lane, top, lip]
        } else {
            [lane, 0., base]
        }
    };
    match map {
        "jal" => {
            let mid = if gz.abs() < 100. { 0. } else { 832. };
            let deck = (gy - 10.).abs() < 0.1 && gx.abs() < 1. && y < 9.;
            // Switch to climbing just before reaching the 132 m ramp aim.
            let aim = if deck && (x.abs() > 10. || (z - mid).abs() > 136.) {
                [0., 0., mid + sign(z - mid) * 132.]
            } else { goal };
            jal_road([x, y, z], aim)
        }
        "wafra" if gy <= -8. && y > -6. && (gx.abs() - 224.).abs() < 10.
            && (gz % 480.).abs() < 0.01 && (x - gx).abs() < 80. && (z - gz).abs() < 36. =>
            [gx, -9., gz + sign(z - gz) * 48.],
        "wafra" if high && (gy - 6.).abs() < 0.01 && (x - gx).abs() < 120.
            && (z - gz).abs() < 120. && ((gx + 48.) % 480.).abs() < 0.01
            && ((gz - 56.) % 480.).abs() < 0.01 =>
        {
            if (z - gz).abs() < 7. && (x - gx).abs() > 12. { goal }
            else { [gx + sign(x - gx) * 44., 0., gz] }
        }
        "canyon" if y < 2.2 && x.abs() < 33. && z.abs() > 3.5
            && (gy > 2. || (z * gz < 0. && gx.abs() < 32.)) =>
            [36. * sign(x), 0., 7. * sign(z)],
        "corniche" if high && gy > 4. && gz < -65. =>
            ramp(sign(x) * 26., -36., -72., 5.),
        "desal" if high && gy > 3.5 && (gx - 9.).abs() < 5. =>
            ramp(9., sign(z) * 48., sign(z) * 16., 4.1),
        "flare_field" if high && gy > 5. && (gx - 53.).abs() < 5. =>
            ramp(53., sign(z) * 54., sign(z) * 16., 6.25),
        "shuwaikh" if high && gy > 7. =>
            if gx < 0. { ramp(-56., sign(z) * 72., sign(z) * 18., 9.) }
            else { ramp(47., -72., -18., 9.) },
        "souq" if high && gy > 6. && y < 7. =>
            ramp(29. * sign(x), sign(z) * 72., sign(z) * 30., 8.),
        "mutla" if high && gy > 6. && gz.abs() < 24. && x > -26. && x < 47. =>
            if z.abs() < 17. { [if x > 17. { 28. } else { 0. }, 0., sign(z) * 32.] }
            else { [if x > 15. { 56. } else { -36. }, 6., sign(z) * 24.] },
        "mutla" if gy < 2. && (gx - 28.).abs() < 8. && gz.abs() < 12. => {
            // Closed service gate. Descend beside the viaduct and enter
            // from the north. Exit the central cut before turning across.
            if z.abs() < 17. && y > 5. {
                [if x > 15. { 60. } else { -42. }, 6., -30.]
            } else if x.abs() < 14. && z > -20. {
                [0., 0., -32.]
            } else if z > 12. && x > 12. {
                [0., 0., 32.]
            } else if (x - 28.).abs() > 6. {
                [28., 0., -30.]
            } else {
                goal
            }
        }
        "safat" => {
            let dz = z + 59.;
            let side = sign(dz);
            if high && gy > 9. && gz < -36. {
                return ramp(sign(x) * 66., -59. + side * 78., -59. + side * 12., 10.);
            }
            if high && gy > 6. && gx < -65. && gz > 40. {
                return ramp(-83., 62. + sign(z - 62.) * 62., 62. + sign(z - 62.) * 16., 7.);
            }
            if gy >= 6. {
                return goal;
            }
            // Descend from departures or go round the outer ramp toe.
            let baggage = gz < -40. && gz > -78. && gx.abs() > 30. && gx.abs() < 48.;
            if dz.abs() > 56. && dz.abs() < 84. && (55.0..76.0).contains(&x.abs()) {
                let exit = if gx * sign(x) > 75. { 88. } else { 44. };
                return [sign(x) * exit, 0., -59. + side * 79.];
            }
            if dz.abs() < 70. && x.abs() < 76. && (y > 4. || x.abs() > 55.) {
                return [sign(x) * 66., 0., -59. + side * 76.];
            }
            if dz.abs() < 72. && ((x.abs() > 75. && gx * sign(x) < 55.)
                || (x.abs() < 55. && gx.abs() > 75. && (gz + 59.).abs() < 70.))
            {
                let direction = if x.abs() > 75. { sign(x) } else { sign(gx) };
                return [direction * 66., 0., -59. + side * 80.];
            }
            // Closed baggage shutters only allow access from the north.
            if baggage {
                if (x - gx).abs() < 7. && z < -40. {
                    return goal;
                }
                if z < -78. {
                    return [gx, 0., -88.];
                }
            }
            if (dz * (gz + 59.) < 0. || baggage) && x.abs() < 76. && gx.abs() < 76. && y < 5. {
                if x.abs() > 10. { [0., 0., -59. + side * 34.] }
                else if baggage { [0., 0., -93.] }
                else { [0., 0., -59. - side * 34.] }
            } else {
                goal
            }
        }
        _ => goal,
    }
}

type Cell = (i32, i32);

impl Field {
    // Traverse the exact segment from the car, not a parallel line between
    // cell centres. Thin bridges must intercept steep shots even within one
    // horizontal cell. The callback sees the interval inside each column.
    fn trace(&self, from: Point, to: Point, limit: i32,
        mut visit: impl FnMut(i32, i32, f32, f32) -> bool,
    ) -> bool {
        let (Some((mut x, mut z)), Some(_)) = (self.cell_at(from), self.cell_at(to)) else {
            return false;
        };
        let boundary = |i: i32, a: f32, b: f32| {
            let d = b - a;
            if d == 0. {
                return (0, f32::INFINITY, f32::INFINITY);
            }
            let edge = ((i - self.width / 2) as f32 + 0.5 * d.signum()) * self.cell;
            (d.signum() as i32, ((edge - a) / d).max(0.), self.cell / d.abs())
        };
        let (sx, mut tx, step_x) = boundary(x, from[0], to[0]);
        let (sz, mut tz, step_z) = boundary(z, from[2], to[2]);
        let mut entry = 0.;
        for _ in 0..limit {
            let t = tx.min(tz).min(1.);
            if !visit(x, z, entry, t) {
                return false;
            }
            if t >= 1. {
                return true;
            }
            if tx == tz && (!visit(x + sx, z, t, t) || !visit(x, z + sz, t, t)) {
                return false;
            }
            if tx == t {
                x += sx;
                tx += step_x;
            }
            if tz == t {
                z += sz;
                tz += step_z;
            }
            entry = t;
        }
        true
    }

    fn lane(&self, from: Point, mut y: f32, to: Point, limit: i32) -> bool {
        self.trace(from, to, limit, |x, z, _, exit| {
            let Some(h) = self.connected(x, z, y) else { return false };
            y = h;
            exit < 1. || (to[1] - y).abs() <= 2.0
        })
    }

    // Bounded best-first local search. No map-sized allocation on Wafra:
    // one byte of backtrace per local road, at most 112 nodes expanded.
    fn route(&self, from: Point, start: Cell, height: f32, end: Cell, target_y: f32) -> Option<Point> {
        const LIMIT: i32 = 20;
        const SIDE: i32 = LIMIT * 2 + 1;
        const DIR: [Cell; 4] = [(1, 0), (-1, 0), (0, 1), (0, -1)];
        let key = |x: i32, z: i32, layer: usize| {
            (((z - start.1 + LIMIT) * SIDE + x - start.0 + LIMIT) * 2) as usize + layer
        };
        let mut parent = [0u8; (SIDE * SIDE * 2) as usize];
        let distance = |x: i32, z: i32| {
            let dx = (end.0 - x).abs();
            let dz = (end.1 - z).abs();
            10 * dx.max(dz) + 4 * dx.min(dz)
        };
        let start_distance = distance(start.0, start.1);
        let layer = usize::from(metres(self.layers(start.0, start.1)[0]) != height);
        parent[key(start.0, start.1, layer)] = 1;
        let mut open = BinaryHeap::with_capacity(48);
        open.push(Reverse((0, 0, start.0, start.1, layer)));
        let mut best = None;
        let mut rank = i32::MAX;
        for _ in 0..112 {
            let Some(Reverse((_, cost, x, z, layer))) = open.pop() else { break };
            let y = metres(self.layers(x, z)[layer]);
            let distance = distance(x, z);
            let vertical = ((target_y - y).abs() - 1.5).max(0.).min(25.) as i32 * 6;
            if cost > 0 {
                // Prefer a route past the obstruction to stopping right
                // against it, even when it requires a brief retreat.
                let score = distance + vertical - cost * 5;
                if score < rank {
                    rank = score;
                    best = Some((x, z, layer));
                }
                // A distant Wafra destination will be replanned well
                // before arrival. Stop once a useful detour is available.
                if self.cell == 4. && cost >= 16 && start_distance > 250
                    && distance + 60 < start_distance
                {
                    break;
                }
                if (x, z) == end && (target_y - y).abs() < 2.5 {
                    best = Some((x, z, layer));
                    break;
                }
            }
            if cost == LIMIT {
                continue;
            }
            for (i, (sx, sz)) in DIR.iter().enumerate() {
                let (nx, nz) = (x + sx, z + sz);
                for (nl, h) in self.layers(nx, nz).into_iter().enumerate() {
                    if h == 0 || (metres(h) - y).abs() > self.climb() {
                        continue;
                    }
                    let id = key(nx, nz, nl);
                    if parent[id] != 0 {
                        continue;
                    }
                    parent[id] = 1 + (i * 2 + layer) as u8;
                    let estimate = (end.0 - nx).abs() + (end.1 - nz).abs();
                    open.push(Reverse((cost * 2 + estimate * 3, cost + 1, nx, nz, nl)));
                }
            }
        }
        let (mut x, mut z, mut layer) = best?;
        while (x, z) != start {
            let y = metres(self.layers(x, z)[layer]);
            let aim = [
                (x - self.width / 2) as f32 * self.cell,
                y + 0.8,
                (z - self.width / 2) as f32 * self.cell,
            ];
            if self.lane(from, height, aim, LIMIT + 1) {
                return Some(aim);
            }
            let trace = (parent[key(x, z, layer)] - 1) as usize;
            let (sx, sz) = DIR[trace / 2];
            x -= sx;
            z -= sz;
            layer = trace % 2;
        }
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_arena_is_bounded_with_driveable_ground() {
        let mut bytes = 0;
        for map in ["junkyard", "canyon", "corniche", "desal", "flare_field", "furnace",
            "mutla", "safat", "shuwaikh", "souq", "wafra", "jal"]
        {
            let f = field(map).unwrap();
            bytes += f.data.len();
            assert_eq!(f.data[3], 1);
            assert!(f.width % 8 == 0 && (f.cell == 2. || f.cell == 4.));
            let mut roads = 0;
            for z in 0..f.width {
                for x in 0..f.width {
                    let [low, high] = f.layers(x, z);
                    if high != 0 {
                        assert!(low > 0 && high > low + 12, "{map} ({x}, {z})");
                    }
                    roads += usize::from(low > 0);
                }
            }
            assert!(roads > 2_000, "{map}");
            assert_eq!(surface(map, [2000., 1., 0.]), None);
            assert!(!clear(map, [f32::NAN, 0., 0.], [0.; 3]));
        }
        // 297 KB for the existing eleven surveys + 392 KB for the escarpment.
        assert!(bytes < 725_000, "review WASM footprint before raising this budget");
        assert_eq!(surface("unknown", [0.; 3]), None);
    }

    #[test]
    fn stacked_roads_keep_their_height_and_cover() {
        for (map, x, z, low, high) in [
            ("souq", 0., 0., 0., 8.),
            ("mutla", 0., 0., -3., 7.5),
            ("jal", 0., 0., 0., 10.),
            ("jal", 0., 832., 0., 10.),
            ("wafra", 224., 0., -9., 0.),
            ("safat", 0., -54., 0., 10.),
        ] {
            let a = [x, low + 0.72, z];
            let b = [x, high + 0.72, z];
            assert!((surface(map, a).unwrap() - low).abs() <= 0.11, "{map}");
            assert!((surface(map, b).unwrap() - high).abs() <= 0.11, "{map}");
            assert!(clear(map, a, [x, a[1], z + 4.]), "{map}");
            assert!(clear(map, b, [x, b[1], z + 4.]), "{map}");
            assert!(!clear(map, a, [x, b[1], z + 6.]), "{map}");
        }
    }

    #[test]
    fn ramp_is_smooth_but_ridge_blocks_shots() {
        let mut y = 0.;
        for i in (0..=104).rev() {
            let h = surface("junkyard", [i as f32 / 4., y + 0.72, 0.]).unwrap();
            assert!((h - y).abs() < 0.11, "height discontinuity at {i}");
            y = h;
        }
        assert!((y - 2.6).abs() < 0.01);
        let start = [-26., 0.72, 0.];
        let end = [26., 0.72, 0.];
        assert!(!clear("junkyard", start, end));
        assert_eq!(steer("junkyard", start, end), end);
    }

    #[test]
    fn route_around_the_blocked_terminal_instead_of_driving_into_it() {
        let mut start = [20., 0.72, -34.];
        let goal = [20., 0.72, -86.];
        assert!(!clear("safat", start, goal));
        for _ in 0..12 {
            if start == goal {
                break;
            }
            let next = steer("safat", start, goal);
            assert_ne!(next, start);
            assert!(clear("safat", start, next), "{start:?} -> {next:?}");
            start = next;
        }
        assert_eq!(start, goal);
    }

    // No steering physics here. Test only the grid planner at 8 m intervals
    // with metre-long substeps and a finite detour budget. See rival_brain
    // for vehicle steering tests. Run the exhaustive version with:
    // cargo test --locked --release rival_nav -- --nocapture
    fn reaches_pad(map: &str, mut p: Point, goal: Point) -> bool {
        let distance = |a: Point, b: Point| (a[0] - b[0]).hypot(a[2] - b[2]);
        let budget = (distance(p, goal) * 2.3 + 80.).max(120.);
        let mut travel = 0.;
        // The old 240-plan ceiling covered only 1,920 m of a 2,800 m map.
        // Allow enough planning ticks for the unchanged travel budget.
        let steps = ((budget / 8.).ceil() as usize).max(240);
        for _ in 0..steps {
            let aim = steer(map, p, goal);
            let d = distance(p, aim);
            if d < 0.01 {
                return false;
            }
            let dx = (aim[0] - p[0]) / d;
            let dz = (aim[2] - p[2]) / d;
            let mut stepped = 0.;
            while stepped + 0.001 < d.min(8.) {
                let step = (d - stepped).min(1.);
                p[0] += dx * step;
                p[2] += dz * step;
                let Some(h) = surface(map, p) else { return false };
                p[1] = h + 0.72;
                if distance(p, goal) < 3. && (p[1] - goal[1]).abs() < 2. {
                    return true;
                }
                stepped += step;
            }
            travel += stepped;
            if travel > budget {
                return false;
            }
        }
        false
    }

    #[test]
    fn jal_crosses_the_belt_and_climbs_both_decks() {
        // Cross-map road, bluff descent, Gate 80 and Sabiya Span.
        let east = [1216., 1.3, 0.];
        for (start, goal) in [
            (east, [-1152., 0., 0.]),
            ([-536., 28.803, 224.], [592., 26., -512.]),
            (east, [0., 10., -24.]),
            ([0., 1.3, 1216.], [0., 10., 808.]),
        ] {
            assert!(reaches_pad("jal", start, goal), "{start:?} -> {goal:?}");
        }
    }

    #[test]
    fn survey_spawn_to_pad_routes() {
        let mut reached = 0;
        let mut total = 0;
        for arena in crate::maps::MAPS {
            let mut hits = 0;
            let mut plans = 0;
            for (i, spawn) in arena.spawns.iter().enumerate() {
                let y = surface(arena.id, spawn.pos).expect("missing road under a spawn");
                assert!((spawn.pos[1] - y - 1.2).abs() < 1.1, "{} {}", arena.id, spawn.id);
                for (j, pad) in arena.pads.iter().enumerate() {
                    // Keep unoptimised CI fast. Every spawn still contributes.
                    if cfg!(debug_assertions) && j != i % arena.pads.len() {
                        continue;
                    }
                    hits += usize::from(reaches_pad(arena.id, spawn.pos, pad.pos));
                    plans += 1;
                }
            }
            println!("{} {hits}/{plans} routes", arena.id);
            // Jump-only prizes and static gates legitimately prevent some
            // journeys. Catch disconnected districts and collapsed decks.
            assert!(plans > 0 && hits * 100 >= plans * 70, "{}", arena.id);
            reached += hits;
            total += plans;
        }
        println!("RIVAL_NAV {reached}/{total}");
        assert!(reached * 100 >= total * 90);
    }
}
