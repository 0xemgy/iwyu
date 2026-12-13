cmake_minimum_required(VERSION 3.27)
project(iwyu_example C)

# Provides add_iwyu_target(). Include it before creating targets.
include("${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/Iwyu.cmake")

add_executable(app src/main.c src/module.c)
target_include_directories(app PRIVATE include)

# cmake --build build --target iwyu        (check)
# cmake --build build --target iwyu_fix    (changes the sources)
add_iwyu_target(CHECK_TARGET iwyu FIX_TARGET iwyu_fix TARGETS app)
