# Append Linux M68k soft and 68040 hard-float runtime instances, preserving
# existing IA-16, Rooster, NeXTSTEP and other instances. The suffix is a build
# instance name; both instances compile for the same Linux target triple.
set(_m68k_linux_targets ${LLVM_BUILTIN_TARGETS}
    m68k-unknown-linux-gnu m68k-unknown-linux-gnu-hard-float)
list(REMOVE_DUPLICATES _m68k_linux_targets)
set(LLVM_BUILTIN_TARGETS "${_m68k_linux_targets}" CACHE STRING
    "Compiler-rt builtin build instances" FORCE)

foreach(_m68k_abi soft hard)
  set(_m68k_name m68k-unknown-linux-gnu)
  set(_m68k_cpu M68020)
  set(_m68k_hard OFF)
  if(_m68k_abi STREQUAL hard)
    string(APPEND _m68k_name "-hard-float")
    set(_m68k_cpu M68040)
    set(_m68k_hard ON)
  endif()
  set(BUILTINS_${_m68k_name}_CMAKE_SYSTEM_NAME Linux CACHE STRING "")
  set(BUILTINS_${_m68k_name}_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
  foreach(_m68k_lang C CXX ASM)
    set(BUILTINS_${_m68k_name}_CMAKE_${_m68k_lang}_COMPILER_TARGET m68k-unknown-linux-gnu CACHE STRING "")
  endforeach()
  set(BUILTINS_${_m68k_name}_LLVM_DEFAULT_TARGET_TRIPLE m68k-unknown-linux-gnu CACHE STRING "")
  set(BUILTINS_${_m68k_name}_CMAKE_C_FLAGS
      "-mcpu=${_m68k_cpu} -m${_m68k_abi}-float -malign-int -ffreestanding -fno-stack-protector"
      CACHE STRING "")
  set(BUILTINS_${_m68k_name}_CMAKE_ASM_FLAGS
      "-mcpu=${_m68k_cpu} -m${_m68k_abi}-float -malign-int" CACHE STRING "")
  set(BUILTINS_${_m68k_name}_COMPILER_RT_M68K_HARD_FLOAT_BUILTINS ${_m68k_hard} CACHE BOOL "")
  # Build the freestanding builtins subset; hosted compiler-rt sources would
  # otherwise pick up the build host's incompatible libc headers.
  set(BUILTINS_${_m68k_name}_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
  set(BUILTINS_${_m68k_name}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
endforeach()
unset(_m68k_linux_targets)
unset(_m68k_abi)
unset(_m68k_name)
unset(_m68k_cpu)
unset(_m68k_hard)
unset(_m68k_lang)
