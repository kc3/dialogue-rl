cmake_minimum_required(VERSION 3.24)

# Must be set before project(): enabling CUDA defines CMAKE_CUDA_ARCHITECTURES
# from the compiler's default (sm_75 for CUDA 13), which would hide this default.
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
  set(CMAKE_CUDA_ARCHITECTURES 89)  # NVIDIA L4 / RTX Ada (sm_89)
endif()

project(dlrl LANGUAGES CXX CUDA)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CUDA_STANDARD 20)
set(CMAKE_CUDA_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# Oldest toolkit in use (local WSL). CI builds with this version; newer 13.x is fine.
find_package(CUDAToolkit 13.3 REQUIRED)

# Engine library. Kernels and sources are added here as they're written.
add_library(dlrl STATIC kernels/vector_add.cu)
target_include_directories(dlrl PUBLIC include)
target_link_libraries(dlrl PUBLIC CUDA::cudart)
target_compile_options(dlrl PRIVATE $<$<COMPILE_LANGUAGE:CUDA>:--expt-relaxed-constexpr -lineinfo>)

# Tests (GoogleTest). GPU tests skip themselves when no GPU is present, so CI can build and run them.
include(FetchContent)
FetchContent_Declare(
  googletest
  URL https://github.com/google/googletest/archive/refs/tags/v1.15.2.tar.gz
  DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
set(INSTALL_GTEST OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(googletest)

enable_testing()
add_executable(dlrl_tests tests/test_vector_add.cpp)
target_link_libraries(dlrl_tests PRIVATE dlrl GTest::gtest_main)
include(GoogleTest)
gtest_discover_tests(dlrl_tests DISCOVERY_MODE PRE_TEST)
