# Starlight

**Starlight** is an open-source Android launcher and clean-room voxel engine written in **[Goose](https://github.com/aardappel/goose)**, targeting compatibility with **Minecraft Java Edition 1.21.11 (*Mounts of Mayhem*, protocol `774`, data version `4671`)**.

> **Legal / Assets Notice:** Starlight is an independent clean-room reimplementation and contains **no** Mojang/Microsoft source code, jars, textures, or sounds. Procedural placeholder shading is used during development. Any future asset loader will read assets supplied by a player who legitimately owns Minecraft 1.21.11.

## Architecture

- **`engine/mc_protocol.goose`** — Clean-room Minecraft 1.21.11 constants (`PROTOCOL_VERSION = 774`, `DATA_VERSION = 4671`), `VarInt` / `VarLong` / `ZigZag` codecs, and packed block position encoding/decoding.
- **`engine/starlight.goose`** — Goose voxel engine core (`64 × 48 × 64` flat inline block grid, deterministic terrain/cave/tree/water generation, face-culled quad meshing with per-vertex directional/ambient lighting, AABB player collision, DDA raycast block breaking/placing, hotbar block selection) and the `export fn` C host ABI.
- **`engine/starlight_test.goose`** — Headless self-test suite executed via `goose run` in CI.
- **`engine/host_smoke.c`** — Native C smoke test validating the generated `starlight_engine.h` / `starlight_engine.c` host API.
- **`android/`** — The **Starlight** Android launcher app (Kotlin + OpenGL ES 3.0 + NDK CMake JNI bridge compiling Goose-generated C into `libstarlight_engine.so` for `arm64-v8a`).
- **`.github/workflows/ci.yml`** — Builds with Goose `v2026.6`, runs headless tests and host C smoke tests, cross-compiles with the Android NDK, and uploads `Starlight-debug.apk` as a CI artifact.

## Roadmap

- [x] **M1 — Toolchain & vertical slice:** Public repo, Goose `v2026.6` → standalone C (`--stack-reserve 64M`) → Android NDK `arm64-v8a` → OpenGL ES 3.0 launcher APK with touch controls, terrain, block break/place, and MC 1.21.11 VarInt/position codecs.
- [ ] **M2 — Chunk streaming & rendering:** Infinite chunk regions (`16×16×16` sections), greedy/culled meshing per chunk, texture atlas loader for user-provided 1.21.11 resource packs, frustum culling, smooth sky/day-night cycle.
- [ ] **M3 — 1.21.11 world & network compatibility:** NBT & Anvil (`.mca`) read/write, protocol `774` packet framing/compression/encryption, joining 1.21.11 servers, instance/profile manager in Starlight launcher.
- [ ] **M4 — Gameplay & Mounts of Mayhem parity:** Crafting, inventory, survival/health, audio (AAudio/Oboe), mobs, redstone, spears, Nautilus, zombie horses, camel husks, Netherite horse armor.

## Building

1. Install [Goose `v2026.6`](https://github.com/aardappel/goose/releases/tag/v2026.6).
2. Run checks & headless tests:
   ```bash
   goose check engine/starlight.goose
   goose run engine/starlight_test.goose
   ```
3. Emit standalone C + header (sized for Android 39-bit virtual address space compatibility):
   ```bash
   goose --standalone --stack-reserve 64M \
     --header android/app/src/main/cpp/gen/starlight_engine.h \
     -o android/app/src/main/cpp/gen/starlight_engine.c \
     engine/starlight.goose
   ```
4. Build the Android APK (`android/`, JDK 17, Android SDK 35, `minSdk 28` / Android 9+, NDK 27, CMake 3.22.1):
   ```bash
   cd android && gradle assembleDebug
   ```

## License

MIT — see [LICENSE](LICENSE). Minecraft is a trademark of Mojang AB; Starlight is not affiliated with or endorsed by Mojang AB or Microsoft.
