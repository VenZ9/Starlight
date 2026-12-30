// Starlight voxel world simulation, flat inline chunk grid, terrain generator,
// face-culled quad mesher, AABB collision, and raycast.
// Pure Goose module (no `main` or `export fn`) so both `starlight.goose` and
// `starlight_test.goose` can import it cleanly.

import std;
import math;

let ENGINE_VERSION: const u8[:] = "0.1.0-goose";

let WORLD_X: i64 = 64;
let WORLD_Y: i64 = 48;
let WORLD_Z: i64 = 64;
let WORLD_VOL: i64 = WORLD_X * WORLD_Y * WORLD_Z; // 196,608 blocks
let SEA_LEVEL: i64 = 16;

let HOTBAR_SLOTS: i64 = 8;

// Interleaved vertex format: x, y, z, u, v, r, g, b (8 f32 per vertex, 4 verts per quad).
let FLOATS_PER_VERT: i64 = 8;
let VERTS_PER_QUAD: i64 = 4;
let FLOATS_PER_QUAD: i64 = FLOATS_PER_VERT * VERTS_PER_QUAD;
let MAX_QUADS: i64 = 49152; // ~6 MB static BSS

let BLOCK_AIR:     u8 = 0;
let BLOCK_GRASS:   u8 = 1;
let BLOCK_DIRT:    u8 = 2;
let BLOCK_STONE:   u8 = 3;
let BLOCK_SAND:    u8 = 4;
let BLOCK_LOG:     u8 = 5;
let BLOCK_LEAVES:  u8 = 6;
let BLOCK_PLANKS:  u8 = 7;
let BLOCK_COBBLE:  u8 = 8;
let BLOCK_WATER:   u8 = 9;
let BLOCK_BEDROCK: u8 = 10;
let BLOCK_LAMP:    u8 = 11;
let BLOCK_COAL:    u8 = 12;

let HOTBAR_BLOCKS: u8[HOTBAR_SLOTS] = [
    BLOCK_GRASS, BLOCK_DIRT, BLOCK_STONE, BLOCK_COBBLE,
    BLOCK_PLANKS, BLOCK_LOG, BLOCK_SAND, BLOCK_LAMP,
];

let PLAYER_HALF_W: f32 = 0.30;
let PLAYER_HEIGHT: f32 = 1.80;
let PLAYER_EYE_H:  f32 = 1.62;
let GRAVITY:       f32 = 24.0;
let JUMP_VEL:      f32 = 8.4;
let WALK_SPEED:    f32 = 4.5;
let SPRINT_MULT:   f32 = 1.55;
let REACH_DIST:    f32 = 6.0;
let DAY_LENGTH:    f32 = 600.0;

struct BlockColor {
    r: f32,
    g: f32,
    b: f32,
}

struct HitResult {
    hit: bool,
    bx:  i32,
    by:  i32,
    bz:  i32,
    px:  i32,
    py:  i32,
    pz:  i32,
}

var g_blocks: u8[WORLD_VOL];
var g_mesh:   f32[MAX_QUADS * FLOATS_PER_QUAD];
var g_quads:  i64 = 0;
var g_dirty:  bool = true;
var g_seed:   u32 = 12111;

var g_px:       f32 = 32.5;
var g_py:       f32 = 28.0;
var g_pz:       f32 = 32.5;
var g_vy:       f32 = 0.0;
var g_yaw:      f32 = 0.0;
var g_pitch:    f32 = -0.15;
var g_grounded: bool = false;

var g_in_fwd:    f32 = 0.0;
var g_in_strafe: f32 = 0.0;
var g_in_sprint: bool = false;
var g_in_jump:   bool = false;

var g_slot:     i32 = 0;
var g_day_time: f32 = 120.0;

var g_target: HitResult = HitResult { hit: false, bx: 0, by: 0, bz: 0, px: 0, py: 0, pz: 0 };

fn sl_hash_u32(x: i64, y: i64, z: i64, seed: u32) -> u32 {
    var h: u32 = seed ^ ((x as! u32) * 374761393) ^ ((y as! u32) * 668265263) ^ ((z as! u32) * 2147483647);
    h = (h ^ (h >> 13)) * 1274126177;
    h ^ (h >> 16)
}

