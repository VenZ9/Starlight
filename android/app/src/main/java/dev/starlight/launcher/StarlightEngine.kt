package dev.starlight.launcher

import java.nio.FloatBuffer

/**
 * JNI bridge to `libstarlight_engine.so` (Goose v2026.6 compiled to standalone C).
 *
 * IMPORTANT: Goose exports and mutable globals are bound to the thread that called
 * `goose_init`. Call every function here exclusively on the GLSurfaceView GL thread.
 */
object StarlightEngine {
    init {
        System.loadLibrary("starlight_engine")
    }

    const val FLOATS_PER_VERT = 8
    const val VERTS_PER_QUAD = 4
    const val FLOATS_PER_QUAD = FLOATS_PER_VERT * VERTS_PER_QUAD
    const val MAX_QUADS = 49152
    const val PLAYER_EYE_HEIGHT = 1.62f

    external fun nativeInit(seed: Long)
    external fun nativeShutdown()

    external fun nativeEngineVersion(): String
    external fun nativeTargetMcVersion(): String
    external fun nativeProtocolVersion(): Int
    external fun nativeDataVersion(): Int

    external fun nativeSetInput(forward: Float, strafe: Float, sprint: Int, jump: Int)
    external fun nativeAddLook(dyaw: Float, dpitch: Float)
    external fun nativeTick(dt: Float)

    external fun nativeBreakBlock(): Int
    external fun nativePlaceBlock(): Int
    external fun nativeSelectSlot(slot: Int)
    external fun nativeGetSelectedSlot(): Int

    external fun nativeMeshDirty(): Int
    external fun nativeRebuildMesh(): Int
    external fun nativeCopyMesh(buffer: FloatBuffer, maxFloats: Int): Int

    external fun nativePlayerX(): Float
    external fun nativePlayerY(): Float
    external fun nativePlayerZ(): Float
    external fun nativePlayerYaw(): Float
    external fun nativePlayerPitch(): Float

    external fun nativeTargetValid(): Int
    external fun nativeTargetX(): Int
    external fun nativeTargetY(): Int
    external fun nativeTargetZ(): Int

    external fun nativeDayLight(): Float
}
