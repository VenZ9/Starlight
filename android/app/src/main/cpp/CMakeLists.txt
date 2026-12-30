cmake_minimum_required(VERSION 3.22.1)
project(starlight_engine C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

set(GEN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/gen")
set(ENGINE_C "${GEN_DIR}/starlight_engine.c")
set(ENGINE_H "${GEN_DIR}/starlight_engine.h")

if(NOT EXISTS "${ENGINE_C}" OR NOT EXISTS "${ENGINE_H}")
    message(FATAL_ERROR
        "Generated Goose C sources not found in ${GEN_DIR}. Run:\n"
        "  goose --standalone --stack-reserve 64M "
        "--header android/app/src/main/cpp/gen/starlight_engine.h "
        "-o android/app/src/main/cpp/gen/starlight_engine.c "
        "engine/starlight.goose")
endif()

add_library(starlight_engine SHARED
    starlight_jni.c
    "${ENGINE_C}"
)

target_include_directories(starlight_engine PRIVATE "${GEN_DIR}")

target_compile_options(starlight_engine PRIVATE
    -O2
    -Wno-unused-function
    -Wno-unused-variable
    -Wno-unused-but-set-variable
    -Wno-sign-compare
)

# Android API < 28 lacks aligned_alloc; Goose runtime already handles this via posix_memalign.
# Link math and Android log libraries; pthreads are in Bionic libc on Android.
target_link_libraries(starlight_engine
    m
    log
)