fn sl_noise2d(x: i64, z: i64, seed: u32) -> f32 {
    (sl_hash_u32(x, 0, z, seed) & 0xFFFF) as f32 / 65535.0
}

fn sl_smooth_noise(x: f32, z: f32, seed: u32) -> f32 {
    let xi = floor(x) as i64;
    let zi = floor(z) as i64;
    let fx = x - (xi as f32);
    let fz = z - (zi as f32);
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sz = fz * fz * (3.0 - 2.0 * fz);
    let n00 = sl_noise2d(xi, zi, seed);
    let n10 = sl_noise2d(xi + 1, zi, seed);
    let n01 = sl_noise2d(xi, zi + 1, seed);
    let n11 = sl_noise2d(xi + 1, zi + 1, seed);
    let nx0 = n00 + (n10 - n00) * sx;
    let nx1 = n01 + (n11 - n01) * sx;
    nx0 + (nx1 - nx0) * sz
}

fn sl_fbm2d(x: f32, z: f32, seed: u32) -> f32 {
    var sum: f32 = 0.0;
    sum += sl_smooth_noise(x * 0.045, z * 0.045, seed) * 0.60;
    sum += sl_smooth_noise(x * 0.095, z * 0.095, seed + 101) * 0.28;
    sum += sl_smooth_noise(x * 0.19, z * 0.19, seed + 211) * 0.12;
    sum
}

fn sl_in_bounds(x: i64, y: i64, z: i64) -> bool {
    x >= 0 && x < WORLD_X && y >= 0 && y < WORLD_Y && z >= 0 && z < WORLD_Z
}

fn sl_idx(x: i64, y: i64, z: i64) -> i64 {
    (y * WORLD_Z + z) * WORLD_X + x
}

fn sl_block(x: i64, y: i64, z: i64) -> u8 {
    if !sl_in_bounds(x, y, z) {
        return BLOCK_AIR;
    }
    g_blocks[sl_idx(x, y, z)]
}

fn sl_set(x: i64, y: i64, z: i64, b: u8) {
    if sl_in_bounds(x, y, z) {
        g_blocks[sl_idx(x, y, z)] = b;
    }
}

fn sl_is_solid(b: u8) -> bool {
    b != BLOCK_AIR && b != BLOCK_WATER
}

fn sl_is_opaque(b: u8) -> bool {
    b != BLOCK_AIR && b != BLOCK_WATER
}

fn sl_surface_height(x: i64, z: i64, seed: u32) -> i64 {
    let n = sl_fbm2d(x as f32, z as f32, seed);
    let h = 11 + (n * 17.0) as i64;
    if h < 4 { return 4; }
    if h > WORLD_Y - 10 { return WORLD_Y - 10; }
    h
}

fn sl_place_tree(x: i64, base_y: i64, z: i64, seed: u32) {
    let trunk_h = 4 + ((sl_hash_u32(x, base_y, z, seed + 77) % 2) as i64);
    if base_y + trunk_h + 2 >= WORLD_Y { return; }
    for dy in 0..trunk_h {
        sl_set(x, base_y + dy, z, BLOCK_LOG);
    }
    let top = base_y + trunk_h;
    for dy in -2..2 {
        let radius: i64 = if dy >= 1 { 1 } else { 2 };
        for dz in -radius..(radius + 1) {
            for dx in -radius..(radius + 1) {
                let man = abs(dx) + abs(dz);
                if radius == 2 && man >= 4 { continue; }
                let lx = x + dx;
                let ly = top + dy;
                let lz = z + dz;
                if sl_in_bounds(lx, ly, lz) && sl_block(lx, ly, lz) == BLOCK_AIR {
                    sl_set(lx, ly, lz, BLOCK_LEAVES);
                }
            }
        }
    }
    if sl_in_bounds(x, top + 1, z) {
        sl_set(x, top + 1, z, BLOCK_LEAVES);
    }
}

