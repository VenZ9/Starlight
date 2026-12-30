#include <android/log.h>
#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "starlight_engine.h"

#define LOG_TAG "StarlightJNI"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

static int g_started = 0;

static jstring goose_bytes_to_jstring(JNIEnv *env, const uint8_t *ptr, int64_t len) {
    char tmp[128];
    if (!ptr || len <= 0) {
        return (*env)->NewStringUTF(env, "");
    }
    int64_t n = len < (int64_t)(sizeof(tmp) - 1) ? len : (int64_t)(sizeof(tmp) - 1);
    memcpy(tmp, ptr, (size_t)n);
    tmp[n] = '\0';
    return (*env)->NewStringUTF(env, tmp);
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeInit(JNIEnv *env, jclass cls, jlong seed) {
    (void)env;
    (void)cls;
    if (!g_started) {
        static char arg0[] = "starlight";
        static char *argv[] = { arg0, NULL };
        goose_init(1, argv);
        g_started = 1;
        LOGI("Goose runtime initialized (stack reserve 64M)");
    }
    sl_init_world((int64_t)seed);
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeShutdown(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (g_started) {
        goose_exit();
        g_started = 0;
        LOGI("Goose runtime shut down");
    }
}

JNIEXPORT jstring JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeEngineVersion(JNIEnv *env, jclass cls) {
    (void)cls;
    if (!g_started) return (*env)->NewStringUTF(env, "0.1.0-goose");
    int64_t len = 0;
    const uint8_t *ptr = sl_engine_version(&len);
    return goose_bytes_to_jstring(env, ptr, len);
}

JNIEXPORT jstring JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTargetMcVersion(JNIEnv *env, jclass cls) {
    (void)cls;
    if (!g_started) return (*env)->NewStringUTF(env, "1.21.11");
    int64_t len = 0;
    const uint8_t *ptr = sl_target_mc_version(&len);
    return goose_bytes_to_jstring(env, ptr, len);
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeProtocolVersion(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 774;
    return (jint)sl_protocol_version();
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeDataVersion(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 4671;
    return (jint)sl_data_version();
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeSetInput(
    JNIEnv *env, jclass cls, jfloat forward, jfloat strafe, jint sprint, jint jump
) {
    (void)env;
    (void)cls;
    if (!g_started) return;
    sl_set_input(forward, strafe, sprint, jump);
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeAddLook(
    JNIEnv *env, jclass cls, jfloat dyaw, jfloat dpitch
) {
    (void)env;
    (void)cls;
    if (!g_started) return;
    sl_add_look(dyaw, dpitch);
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTick(JNIEnv *env, jclass cls, jfloat dt) {
    (void)env;
    (void)cls;
    if (!g_started) return;
    sl_tick(dt);
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeBreakBlock(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 0;
    return (jint)sl_break_block();
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlaceBlock(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 0;
    return (jint)sl_place_block();
}

JNIEXPORT void JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeSelectSlot(JNIEnv *env, jclass cls, jint slot) {
    (void)env;
    (void)cls;
    if (!g_started) return;
    sl_select_slot(slot);
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeGetSelectedSlot(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 0;
    return (jint)sl_get_selected_slot();
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeMeshDirty(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 0;
    return (jint)sl_mesh_dirty();
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeRebuildMesh(JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    if (!g_started) return 0;
    return (jint)sl_rebuild_mesh();
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeCopyMesh(
    JNIEnv *env, jclass cls, jobject directBuf, jint maxFloats
) {
    (void)cls;
    if (!g_started || !directBuf || maxFloats <= 0) return 0;
    float *ptr = (float *)(*env)->GetDirectBufferAddress(env, directBuf);
    if (!ptr) {
        LOGE("nativeCopyMesh requires a direct ByteBuffer/FloatBuffer");
        return 0;
    }
    sl_f32 dst = { ptr, (int64_t)maxFloats };
    return (jint)sl_copy_mesh(dst);
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlayerX(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_player_x() : 0.0f;
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlayerY(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_player_y() : 0.0f;
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlayerZ(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_player_z() : 0.0f;
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlayerYaw(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_player_yaw() : 0.0f;
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativePlayerPitch(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_player_pitch() : 0.0f;
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTargetValid(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? (jint)sl_target_valid() : 0;
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTargetX(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? (jint)sl_target_x() : 0;
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTargetY(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? (jint)sl_target_y() : 0;
}

JNIEXPORT jint JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeTargetZ(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? (jint)sl_target_z() : 0;
}

JNIEXPORT jfloat JNICALL
Java_dev_starlight_launcher_StarlightEngine_nativeDayLight(JNIEnv *env, jclass cls) {
    (void)env; (void)cls;
    return g_started ? sl_day_light() : 1.0f;
}
