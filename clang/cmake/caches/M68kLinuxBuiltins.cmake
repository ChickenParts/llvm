# Append Linux M68k CPU-tiered soft and 68040 hard-float runtime instances,
# preserving the existing IA-16, Rooster, NeXTSTEP and other instances. The
# suffix names a build instance; each uses the same Linux target triple.
set(_m68k_linux_targets ${LLVM_BUILTIN_TARGETS}
    m68k-unknown-linux-gnu m68k-unknown-linux-gnu-m68010
    m68k-unknown-linux-gnu-m68020 m68k-unknown-linux-gnu-hard-float)
list(REMOVE_DUPLICATES _m68k_linux_targets)
set(LLVM_BUILTIN_TARGETS "${_m68k_linux_targets}" CACHE STRING
    "Compiler-rt builtin build instances" FORCE)

foreach(_m68k_abi soft000 soft010 soft020 hard)
  set(_m68k_name m68k-unknown-linux-gnu)
  set(_m68k_cpu M68000)
  set(_m68k_float soft)
  set(_m68k_tier m68000)
  set(_m68k_hard OFF)
  if(_m68k_abi STREQUAL soft010)
    string(APPEND _m68k_name "-m68010")
    set(_m68k_cpu M68010)
    set(_m68k_tier m68010)
  elseif(_m68k_abi STREQUAL soft020)
    string(APPEND _m68k_name "-m68020")
    set(_m68k_cpu M68020)
    set(_m68k_tier m68020)
  elseif(_m68k_abi STREQUAL hard)
    string(APPEND _m68k_name "-hard-float")
    set(_m68k_cpu M68040)
    set(_m68k_float hard)
    set(_m68k_tier "")
    set(_m68k_hard ON)
  endif()
  set(BUILTINS_${_m68k_name}_CMAKE_SYSTEM_NAME Linux CACHE STRING "")
  set(BUILTINS_${_m68k_name}_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
  foreach(_m68k_lang C CXX ASM)
    set(BUILTINS_${_m68k_name}_CMAKE_${_m68k_lang}_COMPILER_TARGET m68k-unknown-linux-gnu CACHE STRING "")
  endforeach()
  set(BUILTINS_${_m68k_name}_LLVM_DEFAULT_TARGET_TRIPLE m68k-unknown-linux-gnu CACHE STRING "")
  # Earlier versions installed an M68020 build under the unsuffixed target.
  # Migrate only those exact generated defaults; preserve custom user flags
  # so the runtime's CPU-tier validation can reject any mismatch explicitly.
  if(_m68k_abi STREQUAL soft000)
    if("${BUILTINS_${_m68k_name}_CMAKE_C_FLAGS}" STREQUAL
       "-mcpu=M68020 -msoft-float -malign-int -ffreestanding -fno-stack-protector")
      unset(BUILTINS_${_m68k_name}_CMAKE_C_FLAGS CACHE)
    endif()
    if("${BUILTINS_${_m68k_name}_CMAKE_ASM_FLAGS}" STREQUAL
       "-mcpu=M68020 -msoft-float -malign-int")
      unset(BUILTINS_${_m68k_name}_CMAKE_ASM_FLAGS CACHE)
    endif()
  endif()
  set(BUILTINS_${_m68k_name}_CMAKE_C_FLAGS
      "-mcpu=${_m68k_cpu} -m${_m68k_float}-float -malign-int -ffreestanding -fno-stack-protector"
      CACHE STRING "")
  set(BUILTINS_${_m68k_name}_CMAKE_ASM_FLAGS
      "-mcpu=${_m68k_cpu} -m${_m68k_float}-float -malign-int" CACHE STRING "")
  set(BUILTINS_${_m68k_name}_COMPILER_RT_M68K_HARD_FLOAT_BUILTINS ${_m68k_hard} CACHE BOOL "")
  set(BUILTINS_${_m68k_name}_COMPILER_RT_M68K_SOFT_FLOAT_TIER "${_m68k_tier}" CACHE STRING "")
  # Hosted compiler-rt sources would pick up the build host's libc headers.
  set(BUILTINS_${_m68k_name}_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
  set(BUILTINS_${_m68k_name}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
endforeach()
unset(_m68k_linux_targets)
unset(_m68k_abi)
unset(_m68k_name)
unset(_m68k_cpu)
unset(_m68k_float)
unset(_m68k_tier)
unset(_m68k_hard)
unset(_m68k_lang)
