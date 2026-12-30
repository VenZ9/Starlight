package dev.starlight.launcher

import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.cos
import kotlin.math.sin

class StarlightRenderer(
    private val seed: Long,
    private val onHudUpdate: (fps: Int, x: Float, y: Float, z: Float, quads: Int, info: String) -> Unit
) : GLSurfaceView.Renderer {

    private var program = 0
    private var lineProgram = 0
    private var uMvpLoc = -1
    private var uFogColorLoc = -1
    private var uDayLightLoc = -1
    private var uLineMvpLoc = -1

    private var vbo = 0
    private var ibo = 0
    private var lineVbo = 0
    private var indexCount = 0
    private var quadCount = 0

    private val proj = FloatArray(16)
    private val view = FloatArray(16)
    private val mvp = FloatArray(16)

    private val meshBuffer: FloatBuffer = ByteBuffer
        .allocateDirect(StarlightEngine.MAX_QUADS * StarlightEngine.FLOATS_PER_QUAD * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()

    private val lineData = FloatArray(24 * 3)
    private val lineBuffer: FloatBuffer = ByteBuffer
        .allocateDirect(lineData.size * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()

    private var lastNs = 0L
    private var fpsFrames = 0
    private var fpsTimer = 0.0
    private var currentFps = 0
    private var engineInfo = "Goose • MC 1.21.11 (774)"

    // Input state polled each frame on the GL thread (written via volatile fields from UI thread).
    @Volatile var inForward = 0f
    @Volatile var inStrafe = 0f
    @Volatile var inSprint = false
    @Volatile var inJump = false
    @Volatile private var pendingYaw = 0f
    @Volatile private var pendingPitch = 0f
    private val lookLock = Any()

    fun addLookDelta(dyaw: Float, dpitch: Float) {
        synchronized(lookLock) {
            pendingYaw += dyaw
            pendingPitch += dpitch
        }
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        StarlightEngine.nativeInit(seed)
        engineInfo = "Goose ${StarlightEngine.nativeEngineVersion()} • MC ${StarlightEngine.nativeTargetMcVersion()} (${StarlightEngine.nativeProtocolVersion()})"

        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_BACK)
        GLES30.glFrontFace(GLES30.GL_CCW)

        program = buildProgram(WORLD_VERT_SHADER, WORLD_FRAG_SHADER)
        uMvpLoc = GLES30.glGetUniformLocation(program, "uMvp")
        uFogColorLoc = GLES30.glGetUniformLocation(program, "uFogColor")
        uDayLightLoc = GLES30.glGetUniformLocation(program, "uDayLight")

        lineProgram = buildProgram(LINE_VERT_SHADER, LINE_FRAG_SHADER)
        uLineMvpLoc = GLES30.glGetUniformLocation(lineProgram, "uMvp")

        val bufs = IntArray(3)
        GLES30.glGenBuffers(3, bufs, 0)
        vbo = bufs[0]
        ibo = bufs[1]
        lineVbo = bufs[2]

        // Pre-build reusable quad index buffer: (0,1,2, 0,2,3) per quad.
        val idxCount = StarlightEngine.MAX_QUADS * 6
        val idxBuf: IntBuffer = ByteBuffer
            .allocateDirect(idxCount * 4)
            .order(ByteOrder.nativeOrder())
            .asIntBuffer()
        for (q in 0 until StarlightEngine.MAX_QUADS) {
            val v = q * 4
            idxBuf.put(v)
            idxBuf.put(v + 1)
            idxBuf.put(v + 2)
            idxBuf.put(v)
            idxBuf.put(v + 2)
            idxBuf.put(v + 3)
        }
        idxBuf.position(0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, ibo)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, idxCount * 4, idxBuf, GLES30.GL_STATIC_DRAW)

        lastNs = System.nanoTime()
        uploadMeshIfDirty()
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES30.glViewport(0, 0, width, height)
        val aspect = if (height > 0) width.toFloat() / height.toFloat() else 16f / 9f
        Matrix.perspectiveM(proj, 0, 72f, aspect, 0.1f, 140f)
    }

    override fun onDrawFrame(gl: GL10?) {
        val now = System.nanoTime()
        val dt = ((now - lastNs) / 1_000_000_000.0).toFloat().coerceIn(0f, 0.05f)
        lastNs = now

        var dy = 0f
        var dp = 0f
        synchronized(lookLock) {
            dy = pendingYaw
            dp = pendingPitch
            pendingYaw = 0f
            pendingPitch = 0f
        }
        if (dy != 0f || dp != 0f) {
            StarlightEngine.nativeAddLook(dy, dp)
        }

        StarlightEngine.nativeSetInput(inForward, inStrafe, if (inSprint) 1 else 0, if (inJump) 1 else 0)
        StarlightEngine.nativeTick(dt)
        uploadMeshIfDirty()

        val day = StarlightEngine.nativeDayLight()
        val skyR = 0.08f + 0.44f * day
        val skyG = 0.11f + 0.62f * day
        val skyB = 0.20f + 0.75f * day

        GLES30.glClearColor(skyR, skyG, skyB, 1.0f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

        val px = StarlightEngine.nativePlayerX()
        val py = StarlightEngine.nativePlayerY()
        val pz = StarlightEngine.nativePlayerZ()
        val yaw = StarlightEngine.nativePlayerYaw()
        val pitch = StarlightEngine.nativePlayerPitch()

        val eyeY = py + StarlightEngine.PLAYER_EYE_HEIGHT
        val cp = cos(pitch)
        val dx = sin(yaw) * cp
        val dyLook = sin(pitch)
        val dz = -cos(yaw) * cp
        Matrix.setLookAtM(view, 0, px, eyeY, pz, px + dx, eyeY + dyLook, pz + dz, 0f, 1f, 0f)
        Matrix.multiplyMM(mvp, 0, proj, 0, view, 0)

        if (indexCount > 0) {
            GLES30.glUseProgram(program)
            GLES30.glUniformMatrix4fv(uMvpLoc, 1, false, mvp, 0)
            GLES30.glUniform3f(uFogColorLoc, skyR, skyG, skyB)
            GLES30.glUniform1f(uDayLightLoc, day)

            GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vbo)
            GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, ibo)

            val stride = StarlightEngine.FLOATS_PER_VERT * 4
            GLES30.glEnableVertexAttribArray(0)
            GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, stride, 0)
            GLES30.glEnableVertexAttribArray(1)
            GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, stride, 3 * 4)
            GLES30.glEnableVertexAttribArray(2)
            GLES30.glVertexAttribPointer(2, 3, GLES30.GL_FLOAT, false, stride, 5 * 4)

            GLES30.glDrawElements(GLES30.GL_TRIANGLES, indexCount, GLES30.GL_UNSIGNED_INT, 0)

            GLES30.glDisableVertexAttribArray(0)
            GLES30.glDisableVertexAttribArray(1)
            GLES30.glDisableVertexAttribArray(2)
        }

        if (StarlightEngine.nativeTargetValid() != 0) {
            drawTargetOutline(
                StarlightEngine.nativeTargetX(),
                StarlightEngine.nativeTargetY(),
                StarlightEngine.nativeTargetZ()
            )
        }

        fpsFrames += 1
        fpsTimer += dt
        if (fpsTimer >= 0.4) {
            currentFps = (fpsFrames / fpsTimer).toInt()
            fpsFrames = 0
            fpsTimer = 0.0
            onHudUpdate(currentFps, px, py, pz, quadCount, engineInfo)
        }
    }

    private fun uploadMeshIfDirty() {
        if (StarlightEngine.nativeMeshDirty() == 0 && indexCount > 0) return
        val quads = StarlightEngine.nativeRebuildMesh()
        quadCount = quads
        indexCount = quads * 6
        if (quads <= 0) return

        meshBuffer.clear()
        val copied = StarlightEngine.nativeCopyMesh(meshBuffer, meshBuffer.capacity())
        meshBuffer.position(0)
        meshBuffer.limit(copied)

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, copied * 4, meshBuffer, GLES30.GL_DYNAMIC_DRAW)
    }

    private fun drawTargetOutline(bx: Int, by: Int, bz: Int) {
        val e = 0.005f
        val x0 = bx - e; val y0 = by - e; val z0 = bz - e
        val x1 = bx + 1f + e; val y1 = by + 1f + e; val z1 = bz + 1f + e
        var i = 0
        fun seg(ax: Float, ay: Float, az: Float, cx: Float, cy: Float, cz: Float) {
            lineData[i++] = ax; lineData[i++] = ay; lineData[i++] = az
            lineData[i++] = cx; lineData[i++] = cy; lineData[i++] = cz
        }
        seg(x0, y0, z0, x1, y0, z0); seg(x1, y0, z0, x1, y0, z1)
        seg(x1, y0, z1, x0, y0, z1); seg(x0, y0, z1, x0, y0, z0)
        seg(x0, y1, z0, x1, y1, z0); seg(x1, y1, z0, x1, y1, z1)
        seg(x1, y1, z1, x0, y1, z1); seg(x0, y1, z1, x0, y1, z0)
        seg(x0, y0, z0, x0, y1, z0); seg(x1, y0, z0, x1, y1, z0)
        seg(x1, y0, z1, x1, y1, z1); seg(x0, y0, z1, x0, y1, z1)

        lineBuffer.clear()
        lineBuffer.put(lineData)
        lineBuffer.position(0)

        GLES30.glUseProgram(lineProgram)
        GLES30.glUniformMatrix4fv(uLineMvpLoc, 1, false, mvp, 0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, lineVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, lineData.size * 4, lineBuffer, GLES30.GL_DYNAMIC_DRAW)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 12, 0)
        GLES30.glLineWidth(3.0f)
        GLES30.glDrawArrays(GLES30.GL_LINES, 0, 24)
        GLES30.glDisableVertexAttribArray(0)
    }

    private fun buildProgram(vertSrc: String, fragSrc: String): Int {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vertSrc)
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fragSrc)
        val prog = GLES30.glCreateProgram()
        GLES30.glAttachShader(prog, vs)
        GLES30.glAttachShader(prog, fs)
        GLES30.glLinkProgram(prog)
        val status = IntArray(1)
        GLES30.glGetProgramiv(prog, GLES30.GL_LINK_STATUS, status, 0)
        if (status[0] == 0) {
            val log = GLES30.glGetProgramInfoLog(prog)
            GLES30.glDeleteProgram(prog)
            throw RuntimeException("GL program link failed: $log")
        }
        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)
        return prog
    }

    private fun compileShader(type: Int, src: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, src)
        GLES30.glCompileShader(shader)
        val status = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, status, 0)
        if (status[0] == 0) {
            val log = GLES30.glGetShaderInfoLog(shader)
            GLES30.glDeleteShader(shader)
            throw RuntimeException("GL shader compile failed: $log")
        }
        return shader
    }

    companion object {
        private const val WORLD_VERT_SHADER = """#version 300 es
precision highp float;
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec2 aUv;
layout(location = 2) in vec3 aColor;
uniform mat4 uMvp;
out vec2 vUv;
out vec3 vColor;
out float vDepth;
void main() {
    vec4 clip = uMvp * vec4(aPos, 1.0);
    gl_Position = clip;
    vUv = aUv;
    vColor = aColor;
    vDepth = clip.z;
}
"""
        private const val WORLD_FRAG_SHADER = """#version 300 es
precision mediump float;
in vec2 vUv;
in vec3 vColor;
in float vDepth;
uniform vec3 uFogColor;
uniform float uDayLight;
out vec4 fragColor;

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void main() {
    // Procedural 16x16 texel grain & crisp voxel edge (zero Mojang textures bundled).
    vec2 cell = floor(vUv * 16.0);
    float grain = 0.90 + 0.16 * hash21(cell);
    vec2 edge = min(vUv, 1.0 - vUv);
    float border = (min(edge.x, edge.y) < 0.035) ? 0.88 : 1.0;

    vec3 lit = vColor * grain * border * (0.42 + 0.58 * uDayLight);
    float fog = clamp((vDepth - 36.0) / 56.0, 0.0, 1.0);
    fragColor = vec4(mix(lit, uFogColor, fog), 1.0);
}
"""
        private const val LINE_VERT_SHADER = """#version 300 es
precision highp float;
layout(location = 0) in vec3 aPos;
uniform mat4 uMvp;
void main() {
    gl_Position = uMvp * vec4(aPos, 1.0);
}
"""
        private const val LINE_FRAG_SHADER = """#version 300 es
precision mediump float;
out vec4 fragColor;
void main() {
    fragColor = vec4(0.95, 0.97, 1.0, 1.0);
}
"""
    }
}
