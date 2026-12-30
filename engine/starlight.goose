// Starlight C host entry point (compiled with --standalone --header).
// Exposes the Goose engine cleanly to Android JNI and engine/host_smoke.c.

import std;
import math;
import mc_protocol;
import world;

fn main() {
    sl_generate_world(12111);
}

export fn sl_init_world(seed: i64) {
    sl_generate_world(seed);
}

export fn sl_engine_version() -> const u8[:] {
    ENGINE_VERSION
}

export fn sl_target_mc_version() -> const u8[:] {
    MC_TARGET_VERSION
}

export fn sl_protocol_version() -> i32 {
    MC_PROTOCOL_VERSION
}

export fn sl_data_version() -> i32 {
    MC_DATA_VERSION
}

export fn sl_world_size_x() -> i32 { WORLD_X as! i32 }
export fn sl_world_size_y() -> i32 { WORLD_Y as! i32 }
export fn sl_world_size_z() -> i32 { WORLD_Z as! i32 }

export fn sl_tick(dt: f32) {
    sl_step_sim(dt);
}

export fn sl_set_input(forward: f32, strafe: f32, sprint: i32, jump: i32) {
    g_in_fwd = clamp(forward, -1.0, 1.0);
    g_in_strafe = clamp(strafe, -1.0, 1.0);
    g_in_sprint = sprint != 0;
    g_in_jump = jump != 0;
}

export fn sl_add_look(dyaw: f32, dpitch: f32) {
    g_yaw += dyaw;
    g_pitch = clamp(g_pitch + dpitch, -1.52, 1.52);
    sl_update_target();
}

export fn sl_select_slot(slot: i32) {
    if slot >= 0 && slot < (HOTBAR_SLOTS as! i32) {
        g_slot = slot;
    }
}

export fn sl_get_selected_slot() -> i32 { g_slot }

export fn sl_get_slot_block(slot: i32) -> i32 {
    if slot < 0 || slot >= (HOTBAR_SLOTS as! i32) { return 0; }
    HOTBAR_BLOCKS[slot] as i32
}

export fn sl_get_block_at(x: i32, y: i32, z: i32) -> i32 {
    sl_block(x as i64, y as i64, z as i64) as i32
}

export fn sl_set_block_at(x: i32, y: i32, z: i32, id: i32) {
    world_set_block(x, y, z, id);
}

export fn sl_break_block() -> i32 {
    world_break_target()
}

export fn sl_place_block() -> i32 {
    world_place_target()
}

export fn sl_player_x() -> f32 { g_px }
export fn sl_player_y() -> f32 { g_py }
export fn sl_player_z() -> f32 { g_pz }
export fn sl_player_yaw() -> f32 { g_yaw }
export fn sl_player_pitch() -> f32 { g_pitch }
export fn sl_player_grounded() -> i32 { if g_grounded { 1 } else { 0 } }

export fn sl_target_valid() -> i32 { if g_target.hit { 1 } else { 0 } }
export fn sl_target_x() -> i32 { g_target.bx }
export fn sl_target_y() -> i32 { g_target.by }
export fn sl_target_z() -> i32 { g_target.bz }

export fn sl_mesh_dirty() -> i32 { if g_dirty { 1 } else { 0 } }

export fn sl_rebuild_mesh() -> i32 {
    sl_build_mesh()
}

export fn sl_copy_mesh(dst: f32[:]) -> i64 {
    let total = g_quads * FLOATS_PER_QUAD;
    var n = total;
    if dst.len < n { n = dst.len; }
    for i in 0..n {
        dst[i] = g_mesh[i];
    }
    n
}

export fn sl_day_light() -> f32 {
    let angle: f32 = g_day_time / DAY_LENGTH * TAU;
    clamp(sin(angle) * 3.0 + 0.45, 0.25, 1.0)
}

export fn sl_varint_roundtrip_test(value: i32) -> i32 {
    if mc_varint_roundtrip(value) { 1 } else { 0 }
}
