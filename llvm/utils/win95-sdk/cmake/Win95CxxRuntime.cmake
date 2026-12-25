# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
include("${CMAKE_CURRENT_LIST_DIR}/Win95RuntimeCommon.cmake")
set(LLVM_ENABLE_RUNTIMES "libunwind;libcxxabi;libcxx" CACHE STRING "")
foreach(runtime IN ITEMS LIBCXX LIBCXXABI LIBUNWIND)
  set(${runtime}_ENABLE_SHARED OFF CACHE BOOL "")
  set(${runtime}_ENABLE_STATIC ON CACHE BOOL "")
  set(${runtime}_USE_COMPILER_RT ON CACHE BOOL "")
  set(${runtime}_INCLUDE_TESTS OFF CACHE BOOL "")
  set(${runtime}_ENABLE_THREADS ON CACHE BOOL "")
  set(${runtime}_HAS_PTHREAD_LIB OFF CACHE BOOL "")
endforeach()
# Static-library try-compiles cannot validate link dependencies. The SDK
# explicitly owns compiler-rt atomics and does not contain POSIX libraries.
set(LIBCXX_HAS_ATOMIC_LIB OFF CACHE BOOL "")
set(LIBCXX_HAS_RT_LIB OFF CACHE BOOL "")
set(LIBCXXABI_HAS_C_LIB OFF CACHE BOOL "")
set(LIBUNWIND_HAS_DL_LIB OFF CACHE BOOL "")
set(LIBUNWIND_ENABLE_ASSERTIONS OFF CACHE BOOL "")
set(LIBUNWIND_ENABLE_WIN95_TLS ON CACHE BOOL "")
set(LIBCXXABI_ENABLE_WIN95_TLS ON CACHE BOOL "")
set(LIBCXXABI_USE_LLVM_UNWINDER ON CACHE BOOL "")
set(LIBCXX_CXX_ABI libcxxabi CACHE STRING "")
set(LIBCXX_HAS_WIN32_THREAD_API ON CACHE BOOL "")
set(LIBCXX_ENABLE_WIN95_RUNTIME ON CACHE BOOL "")
set(LIBCXX_INCLUDE_BENCHMARKS OFF CACHE BOOL "")
# Initial C-locale runtime. Filesystem and entropy remain separate until the
# legacy platform contracts are qualified.
set(LIBCXX_ENABLE_LOCALIZATION ON CACHE BOOL "")
set(LIBCXX_ENABLE_FILESYSTEM OFF CACHE BOOL "")
set(LIBCXX_ENABLE_RANDOM_DEVICE OFF CACHE BOOL "")
set(LIBCXX_ENABLE_WIDE_CHARACTERS ON CACHE BOOL "")
