# Standalone VAX compiler-rt integer and IEEE soft-float builtins profile.
#
# The compiler must include the VAX backend. Supply CMAKE_C_COMPILER,
# CMAKE_CXX_COMPILER, CMAKE_ASM_COMPILER, CMAKE_AR, and CMAKE_RANLIB when
# configuring this profile.
set(CMAKE_BUILD_TYPE Release CACHE STRING "")
set(CMAKE_SYSTEM_NAME Generic CACHE STRING "")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
foreach(lang C CXX ASM)
  set(CMAKE_${lang}_COMPILER_TARGET vax-unknown-none-elf CACHE STRING "")
endforeach()
set(CMAKE_C_FLAGS
    "-ffreestanding -fno-builtin -fno-stack-protector -fno-pic -fno-pie -fno-unwind-tables -fno-asynchronous-unwind-tables"
    CACHE STRING "")
set(CMAKE_CXX_FLAGS "${CMAKE_C_FLAGS}" CACHE STRING "")
set(CMAKE_ASM_FLAGS "" CACHE STRING "")

set(COMPILER_RT_BUILD_BUILTINS ON CACHE BOOL "")
set(COMPILER_RT_DEFAULT_TARGET_ONLY ON CACHE BOOL "")
set(COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
set(COMPILER_RT_BUILTINS_ENABLE_PIC OFF CACHE BOOL "")
set(COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
set(LLVM_ENABLE_PER_TARGET_RUNTIME_DIR ON CACHE BOOL "")
