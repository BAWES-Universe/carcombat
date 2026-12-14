//! Native compiler for the long-distance navigation index. Frontier maps
//! contain hundreds of thousands of road cells. Split the survey into local
//! connected regions and precompute one legal exit towards each other region.
//! The WASM reads only the few runs it needs. No global search during a match.
#[path = "src/nav_field.rs"]
mod raster;
use raster::{Field, RISE, SIDE};
use std::{
    collections::{BTreeMap, VecDeque},
    env, fs,
    path::PathBuf,
};

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-changed=src/nav_field.rs");
    for (map, data) in [
        ("jal", &include_bytes!("src/nav/jal.nav")[..]),
        ("wafra", &include_bytes!("src/nav/wafra.nav")[..]),
    ] {
        println!("cargo:rerun-if-changed=src/nav/{map}.nav");
        let output = PathBuf::from(env::var_os("OUT_DIR").unwrap()).join(format!("{map}.routes"));
        let index = compile(Field::read(data));
        fs::write(output, index).unwrap();
    }
}

fn compile(f: Field) -> Vec<u8> {
    assert_eq!(f.cell, 4.);
    let width = f.width as usize;
    let pos = |i: usize| ((i / 2 % width) as i32, (i / 2 / width) as i32);
    let index = |x: i32, z: i32, layer: usize| 2 * (z as usize * width + x as usize) + layer;
    let mut ids = vec![0u16; 2 * width * width];
    let mut centers = vec![(0, 0)];
    let mut stack = Vec::new();
    let mut boundaries = BTreeMap::<(u16, u16), Vec<usize>>::new();
    // Flood each sector independently, including overlapping roads.
    for start in 0..ids.len() {
        let (x, z) = pos(start);
        if ids[start] != 0 || f.layers(x, z)[start % 2] == 0 {
            continue;
        }
        let id = u16::try_from(centers.len()).unwrap();
        ids[start] = id;
        stack.push(start);
        let (mut cx, mut cz, mut n) = (0, 0, 0);
        while let Some(i) = stack.pop() {
            let (x, z) = pos(i);
            cx += x;
            cz += z;
            n += 1;
            let y = f.metres(f.layers(x, z)[i % 2]);
            for (u, v) in [(x - 1, z), (x + 1, z), (x, z - 1), (x, z + 1)] {
                for (layer, h) in f.layers(u, v).into_iter().enumerate() {
                    if h == 0 || (f.metres(h) - y).abs() > RISE {
                        continue;
                    }
                    let j = index(u, v, layer);
                    if ids[j] != 0 {
                        if ids[j] != id {
                            boundaries.entry((id, ids[j])).or_default().push(j);
                            boundaries.entry((ids[j], id)).or_default().push(i);
                        }
                    } else if x / SIDE == u / SIDE && z / SIDE == v / SIDE {
                        ids[j] = id;
                        stack.push(j);
                    }
                }
            }
        }
        centers.push((cx / n, cz / n));
    }
    // Select the centre of the widest connected crossing. Narrow alleys
    // are still represented when they are the only route between regions.
    let n = centers.len();
    let mut graph = vec![Vec::new(); n];
    for ((a, b), mut cells) in boundaries {
        cells.sort_unstable();
        let mut best = (0, 0);
        let mut first = 0;
        for (k, &i) in cells.iter().enumerate() {
            if k > 0 {
                let (x, z) = pos(i);
                let (u, v) = pos(cells[k - 1]);
                if (u - x).abs() + (v - z).abs() != 1 {
                    first = k;
                }
            }
            if k + 1 - first > best.0 {
                best = (k + 1 - first, cells[(first + k) / 2]);
            }
        }
        graph[a as usize].push((b as usize, best.1));
    }
    // Unit-cost region crossings guarantee monotonic progress. When
    // several shortest paths exist, head towards the target's centroid.
    let mut hops = vec![vec![0u32; n]; n];
    for dest in 1..n {
        let mut depth = vec![usize::MAX; n];
        let mut q = VecDeque::from([dest]);
        depth[dest] = 0;
        while let Some(at) = q.pop_front() {
            for &(next, _) in &graph[at] {
                if depth[next] == usize::MAX {
                    depth[next] = depth[at] + 1;
                    q.push_back(next);
                }
            }
        }
        let (gx, gz) = centers[dest];
        for source in 1..n {
            if depth[source] == usize::MAX || source == dest {
                continue;
            }
            let &(_, cell) = graph[source]
                .iter()
                .filter(|&&(id, _)| depth[id] < depth[source])
                .min_by_key(|&&(_, i)| {
                    let (x, z) = pos(i);
                    (gx - x).pow(2) + (gz - z).pow(2)
                })
                .unwrap();
            hops[source][dest] = cell as u32;
        }
    }

    // Tile directory with 2-byte entries. Only multi-region tiles need a
    // detailed lookup. Empty cells are rejected by the underlying survey.
    let tiles = width / 8;
    let mut out = vec![0u8; 4 + tiles * tiles * 2];
    let mut detail = 0u16;
    for tz in 0..tiles {
        for tx in 0..tiles {
            let mut tile = [0u16; 128];
            for (j, id) in tile.iter_mut().enumerate() {
                *id = ids[index((tx * 8 + j / 2 % 8) as i32, (tz * 8 + j / 16) as i32, j % 2)];
            }
            let first = *tile.iter().max().unwrap();
            let tag = if tile.iter().all(|&id| id == 0 || id == first) {
                first
            } else {
                for id in tile {
                    out.extend(id.to_le_bytes());
                }
                detail += 1;
                0x8000 | (detail - 1)
            };
            let i = 4 + 2 * (tz * tiles + tx);
            out[i..i + 2].copy_from_slice(&tag.to_le_bytes());
        }
    }
    assert!(n < 0x8000 && detail < 0x8000 && ids.len() < 1 << 24);
    // Consecutive destinations usually share an exit. Each run stores
    // an inclusive end region and a 24-bit destination cell in the next sector.
    let rows = out.len();
    out[0..4].copy_from_slice(&(rows as u32).to_le_bytes());
    out.resize(rows + 4 * (n + 1), 0);
    for (i, row) in hops.into_iter().enumerate() {
        let start = out.len();
        out[rows + i * 4..rows + i * 4 + 4].copy_from_slice(&(start as u32).to_le_bytes());
        for j in 1..n {
            if j + 1 == n || row[j] != row[j + 1] {
                out.extend((j as u16).to_le_bytes());
                out.extend(&row[j].to_le_bytes()[..3]);
            }
        }
    }
    let end = out.len() as u32;
    out[rows + n * 4..rows + n * 4 + 4].copy_from_slice(&end.to_le_bytes());
    out
}
