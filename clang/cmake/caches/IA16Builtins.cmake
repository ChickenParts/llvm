# Build IA-16 compiler-rt builtins as part of an LLVM/Clang build.
# The archive uses the 8086 small-model near-call ABI. Until runtime archives
# exist for other memory models, consumers must reject those models.
set(LLVM_BUILTIN_TARGETS "ia16-none-elf" CACHE STRING
    "Build the IA-16 compiler-rt builtins archive")

set(BUILTINS_ia16-none-elf_CMAKE_SYSTEM_NAME Generic CACHE STRING "")
set(BUILTINS_ia16-none-elf_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY
    CACHE STRING "")
set(BUILTINS_ia16-none-elf_CMAKE_C_FLAGS
    "-march=8086 -mmemory-model=small -ffreestanding -fno-stack-protector -fno-pic -fno-pie"
    CACHE STRING "")
set(BUILTINS_ia16-none-elf_CMAKE_ASM_FLAGS
    "-march=8086 -mmemory-model=small" CACHE STRING "")
set(BUILTINS_ia16-none-elf_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
set(BUILTINS_ia16-none-elf_COMPILER_RT_BUILTINS_ENABLE_PIC OFF CACHE BOOL "")
set(BUILTINS_ia16-none-elf_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
set(BUILTINS_ia16-none-elf_COMPILER_RT_IA16_BUILTINS_LEGACY_SYMLINK ON
    CACHE BOOL "")
set(BUILTINS_ia16-none-elf_COMPILER_RT_OS_DIR baremetal CACHE STRING "")
set(BUILTINS_ia16-none-elf_LLVM_ENABLE_PER_TARGET_RUNTIME_DIR OFF
    CACHE BOOL "")