fn sl_generate_world(seed: i64) {
    g_seed = seed as! u32;
    for i in WORLD_VOL {
        g_blocks[i] = BLOCK_AIR;
    }

    for z in 0..WORLD_Z {
        for x in 0..WORLD_X {
            let h = sl_surface_height(x, z, g_seed);
            for y in 0..WORLD_Y {
                if y == 0 {
                    sl_set(x, y, z, BLOCK_BEDROCK);
                } else if y < h - 3 {
                    let ore = sl_hash_u32(x, y, z, g_seed + 307) % 100;
                    if y < h - 5 && ore < 4 {
                        sl_set(x, y, z, BLOCK_COAL);
                    } else {
                        sl_set(x, y, z, BLOCK_STONE);
                    }
                } else if y < h {
                    if h <= SEA_LEVEL + 1 {
                        sl_set(x, y, z, BLOCK_SAND);
                    } else {
                        sl_set(x, y, z, BLOCK_DIRT);
                    }
                } else if y == h {
                    if h <= SEA_LEVEL + 1 {
                        sl_set(x, y, z, BLOCK_SAND);
                    } else {
                        sl_set(x, y, z, BLOCK_GRASS);
                    }
                } else if y <= SEA_LEVEL {
                    sl_set(x, y, z, BLOCK_WATER);
                }
            }
        }
    }

    for z in 4..(WORLD_Z - 4) {
        for x in 4..(WORLD_X - 4) {
            let h = sl_surface_height(x, z, g_seed);
            if h > SEA_LEVEL + 1 {
                let roll = sl_hash_u32(x, h, z, g_seed + 911) % 115;
                if roll == 0 && (x % 3 == 0) && (z % 3 == 0) {
                    sl_place_tree(x, h + 1, z, g_seed);
                }
            }
        }
    }

    let sx = WORLD_X / 2;
    let sz = WORLD_Z / 2;
    let sy = sl_surface_height(sx, sz, g_seed);
    if sy + 3 < WORLD_Y {
        sl_set(sx + 2, sy + 1, sz - 4, BLOCK_PLANKS);
        sl_set(sx + 2, sy + 2, sz - 4, BLOCK_LAMP);
    }

    g_px = (sx as f32) + 0.5;
    g_pz = (sz as f32) + 0.5;
    g_py = (sy as f32) + 2.2;
    g_vy = 0.0;
    g_yaw = 0.0;
    g_pitch = -0.18;
    g_grounded = false;
    g_in_fwd = 0.0;
    g_in_strafe = 0.0;
    g_in_sprint = false;
    g_in_jump = false;
    g_slot = 0;
    g_dirty = true;
    sl_update_target();
}

fn sl_face_color(b: u8, face: i64) -> BlockColor {
    if b == BLOCK_GRASS {
        if face == 0 { return BlockColor { r: 0.36, g: 0.72, b: 0.25 }; }
        if face == 1 { return BlockColor { r: 0.51, g: 0.35, b: 0.21 }; }
        return BlockColor { r: 0.45, g: 0.46, b: 0.24 };
    }
    if b == BLOCK_DIRT { return BlockColor { r: 0.53, g: 0.36, b: 0.22 }; }
    if b == BLOCK_STONE { return BlockColor { r: 0.54, g: 0.56, b: 0.58 }; }
    if b == BLOCK_COBBLE { return BlockColor { r: 0.46, g: 0.47, b: 0.49 }; }
    if b == BLOCK_SAND { return BlockColor { r: 0.85, g: 0.80, b: 0.58 }; }
    if b == BLOCK_LOG {
        if face == 0 || face == 1 { return BlockColor { r: 0.63, g: 0.50, b: 0.32 }; }
        return BlockColor { r: 0.40, g: 0.28, b: 0.16 };
    }
    if b == BLOCK_LEAVES { return BlockColor { r: 0.24, g: 0.56, b: 0.22 }; }
    if b == BLOCK_PLANKS { return BlockColor { r: 0.70, g: 0.55, b: 0.33 }; }
    if b == BLOCK_WATER { return BlockColor { r: 0.19, g: 0.45, b: 0.82 }; }
    if b == BLOCK_BEDROCK { return BlockColor { r: 0.22, g: 0.22, b: 0.25 }; }
    if b == BLOCK_LAMP { return BlockColor { r: 0.98, g: 0.89, b: 0.52 }; }
    if b == BLOCK_COAL { return BlockColor { r: 0.30, g: 0.31, b: 0.34 }; }
    BlockColor { r: 0.90, g: 0.25, b: 0.85 }
}

