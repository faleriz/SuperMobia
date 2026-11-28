cmake_minimum_required(VERSION 3.22)
project(superapi_llama LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# ---- llama.cpp build options (static, CPU only) ----
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_COMMON OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(LLAMA_CURL OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
set(GGML_LLAMAFILE OFF CACHE BOOL "" FORCE)

# ARM64 baseline with dot-product instructions (most phones since ~2018).
# If you need to support older chips, set this to "armv8-a".
# Faster on newer chips: "armv8.6-a+dotprod+i8mm" (crashes on chips without i8mm).
if (ANDROID_ABI STREQUAL "arm64-v8a")
    set(GGML_CPU_ARM_ARCH "armv8.2-a+dotprod" CACHE STRING "" FORCE)
endif()

if (NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/llama.cpp/CMakeLists.txt")
    message(FATAL_ERROR "llama.cpp sources missing. Run tools/fetch_llama.sh (CI does this automatically).")
endif()

add_subdirectory(llama.cpp ${CMAKE_BINARY_DIR}/llama.cpp)

add_library(superapi_llama SHARED superapi_llama.cpp)
target_include_directories(superapi_llama PRIVATE llama.cpp/include llama.cpp/ggml/include)
target_link_libraries(superapi_llama PRIVATE llama log)
# Android 15 / 16 KB page-size devices
target_link_options(superapi_llama PRIVATE -Wl,-z,max-page-size=16384)
