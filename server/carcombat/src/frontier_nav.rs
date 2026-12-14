//! Query the native build's compressed district routes. All searches at
//! runtime stay in the current 96 m sector, even on a 2.8 km crossing.
use super::{
    Field, Point,
    raster::{RISE, SIDE, word},
};

type Road = (i32, i32, usize);

fn addr(data: &[u8], i: usize) -> usize {
    u32::from_le_bytes(data[i..i + 4].try_into().unwrap()) as usize
}

pub(super) fn index(map: &str) -> Option<&'static [u8]> {
    match map {
        "jal" => Some(include_bytes!(concat!(env!("OUT_DIR"), "/jal.routes"))),
        "wafra" => Some(include_bytes!(concat!(env!("OUT_DIR"), "/wafra.routes"))),
        _ => None,
    }
}

pub(super) fn steer(
    f: &Field, data: &[u8], from: Point, goal: Point, wafra: bool,
) -> Option<Point> {
    let at = f.cell_at(from)?;
    let to = f.cell_at(goal)?;
    let start = road(f, at.0, at.1, from[1] - 0.72)?;
    let y = height(f, start);
    // Patrol arcs and storm escape points can fall inside an outcrop.
    // Keep the district route in that case by aiming for a nearby verge.
    let end = road(f, to.0, to.1, goal[1]).or_else(|| verge(f, to, goal[1]))?;
    let (a, b) = (region(f, data, start), region(f, data, end));
    // A clear line in the local neighbourhood takes priority even if
    // a border would otherwise send us towards a different crossing.
    let local = (start.0 - end.0).abs().max((start.1 - end.1).abs()) <= SIDE * 2;
    let target = if to == (end.0, end.1) {
        [goal[0], height(f, end) + 0.72, goal[2]]
    } else {
        center(f, end)
    };
    if local && f.lane(from, y, target, SIDE * 4 + 2) {
        return Some(target);
    }
    if a == b {
        return local_path(f, from, start, end);
    }
    let first = exit(f, data, a, b)?;
    let mut ahead = first;
    let mut aim = None;
    // Look beyond the first junction on open roads. Rechecking a
    // bounded segment keeps the car from cutting across walls or ramps.
    for _ in 0..3 {
        let p = center(f, ahead);
        if f.lane(from, y, p, SIDE * 6 + 3) {
            aim = Some(p);
        } else {
            // Beside a Wafra windbreak, the middle of a crossing can
            // disappear behind cover on the last cell before the border.
            // Check the next exit before doubling back. The entire lane
            // must still be clear, within the same three checks as before.
            let adjacent = |a: i32, b: i32| (a - b).abs() == 1 && a / SIDE != b / SIDE;
            if !wafra || ahead != first || !(adjacent(first.0, at.0) || adjacent(first.1, at.1)) {
                break;
            }
        }
        let next = region(f, data, ahead);
        let Some(step) = exit(f, data, next, b) else {
            break;
        };
        ahead = step;
    }
    aim.or_else(|| local_path(f, from, start, first))
}

fn region(f: &Field, data: &[u8], (x, z, l): Road) -> usize {
    let tile = ((z / 8) * (f.width / 8) + x / 8) as usize;
    let tag = word(data, 4 + 2 * tile);
    if tag & 0x8000 == 0 {
        return tag as usize;
    }
    let base = 4 + 2 * (f.width / 8).pow(2) as usize + (tag as usize & 0x7fff) * 256;
    word(data, base + 4 * ((z & 7) * 8 + (x & 7)) as usize + l * 2) as usize
}

// Binary search the source region's first-hop runs for this destination.
fn exit(f: &Field, data: &[u8], a: usize, b: usize) -> Option<Road> {
    if a == b {
        return None;
    }
    let i = addr(data, 0) + 4 * a;
    let start = addr(data, i);
    let mut lo = 0;
    let mut hi = (addr(data, i + 4) - start) / 5;
    while lo < hi {
        let mid = (lo + hi) / 2;
        if (word(data, start + mid * 5) as usize) < b {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    let k = start + lo * 5 + 2;
    let flat = word(data, k) as usize | ((data[k + 2] as usize) << 16);
    let (p, w) = (flat as i32 / 2, f.width);
    (flat != 0).then_some((p % w, p / w, flat & 1))
}

fn road(f: &Field, x: i32, z: i32, y: f32) -> Option<Road> {
    let [low, high] = f.layers(x, z);
    let layer = usize::from(high != 0 && y > (f.metres(low) + f.metres(high)) * 0.5);
    (low != 0).then_some((x, z, layer))
}

// Up to 8 cells in each direction. Visit each perimeter once and
// prefer the nearest centre on the first available ring.
fn verge(f: &Field, (x, z): (i32, i32), y: f32) -> Option<Road> {
    for r in 1..=8 {
        if let Some(p) = (-r..r)
            .flat_map(|i| [(i, -r), (r, i), (-i, r), (-r, -i)])
            .filter_map(|(dx, dz)| road(f, x + dx, z + dz, y))
            .min_by_key(|&(u, v, _)| (u - x).pow(2) + (v - z).pow(2))
        {
            return Some(p);
        }
    }
    None
}

fn height(f: &Field, (x, z, l): Road) -> f32 {
    f.metres(f.layers(x, z)[l])
}

fn center(f: &Field, p: Road) -> Point {
    [
        (p.0 - f.width / 2) as f32 * f.cell,
        height(f, p) + 0.72,
        (p.1 - f.width / 2) as f32 * f.cell,
    ]
}

// Search through both layers of the current sector to the target cell
// or the first outside portal. The fixed arrays bound WASM work and memory.
fn local_path(f: &Field, from: Point, start: Road, end: Road) -> Option<Point> {
    const N: usize = (SIDE * SIDE * 2) as usize;
    let (ox, oz) = (start.0 / SIDE * SIDE, start.1 / SIDE * SIDE);
    let key = |(x, z, l): Road| ((z - oz) * SIDE + (x - ox)) as usize * 2 + l;
    let decode = |k: usize| (ox + k as i32 / 2 % SIDE, oz + k as i32 / 2 / SIDE, k & 1);
    let mut parent = [u16::MAX; N];
    let mut queue = [0u16; N];
    let root = key(start);
    parent[root] = root as u16;
    queue[0] = root as u16;
    let mut count = 1;
    let mut cursor = 0;
    while cursor < count {
        let u = queue[cursor];
        cursor += 1;
        let p = decode(u as usize);
        let y = height(f, p);
        let (x, z, _) = p;
        for (i, j) in [(x - 1, z), (x + 1, z), (x, z - 1), (x, z + 1)] {
            let Some(v) = road(f, i, j, y) else { continue };
            if (height(f, v) - y).abs() > RISE {
                continue;
            }
            if v == end {
                let mut back = u as usize;
                while back != root {
                    let aim = center(f, decode(back));
                    if f.lane(from, height(f, start), aim, SIDE * 2 + 1) {
                        return Some(aim);
                    }
                    back = parent[back] as usize;
                }
                // At an off-centre, obstructed approach to an adjacent
                // cell, line up in this cell first.
                return Some(center(f, start));
            }
            if !(ox..ox + SIDE).contains(&i) || !(oz..oz + SIDE).contains(&j) {
                continue;
            }
            let k = key(v);
            if parent[k] == u16::MAX {
                parent[k] = u;
                queue[count] = k as u16;
                count += 1;
            }
        }
    }
    None
}