fn sl_face_shade(b: u8, face: i64) -> f32 {
    if b == BLOCK_LAMP { return 1.05; }
    if face == 0 { return 1.00; }
    if face == 1 { return 0.52; }
    if face == 2 || face == 3 { return 0.82; }
    0.72
}

fn sl_sky_ao(x: i64, y: i64, z: i64, nx: i64, ny: i64, nz: i64) -> f32 {
    var occ: i64 = 0;
    if sl_is_opaque(sl_block(x + nx + 1, y + ny, z + nz)) { occ += 1; }
    if sl_is_opaque(sl_block(x + nx - 1, y + ny, z + nz)) { occ += 1; }
    if sl_is_opaque(sl_block(x + nx, y + ny, z + nz + 1)) { occ += 1; }
    if sl_is_opaque(sl_block(x + nx, y + ny, z + nz - 1)) { occ += 1; }
    1.0 - (occ as f32) * 0.08
}

fn sl_push_vert(
    idx: i64,
    x: f32, y: f32, z: f32,
    u: f32, v: f32,
    r: f32, g: f32, b: f32
) {
    g_mesh[idx] = x;
    g_mesh[idx + 1] = y;
    g_mesh[idx + 2] = z;
    g_mesh[idx + 3] = u;
    g_mesh[idx + 4] = v;
    g_mesh[idx + 5] = r;
    g_mesh[idx + 6] = g;
    g_mesh[idx + 7] = b;
}

fn sl_emit_face(x: i64, y: i64, z: i64, b: u8, face: i64, nx: i64, ny: i64, nz: i64) {
    if g_quads >= MAX_QUADS { return; }
    let col = sl_face_color(b, face);
    var shade = sl_face_shade(b, face);
    if b != BLOCK_LAMP {
        shade *= sl_sky_ao(x, y, z, nx, ny, nz);
    }
    let cr = clamp(col.r * shade, 0.0, 1.0);
    let cg = clamp(col.g * shade, 0.0, 1.0);
    let cb = clamp(col.b * shade, 0.0, 1.0);

    let x0 = x as f32;
    let y0 = y as f32;
    let z0 = z as f32;
    let x1 = x0 + 1.0;
    let y1 = y0 + 1.0;
    let z1 = z0 + 1.0;
    let base = g_quads * FLOATS_PER_QUAD;

    if face == 0 {
        let ty: f32 = if b == BLOCK_WATER { y0 + 0.88 } else { y1 };
        sl_push_vert(base, x0, ty, z1, 0.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 8, x1, ty, z1, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 16, x1, ty, z0, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 24, x0, ty, z0, 0.0, 0.0, cr, cg, cb);
    } else if face == 1 {
        sl_push_vert(base, x0, y0, z0, 0.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 8, x1, y0, z0, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 16, x1, y0, z1, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 24, x0, y0, z1, 0.0, 1.0, cr, cg, cb);
    } else if face == 2 {
        sl_push_vert(base, x1, y0, z1, 0.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 8, x1, y0, z0, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 16, x1, y1, z0, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 24, x1, y1, z1, 0.0, 1.0, cr, cg, cb);
    } else if face == 3 {
        sl_push_vert(base, x0, y0, z0, 0.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 8, x0, y0, z1, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 16, x0, y1, z1, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 24, x0, y1, z0, 0.0, 1.0, cr, cg, cb);
    } else if face == 4 {
        sl_push_vert(base, x0, y0, z1, 0.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 8, x1, y0, z1, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 16, x1, y1, z1, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 24, x0, y1, z1, 0.0, 1.0, cr, cg, cb);
    } else {
        sl_push_vert(base, x1, y0, z0, 0.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 8, x0, y0, z0, 1.0, 0.0, cr, cg, cb);
        sl_push_vert(base + 16, x0, y1, z0, 1.0, 1.0, cr, cg, cb);
        sl_push_vert(base + 24, x1, y1, z0, 0.0, 1.0, cr, cg, cb);
    }
    g_quads += 1;
}

