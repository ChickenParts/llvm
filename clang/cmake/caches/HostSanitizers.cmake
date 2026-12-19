# Compose with the canonical Rooster/IA16 cache profile to build Linux host
# compiler-rt alongside the freestanding builtins. The normal runtimes and
# install-runtimes targets maintain the host libraries.
set(_host_sanitizer_triple x86_64-unknown-linux-gnu)

list(APPEND LLVM_ENABLE_RUNTIMES compiler-rt)
list(REMOVE_DUPLICATES LLVM_ENABLE_RUNTIMES)
set(LLVM_ENABLE_RUNTIMES "${LLVM_ENABLE_RUNTIMES}" CACHE STRING "" FORCE)

list(APPEND LLVM_RUNTIME_TARGETS ${_host_sanitizer_triple})
list(REMOVE_DUPLICATES LLVM_RUNTIME_TARGETS)
set(LLVM_RUNTIME_TARGETS "${LLVM_RUNTIME_TARGETS}" CACHE STRING "" FORCE)

list(APPEND LLVM_BUILTIN_TARGETS ${_host_sanitizer_triple})
list(REMOVE_DUPLICATES LLVM_BUILTIN_TARGETS)
set(LLVM_BUILTIN_TARGETS "${LLVM_BUILTIN_TARGETS}" CACHE STRING "" FORCE)

set(LLVM_ENABLE_PER_TARGET_RUNTIME_DIR ON CACHE BOOL "" FORCE)
set(BUILTINS_${_host_sanitizer_triple}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")

set(_host_runtime RUNTIMES_${_host_sanitizer_triple})
set(${_host_runtime}_LLVM_ENABLE_RUNTIMES compiler-rt CACHE STRING "")
set(${_host_runtime}_COMPILER_RT_BUILD_SANITIZERS ON CACHE BOOL "")
# UBSan standalone is built by compiler-rt whenever sanitizer_common is enabled.
set(${_host_runtime}_COMPILER_RT_SANITIZERS_TO_BUILD "asan;ubsan_minimal"
    CACHE STRING "")
foreach(component LIBFUZZER XRAY PROFILE CTX_PROFILE MEMPROF COPYPROF ORC GWP_ASAN)
  set(${_host_runtime}_COMPILER_RT_BUILD_${component} OFF CACHE BOOL "")
endforeach()
set(${_host_runtime}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")

unset(_host_runtime)
unset(_host_sanitizer_triple)
