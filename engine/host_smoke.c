#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "starlight_engine.h"

int main(int argc, char **argv) {
    goose_init(argc, argv);

    int64_t ver_len = 0;
    const uint8_t *ver = sl_engine_version(&ver_len);
    int64_t mc_len = 0;
    const uint8_t *mc = sl_target_mc_version(&mc_len);

    printf("Starlight engine=%.*s target_mc=%.*s proto=%d data=%d\n",
           (int)ver_len, (const char *)ver,
           (int)mc_len, (const char *)mc,
           sl_protocol_version(), sl_data_version());

    assert(sl_protocol_version() == 774);
    assert(sl_data_version() == 4671);
    assert(sl_varint_roundtrip_test(0) == 1);
    assert(sl_varint_roundtrip_test(25565) == 1);
    assert(sl_varint_roundtrip_test(-1) == 1);

    sl_init_world(12111);
    int32_t quads = sl_rebuild_mesh();
    printf("Generated quads=%d world=%dx%dx%d player=(%.2f, %.2f, %.2f)\n",
           quads, sl_world_size_x(), sl_world_size_y(), sl_world_size_z(),
           sl_player_x(), sl_player_y(), sl_player_z());
    assert(quads > 1000);

    size_t cap = (size_t)quads * 32;
    float *buf = (float *)malloc(cap * sizeof(float));
    assert(buf != NULL);
    sl_f32 dst = { buf, (int64_t)cap };
    int64_t copied = sl_copy_mesh(dst);
    assert(copied == (int64_t)cap);
    free(buf);

    for (int i = 0; i < 60; i++) {
        sl_tick(0.016f);
    }
    printf("After 60 ticks: player=(%.2f, %.2f, %.2f) grounded=%d\n",
           sl_player_x(), sl_player_y(), sl_player_z(), sl_player_grounded());

    goose_exit();
    printf("HOST SMOKE TEST PASSED\n");
    return 0;
}