fn sl_should_show_face(b: u8, nb: u8) -> bool {
    if b == BLOCK_WATER {
        return nb == BLOCK_AIR;
    }
    !sl_is_opaque(nb)
}

fn sl_build_mesh() -> i32 {
    g_quads = 0;
    for y in 0..WORLD_Y {
        for z in 0..WORLD_Z {
            for x in 0..WORLD_X {
                let b = g_blocks[sl_idx(x, y, z)];
                if b == BLOCK_AIR { continue; }
                if sl_should_show_face(b, sl_block(x, y + 1, z)) { sl_emit_face(x, y, z, b, 0, 0, 1, 0); }
                if sl_should_show_face(b, sl_block(x, y - 1, z)) { sl_emit_face(x, y, z, b, 1, 0, -1, 0); }
                if sl_should_show_face(b, sl_block(x + 1, y, z)) { sl_emit_face(x, y, z, b, 2, 1, 0, 0); }
                if sl_should_show_face(b, sl_block(x - 1, y, z)) { sl_emit_face(x, y, z, b, 3, -1, 0, 0); }
                if sl_should_show_face(b, sl_block(x, y, z + 1)) { sl_emit_face(x, y, z, b, 4, 0, 0, 1); }
                if sl_should_show_face(b, sl_block(x, y, z - 1)) { sl_emit_face(x, y, z, b, 5, 0, 0, -1); }
            }
        }
    }
    g_dirty = false;
    g_quads as! i32
}

fn sl_box_collides(px: f32, py: f32, pz: f32) -> bool {
    let min_x = floor(px - PLAYER_HALF_W) as i64;
    let max_x = floor(px + PLAYER_HALF_W) as i64;
    let min_y = floor(py) as i64;
    let max_y = floor(py + PLAYER_HEIGHT) as i64;
    let min_z = floor(pz - PLAYER_HALF_W) as i64;
    let max_z = floor(pz + PLAYER_HALF_W) as i64;

    for y in min_y..(max_y + 1) {
        for z in min_z..(max_z + 1) {
            for x in min_x..(max_x + 1) {
                if sl_is_solid(sl_block(x, y, z)) {
                    return true;
                }
            }
        }
    }
    false
}

fn sl_raycast(ox: f32, oy: f32, oz: f32, dx: f32, dy: f32, dz: f32, max_dist: f32) -> HitResult {
    var bx = floor(ox) as i32;
    var by = floor(oy) as i32;
    var bz = floor(oz) as i32;
    var prev_x = bx;
    var prev_y = by;
    var prev_z = bz;

    let steps: i32 = 96;
    let step_len = max_dist / (steps as f32);
    for i in 1..(steps + 1) {
        let t = (i as f32) * step_len;
        let nx = floor(ox + dx * t) as i32;
        let ny = floor(oy + dy * t) as i32;
        let nz = floor(oz + dz * t) as i32;
        if nx != bx || ny != by || nz != bz {
            prev_x = bx;
            prev_y = by;
            prev_z = bz;
            bx = nx;
            by = ny;
            bz = nz;
            let b = sl_block(bx as i64, by as i64, bz as i64);
            if sl_is_solid(b) {
                return HitResult {
                    hit: true,
                    bx: bx,
                    by: by,
                    bz: bz,
                    px: prev_x,
                    py: prev_y,
                    pz: prev_z,
                };
            }
        }
    }
    HitResult { hit: false, bx: 0, by: 0, bz: 0, px: 0, py: 0, pz: 0 }
}

fn sl_update_target() {
    let cp = cos(g_pitch);
    let dx = sin(g_yaw) * cp;
    let dy = sin(g_pitch);
    let dz = -cos(g_yaw) * cp;
    g_target = sl_raycast(g_px, g_py + PLAYER_EYE_H, g_pz, dx, dy, dz, REACH_DIST);
}

