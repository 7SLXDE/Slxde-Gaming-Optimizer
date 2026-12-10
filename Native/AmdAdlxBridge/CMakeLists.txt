cmake_minimum_required(VERSION 3.20)
project(OrbitTuneAmdBridge LANGUAGES CXX)

if(NOT WIN32)
    message(FATAL_ERROR "Orbit Tune AMD ADLX bridge can only be built for Windows.")
endif()

if(NOT DEFINED ADLX_ROOT)
    message(FATAL_ERROR "Pass -DADLX_ROOT=<path to AMD ADLX SDK checkout>.")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY_RELEASE "${CMAKE_BINARY_DIR}/bin")

add_executable(OrbitTune.AmdBridge
    main.cpp
    "${ADLX_ROOT}/SDK/ADLXHelper/Windows/Cpp/ADLXHelper.cpp"
    "${ADLX_ROOT}/SDK/Platform/Windows/WinAPIs.cpp"
)

target_include_directories(OrbitTune.AmdBridge PRIVATE "${ADLX_ROOT}")
target_compile_definitions(OrbitTune.AmdBridge PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)

if(MSVC)
    target_compile_options(OrbitTune.AmdBridge PRIVATE /W4 /EHsc /permissive-)
endif()
