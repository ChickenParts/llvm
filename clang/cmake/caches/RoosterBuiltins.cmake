# The metachicken toolchain for Rooster: Clang and LLD with every backend Rooster
# builds with clang, plus compiler-rt builtins for each of those bare-metal
# targets (and IA-16, as IA16Builtins.cmake sets it up). Rooster links these
# builtins instead of libgcc; it finds them by asking this clang with
# --rtlib=compiler-rt -print-libgcc-file-name, which names
# lib/clang/<version>/lib/<triple>/libclang_rt.builtins.a.
#
#   cmake -G Ninja -C clang/cmake/caches/RoosterBuiltins.cmake -S llvm -B <build>
#   ninja -C <build> clang lld llvm-ar llvm-nm llvm-objcopy llvm-readelf builtins
#
# Each archive is built with the ABI flags Rooster uses for that target, so a
# new Rooster target or ABI means a new entry here.

set(CMAKE_BUILD_TYPE Release CACHE STRING "")
set(LLVM_ENABLE_ASSERTIONS ON CACHE BOOL "")
set(LLVM_ENABLE_PROJECTS "clang;lld" CACHE STRING "")
set(LLVM_ENABLE_PER_TARGET_RUNTIME_DIR ON CACHE BOOL "")
set(LLVM_TARGETS_TO_BUILD "X86;ARM;AArch64;LoongArch;Mips;RISCV;PowerPC" CACHE STRING "")
set(LLVM_EXPERIMENTAL_TARGETS_TO_BUILD M68k CACHE STRING "")

set(ROOSTER_BUILTIN_TARGETS
  i386-unknown-none-elf x86_64-unknown-none-elf aarch64-unknown-none-elf
  arm-unknown-none-eabi loongarch64-unknown-none-elf mips-unknown-none-elf
  riscv64-unknown-none-elf riscv32-unknown-none-elf powerpc-unknown-none-elf)
set(_rooster_builtin_targets ${LLVM_BUILTIN_TARGETS} ${ROOSTER_BUILTIN_TARGETS})
list(REMOVE_DUPLICATES _rooster_builtin_targets)
set(LLVM_BUILTIN_TARGETS "${_rooster_builtin_targets}" CACHE STRING
    "IA-16 plus every Rooster clang target" FORCE)
unset(_rooster_builtin_targets)

# Rooster's per-target ABI flags (src/arch/<arch>/CMakeLists.txt).
set(_flags_i386-unknown-none-elf "-march=i386")
set(_flags_x86_64-unknown-none-elf "-mno-red-zone")
set(_flags_aarch64-unknown-none-elf "")
set(_flags_arm-unknown-none-eabi "-mcpu=cortex-a7 -mfloat-abi=soft")
set(_flags_loongarch64-unknown-none-elf "")
set(_flags_mips-unknown-none-elf "-march=mips32r2 -mno-abicalls -G0")
set(_flags_riscv64-unknown-none-elf "-mcmodel=medany -mno-relax")
set(_flags_riscv32-unknown-none-elf "-march=rv32im_zicsr -mabi=ilp32")
set(_flags_powerpc-unknown-none-elf "-mcpu=7400 -msoft-float -mno-altivec -mlong-double-64")
# PIC where Rooster builds that target PIC; i386, mips (no abicalls) and
# riscv32 are not.
set(_pic_i386-unknown-none-elf OFF)
set(_pic_x86_64-unknown-none-elf ON)
set(_pic_aarch64-unknown-none-elf ON)
set(_pic_arm-unknown-none-eabi ON)
set(_pic_loongarch64-unknown-none-elf ON)
set(_pic_mips-unknown-none-elf OFF)
set(_pic_riscv64-unknown-none-elf ON)
set(_pic_riscv32-unknown-none-elf OFF)
set(_pic_powerpc-unknown-none-elf OFF)

foreach(t ${ROOSTER_BUILTIN_TARGETS})
  set(BUILTINS_${t}_CMAKE_SYSTEM_NAME Generic CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_C_FLAGS "${_flags_${t}} -ffreestanding -fno-stack-protector" CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_ASM_FLAGS "${_flags_${t}}" CACHE STRING "")
  set(BUILTINS_${t}_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
  set(BUILTINS_${t}_COMPILER_RT_BUILTINS_ENABLE_PIC ${_pic_${t}} CACHE BOOL "")
  set(BUILTINS_${t}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
endforeach()

# Compose all IA-16 model instances with the Rooster and optional NeXT targets.
include("${CMAKE_CURRENT_LIST_DIR}/IA16Builtins.cmake")
