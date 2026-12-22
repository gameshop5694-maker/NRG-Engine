cmake_minimum_required(VERSION 3.20)
project(NRGEngine CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ---- Engine core (platform independent C++) ----
add_library(nrg_core
    engine/src/Scene.cpp
    engine/src/Engine.cpp)
target_include_directories(nrg_core PUBLIC engine/include)

if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    # ---- iOS app (UIKit + Metal platform layer) ----
    enable_language(OBJCXX)
    add_executable(NRGEngineApp MACOSX_BUNDLE platform/ios/main.mm)
    target_link_libraries(NRGEngineApp PRIVATE nrg_core
        "-framework UIKit" "-framework Metal" "-framework MetalKit"
        "-framework Foundation" "-framework QuartzCore")
    set_target_properties(NRGEngineApp PROPERTIES
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_SOURCE_DIR}/platform/ios/Info.plist.in"
        MACOSX_BUNDLE_BUNDLE_NAME "NRGEngine"
        MACOSX_BUNDLE_GUI_IDENTIFIER "com.nrg.engine"
        MACOSX_BUNDLE_BUNDLE_VERSION "1"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "0.1"
        XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
        XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED "NO")
else()
    # ---- Core tests (Linux/macOS host) ----
    enable_testing()
    add_executable(nrg_tests tests/test_engine.cpp)
    target_link_libraries(nrg_tests PRIVATE nrg_core)
    add_test(NAME nrg_core_tests COMMAND nrg_tests)
endif()
