// Clean-room Minecraft Java Edition 1.21.11 ("Mounts of Mayhem") protocol primitives.
// Released Dec 9, 2025: Protocol version 774, Data version 4671.
// No Mojang code or assets are used.

import std;

let MC_TARGET_VERSION: const u8[:] = "1.21.11";
let MC_PROTOCOL_VERSION: i32 = 774;
let MC_DATA_VERSION: i32 = 4671;
let MC_SECTION_SIZE: i32 = 16;
let MC_MAX_VARINT_BYTES: i64 = 5;
let MC_MAX_VARLONG_BYTES: i64 = 10;

struct VarIntResult {
    value: i32,
    next:  i64,
    ok:    bool,
}

struct VarLongResult {
    value: i64,
    next:  i64,
    ok:    bool,
}

struct BlockPos {
    x: i32,
    y: i32,
    z: i32,
}

// Encodes a 32-bit integer as an unsigned LEB128 VarInt (1..5 bytes), matching
// the Minecraft Java Edition wire format.
fn mc_write_varint(out: u8[>..]&, value: i32) {
    var v: u32 = value as! u32;
    for i in 5 {
        if (v & 0xFFFFFF80) == 0 {
            out.push(v as! u8);
            return;
        }
        out.push(((v & 0x7F) | 0x80) as! u8);
        v = v >> 7;
    }
}

// Decodes a Minecraft VarInt starting at `offset`.
// Returns ok = false if truncated or exceeding 5 bytes.
fn mc_read_varint(data: const u8[:], offset: i64) -> VarIntResult {
    var result: u32 = 0;
    var shift: u32 = 0;
    var pos: i64 = offset;
    for i in 5 {
        if pos >= data.len {
            return VarIntResult { value: 0, next: pos, ok: false };
        }
        let b: u32 = data[pos];
        pos += 1;
        result = result | ((b & 0x7F) << shift);
        if (b & 0x80) == 0 {
            return VarIntResult { value: result as! i32, next: pos, ok: true };
        }
        shift += 7;
    }
    VarIntResult { value: 0, next: pos, ok: false }
}

// Encodes a 64-bit integer as a Minecraft VarLong (1..10 bytes).
fn mc_write_varlong(out: u8[>..]&, value: i64) {
    var v: u64 = value as! u64;
    for i in 10 {
        if (v & 0xFFFFFFFFFFFFFF80) == 0 {
            out.push(v as! u8);
            return;
        }
        out.push(((v & 0x7F) | 0x80) as! u8);
        v = v >> 7;
    }
}

// Decodes a Minecraft VarLong starting at `offset`.
fn mc_read_varlong(data: const u8[:], offset: i64) -> VarLongResult {
    var result: u64 = 0;
    var shift: u64 = 0;
    var pos: i64 = offset;
    for i in 10 {
        if pos >= data.len {
            return VarLongResult { value: 0, next: pos, ok: false };
        }
        let b: u64 = data[pos];
        pos += 1;
        result = result | ((b & 0x7F) << shift);
        if (b & 0x80) == 0 {
            return VarLongResult { value: result as! i64, next: pos, ok: true };
        }
        shift += 7;
    }
    VarLongResult { value: 0, next: pos, ok: false }
}

// Packs a Minecraft block position into a 64-bit integer (1.14+ layout):
// X: 26 bits [63..38], Z: 26 bits [37..12], Y: 12 bits [11..0].
fn mc_pack_block_pos(x: i32, y: i32, z: i32) -> i64 {
    let x64: i64 = x;
    let y64: i64 = y;
    let z64: i64 = z;
    let xu: u64 = (x64 as! u64) & 0x3FFFFFF;
    let zu: u64 = (z64 as! u64) & 0x3FFFFFF;
    let yu: u64 = (y64 as! u64) & 0xFFF;
    ((xu << 38) | (zu << 12) | yu) as! i64
}

// Unpacks a 64-bit packed block position with two's-complement sign extension.
fn mc_unpack_block_pos(packed: i64) -> BlockPos {
    let raw_x: i64 = packed >> 38;
    let raw_z: i64 = (packed << 26) >> 38;
    let raw_y: i64 = (packed << 52) >> 52;
    BlockPos { x: raw_x as! i32, y: raw_y as! i32, z: raw_z as! i32 }
}

// Big-endian write helpers for network packets.
fn mc_write_i32_be(out: u8[>..]&, value: i32) {
    let v: u32 = value as! u32;
    out.push(((v >> 24) & 0xFF) as! u8);
    out.push(((v >> 16) & 0xFF) as! u8);
    out.push(((v >> 8) & 0xFF) as! u8);
    out.push((v & 0xFF) as! u8);
}

fn mc_write_u16_be(out: u8[>..]&, value: u32) {
    out.push(((value >> 8) & 0xFF) as! u8);
    out.push((value & 0xFF) as! u8);
}

// Encodes a UTF-8 string prefixed by its VarInt byte length.
fn mc_write_string(out: u8[>..]&, s: const u8[:]) {
    mc_write_varint(out, s.len as! i32);
    for i in s.len {
        out.push(s[i]);
    }
}

// Builds a standard Minecraft Java Edition Handshake packet (ID 0x00) for MC 1.21.11.
// next_state: 1 = status, 2 = login.
fn mc_build_handshake(out: u8[>..]&, host: const u8[:], port: u32, next_state: i32) {
    var payload: u8[>..] = [];
    mc_write_varint(payload, 0x00);
    mc_write_varint(payload, MC_PROTOCOL_VERSION);
    mc_write_string(payload, host);
    mc_write_u16_be(payload, port);
    mc_write_varint(payload, next_state);

    mc_write_varint(out, payload.len as! i32);
    for i in payload.len {
        out.push(payload[i]);
    }
}

// Round-trips a single integer through mc_write_varint / mc_read_varint.
fn mc_varint_roundtrip(value: i32) -> bool {
    var buf: u8[>..] = [];
    mc_write_varint(buf, value);
    let r = mc_read_varint(buf, 0);
    r.ok && r.value == value && r.next == buf.len
}