fn sl_step_sim(dt_raw: f32) {
    let dt = clamp(dt_raw, 0.0, 0.05);
    g_day_time = (g_day_time + dt) % DAY_LENGTH;

    let fwd_x = sin(g_yaw);
    let fwd_z = -cos(g_yaw);
    let right_x = cos(g_yaw);
    let right_z = sin(g_yaw);

    var mx = fwd_x * g_in_fwd + right_x * g_in_strafe;
    var mz = fwd_z * g_in_fwd + right_z * g_in_strafe;
    let mlen = sqrt(mx * mx + mz * mz);
    if mlen > 1.0 {
        mx /= mlen;
        mz /= mlen;
    }

    var speed = WALK_SPEED;
    if g_in_sprint { speed *= SPRINT_MULT; }
    let dx = mx * speed * dt;
    let dz = mz * speed * dt;

    let next_x = clamp(g_px + dx, 1.0, (WORLD_X as f32) - 1.0);
    if !sl_box_collides(next_x, g_py, g_pz) { g_px = next_x; }

    let next_z = clamp(g_pz + dz, 1.0, (WORLD_Z as f32) - 1.0);
    if !sl_box_collides(g_px, g_py, next_z) { g_pz = next_z; }

    let in_water = sl_block(floor(g_px) as i64, floor(g_py + 0.5) as i64, floor(g_pz) as i64) == BLOCK_WATER;
    if in_water {
        g_vy = clamp(g_vy - GRAVITY * 0.25 * dt, -3.5, 4.0);
        if g_in_jump { g_vy = 3.2; }
        g_grounded = false;
    } else {
        if g_in_jump && g_grounded {
            g_vy = JUMP_VEL;
            g_grounded = false;
        }
        g_vy -= GRAVITY * dt;
        if g_vy < -32.0 { g_vy = -32.0; }
    }

    let next_y = g_py + g_vy * dt;
    if !sl_box_collides(g_px, next_y, g_pz) {
        g_py = next_y;
        g_grounded = false;
    } else {
        if g_vy < 0.0 { g_grounded = true; }
        g_vy = 0.0;
    }

    if g_py < 1.0 {
        g_py = (WORLD_Y as f32) - 4.0;
        g_vy = 0.0;
    }

    sl_update_target();
}

fn sl_overlaps_player(bx: i32, by: i32, bz: i32) -> bool {
    let x0 = bx as f32;
    let y0 = by as f32;
    let z0 = bz as f32;
    g_px + PLAYER_HALF_W > x0 && g_px - PLAYER_HALF_W < x0 + 1.0 &&
    g_py + PLAYER_HEIGHT > y0 && g_py < y0 + 1.0 &&
    g_pz + PLAYER_HALF_W > z0 && g_pz - PLAYER_HALF_W < z0 + 1.0
}

fn world_set_block(x: i32, y: i32, z: i32, id: i32) {
    if id >= 0 && id <= 12 {
        sl_set(x as i64, y as i64, z as i64, id as! u8);
        g_dirty = true;
    }
}

fn world_break_target() -> i32 {
    sl_update_target();
    if !g_target.hit { return 0; }
    let cur = sl_block(g_target.bx as i64, g_target.by as i64, g_target.bz as i64);
    if cur == BLOCK_BEDROCK || cur == BLOCK_AIR { return 0; }
    sl_set(g_target.bx as i64, g_target.by as i64, g_target.bz as i64, BLOCK_AIR);
    g_dirty = true;
    sl_update_target();
    1
}

fn world_place_target() -> i32 {
    sl_update_target();
    if !g_target.hit { return 0; }
    let px = g_target.px;
    let py = g_target.py;
    let pz = g_target.pz;
    if !sl_in_bounds(px as i64, py as i64, pz as i64) { return 0; }
    if sl_overlaps_player(px, py, pz) { return 0; }
    let existing = sl_block(px as i64, py as i64, pz as i64);
    if sl_is_solid(existing) { return 0; }
    let mat = HOTBAR_BLOCKS[g_slot];
    sl_set(px as i64, py as i64, pz as i64, mat);
    g_dirty = true;
    sl_update_target();
    1
}
