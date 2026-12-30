// Headless self-test suite for Starlight's Goose engine and MC 1.21.11 codecs.
// Run with: goose run engine/starlight_test.goose

import std;
import os;
import mc_protocol;
import world;

fn expect(cond: bool, msg: const u8[:]) {
    if !cond {
        print("FAIL: ", msg);
        exit(1);
    }
}

fn test_protocol() {
    expect(MC_PROTOCOL_VERSION == 774, "MC 1.21.11 protocol version should be 774");
    expect(MC_DATA_VERSION == 4671, "MC 1.21.11 data version should be 4671");

    let cases: i32[8] = [0, 1, 127, 128, 255, 25565, 2147483647, -1];
    for i in cases.len {
        let v = cases[i];
        expect(mc_varint_roundtrip(v), "VarInt round-trip failed");
    }

    var b1: u8[>..] = [];
    mc_write_varint(b1, 127);
    expect(b1.len == 1, "127 must encode to 1 byte");

    var b2: u8[>..] = [];
    mc_write_varint(b2, 128);
    expect(b2.len == 2, "128 must encode to 2 bytes");

    var b5: u8[>..] = [];
    mc_write_varint(b5, -1);
    expect(b5.len == 5, "-1 must encode to 5 bytes");

    let trunc: u8[1] = [0x80];
    let tr = mc_read_varint(trunc, 0);
    expect(!tr.ok, "truncated VarInt must return ok=false");

    var vl: u8[>..] = [];
    let lv: i64 = 9876543210123;
    mc_write_varlong(vl, lv);
    let lr = mc_read_varlong(vl, 0);
    expect(lr.ok && lr.value == lv && lr.next == vl.len, "VarLong round-trip failed");

    let p = mc_pack_block_pos(-12345, -64, 67890);
    let u = mc_unpack_block_pos(p);
    expect(u.x == -12345 && u.y == -64 && u.z == 67890, "BlockPos pack/unpack failed");

    var hs: u8[>..] = [];
    mc_build_handshake(hs, "localhost", 25565, 2);
    let pkt_len = mc_read_varint(hs, 0);
    expect(pkt_len.ok && pkt_len.next + (pkt_len.value as i64) == hs.len, "Handshake length invalid");
    let pkt_id = mc_read_varint(hs, pkt_len.next);
    expect(pkt_id.ok && pkt_id.value == 0, "Handshake packet ID must be 0");
    let proto = mc_read_varint(hs, pkt_id.next);
    expect(proto.ok && proto.value == 774, "Handshake protocol must be 774");

    print("OK: protocol tests (MC 1.21.11 / 774 / 4671)");
}

fn test_world_and_mesh() {
    sl_generate_world(4242);
    expect(sl_block(0, 0, 0) == BLOCK_BEDROCK, "y=0 must be bedrock");
    expect(sl_block(WORLD_X - 1, WORLD_Y - 1, WORLD_Z - 1) == BLOCK_AIR, "top corner must be air");

    let quads = sl_build_mesh();
    expect(quads > 1000, "world mesh should emit > 1000 visible quads");
    expect(quads <= (MAX_QUADS as! i32), "world mesh must fit in MAX_QUADS");

    world_set_block(10, 40, 10, BLOCK_LAMP as i32);
    expect(sl_block(10, 40, 10) == BLOCK_LAMP, "set/get block mismatch");
    expect(g_dirty, "mesh must be marked dirty after block edit");

    let quads_after = sl_build_mesh();
    expect(quads_after == quads + 6, "isolated lamp block must add exactly 6 faces");

    for i in 120 {
        sl_step_sim(0.02);
    }
    expect(g_grounded, "player should land on terrain under gravity");

    world_set_block(20, 40, 20, BLOCK_STONE as i32);
    let r = sl_raycast(20.5, 40.5, 18.0, 0.0, 0.0, 1.0, 6.0);
    expect(r.hit && r.bx == 20 && r.by == 40 && r.bz == 20, "raycast should hit target stone block");
    expect(r.px == 20 && r.py == 40 && r.pz == 19, "raycast adjacent placement cell mismatch");

    print("OK: world/mesh/physics/raycast tests (", quads, " base quads)");
}

fn main() {
    test_protocol();
    test_world_and_mesh();
    print("ALL STARLIGHT ENGINE TESTS PASSED");
}
