# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

include(ExternalProject)

set(dos32_toolchain "${CMAKE_CURRENT_LIST_DIR}/ClangDOS32.cmake")
set(dos32_runtime_build "${CMAKE_CURRENT_BINARY_DIR}/runtimes")
set(dos32_builtin_build "${CMAKE_CURRENT_BINARY_DIR}/builtins")
set(dos32_builtins "${dos32_builtin_build}/lib/generic/libclang_rt.builtins-i386.a")

ExternalProject_Add(dos32_compiler_rt
  SOURCE_DIR "${repo}/compiler-rt/lib/builtins"
  BINARY_DIR "${dos32_builtin_build}"
  CMAKE_ARGS
    "-DCMAKE_TOOLCHAIN_FILE=${dos32_toolchain}"
    "-DLLVM_TOOLS_DIR=${LLVM_TOOLS_DIR}"
    "-DCMAKE_C_FLAGS=-march=i386 -ffreestanding -fno-stack-protector -fno-pic -fno-pie"
    "-DCMAKE_ASM_FLAGS=-march=i386"
    "-DCMAKE_LINKER=${lld}"
    -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON
    -DCOMPILER_RT_BAREMETAL_BUILD=ON
    -DCOMPILER_RT_BUILTINS_ENABLE_PIC=OFF
    -DCOMPILER_RT_EXCLUDE_ATOMIC_BUILTIN=OFF
    -DCOMPILER_RT_INCLUDE_TESTS=OFF
  BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --target builtins
  BUILD_BYPRODUCTS "${dos32_builtins}"
  BUILD_ALWAYS ON
  INSTALL_COMMAND "")

set(dos32_cxx_flags
    "-march=i386 -nostdlibinc -isystem \"${sdk_headers}\" -isystem \"${libc}/include\"")
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  string(APPEND dos32_cxx_flags
    " -DLIBC_TARGET_OS_IS_DOS32 -femulated-tls -I\"${CMAKE_CURRENT_LIST_DIR}/threads/include\"")
endif()
set(dos32_cxx_archives
    "${dos32_runtime_build}/lib/libc++.a"
    "${dos32_runtime_build}/lib/libc++abi.a"
    "${dos32_runtime_build}/lib/libunwind.a")
ExternalProject_Add(dos32_cxx
  SOURCE_DIR "${repo}/runtimes"
  BINARY_DIR "${dos32_runtime_build}"
  DEPENDS dos32_headers
  LIST_SEPARATOR "|"
  CMAKE_ARGS
    "-DCMAKE_TOOLCHAIN_FILE=${dos32_toolchain}"
    "-DLLVM_TOOLS_DIR=${LLVM_TOOLS_DIR}"
    "-DCMAKE_C_FLAGS=${dos32_cxx_flags}"
    "-DCMAKE_CXX_FLAGS=${dos32_cxx_flags}"
    -DCMAKE_BUILD_TYPE=Release
    "-DLLVM_ENABLE_RUNTIMES=libunwind|libcxxabi|libcxx"
    -DLLVM_INCLUDE_TESTS=OFF
    -DRUNTIMES_USE_LIBC=llvm-libc
    -DLIBCXX_ENABLE_SHARED=OFF
    -DLIBCXX_ENABLE_THREADS=${DOS32_ENABLE_COOPERATIVE_THREADS}
    -DLIBCXX_HAS_DOS32_THREAD_API=${DOS32_ENABLE_COOPERATIVE_THREADS}
    -DLIBCXX_ENABLE_MONOTONIC_CLOCK=ON
    -DLIBCXX_ENABLE_FILESYSTEM=OFF
    -DLIBCXX_ENABLE_LOCALIZATION=ON
    -DLIBCXX_ENABLE_WIDE_CHARACTERS=OFF
    -DLIBCXX_ENABLE_RANDOM_DEVICE=OFF
    -DLIBCXX_ENABLE_TIME_ZONE_DATABASE=OFF
    -DLIBCXX_USE_COMPILER_RT=ON
    -DLIBCXXABI_ENABLE_SHARED=OFF
    -DLIBCXXABI_ENABLE_THREADS=${DOS32_ENABLE_COOPERATIVE_THREADS}
    -DLIBCXXABI_HAS_PTHREAD_LIB=OFF
    -DLIBCXXABI_BAREMETAL=ON
    -DLIBCXXABI_USE_LLVM_UNWINDER=ON
    -DLIBCXXABI_USE_COMPILER_RT=ON
    -DLIBUNWIND_ENABLE_SHARED=OFF
    -DLIBUNWIND_ENABLE_THREADS=OFF
    -DLIBUNWIND_IS_BAREMETAL=ON
    -DLIBUNWIND_USE_COMPILER_RT=ON
  BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR>
                --target cxx_static cxxabi_static unwind_static
  BUILD_BYPRODUCTS ${dos32_cxx_archives}
  BUILD_ALWAYS ON
  INSTALL_COMMAND "")

install(FILES "${dos32_builtins}" ${dos32_cxx_archives} DESTINATION lib/dos32)
install(FILES "${dos32_builtins}" DESTINATION lib/dos32 RENAME I386.A)
foreach(library IN ITEMS libc libm)
  install(FILES "${CMAKE_CURRENT_LIST_DIR}/archive-alias.ld"
          DESTINATION lib/dos32 RENAME "${library}.a")
endforeach()
install(FILES "${dos32_runtime_build}/lib/libc++.a" DESTINATION lib/dos32
        RENAME LIBCXX.A)
install(FILES "${dos32_runtime_build}/lib/libc++abi.a" DESTINATION lib/dos32
        RENAME LIBCXXAB.A)
install(FILES "${dos32_runtime_build}/lib/libunwind.a" DESTINATION lib/dos32
        RENAME UNWIND.A)
install(DIRECTORY "${dos32_runtime_build}/include/c++"
        DESTINATION lib/dos32/include)
