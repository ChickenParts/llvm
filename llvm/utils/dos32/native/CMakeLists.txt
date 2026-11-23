# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

cmake_minimum_required(VERSION 3.20)
project(LLVMNativeDOS32 LANGUAGES C CXX ASM)

if(NOT CMAKE_C_COMPILER_ID STREQUAL "Clang" OR
   NOT CMAKE_CXX_COMPILER_ID STREQUAL "Clang" OR
   NOT CMAKE_ASM_COMPILER_ID STREQUAL "Clang")
  message(FATAL_ERROR "Use ClangDOS32.cmake to select the Clang cross toolchain")
endif()

get_filename_component(repo "${CMAKE_CURRENT_SOURCE_DIR}/../../../.." ABSOLUTE)
set(libc "${repo}/libc")
set(builtins "${repo}/compiler-rt/lib/builtins")
set(lld "${LLVM_TOOLS_DIR}/ld.lld")
set(objcopy "${LLVM_TOOLS_DIR}/llvm-objcopy")

add_library(dos32_flags INTERFACE)
target_compile_options(dos32_flags INTERFACE
  -march=i386 -Os -ffreestanding -fno-pic -fno-pie -fno-stack-protector
  -fno-asynchronous-unwind-tables
  $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions;-fno-rtti>)

add_library(dos32_runtime STATIC
  "${libc}/src/__support/OSUtil/baremetal/exit.cpp"
  "${libc}/src/__support/OSUtil/baremetal/io.cpp"
  "${libc}/src/__support/freelist.cpp"
  "${libc}/src/__support/freelist_heap.cpp"
  "${libc}/src/__support/freetrie.cpp"
  "${libc}/src/errno/libc_errno.cpp"
  "${libc}/src/stdio/baremetal/puts.cpp"
  "${libc}/src/stdio/baremetal/stdout.cpp"
  "${libc}/src/stdlib/_Exit.cpp"
  "${libc}/src/stdlib/baremetal/calloc.cpp"
  "${libc}/src/stdlib/baremetal/free.cpp"
  "${libc}/src/stdlib/baremetal/malloc.cpp"
  "${libc}/src/stdlib/baremetal/realloc.cpp"
  "${libc}/src/string/memcpy.cpp"
  "${libc}/src/string/memset.cpp"
  "${libc}/src/unistd/environ.cpp"
  "${libc}/startup/dos/start.cpp"
  "${builtins}/udivdi3.c"
  "${builtins}/udivmoddi4.c"
  "${libc}/src/__support/OSUtil/dos/io.cpp"
  "${libc}/src/__support/OSUtil/dos/stdio.cpp")
target_compile_features(dos32_runtime PRIVATE cxx_std_17)
target_compile_definitions(dos32_runtime PRIVATE
  LIBC_FULL_BUILD LIBC_COPT_PUBLIC_PACKAGING LIBC_NAMESPACE=__llvm_libc
  LIBC_ERRNO_MODE=LIBC_ERRNO_MODE_SHARED)
target_include_directories(dos32_runtime PRIVATE "${libc}")
target_link_libraries(dos32_runtime PRIVATE dos32_flags)

add_library(dos32_crt OBJECT "${libc}/startup/dos/start.S")
target_link_libraries(dos32_crt PRIVATE dos32_flags)
add_library(dos32_probe OBJECT probe.c)
target_include_directories(dos32_probe PRIVATE "${libc}/include")
target_link_libraries(dos32_probe PRIVATE dos32_flags)

set(elf "${CMAKE_CURRENT_BINARY_DIR}/native.elf")
set(payload "${CMAKE_CURRENT_BINARY_DIR}/native.bin")
set(image "${CMAKE_CURRENT_BINARY_DIR}/NATIVE.EXE")
set(script "${CMAKE_CURRENT_SOURCE_DIR}/payload.ld")
add_custom_command(OUTPUT "${elf}"
  BYPRODUCTS "${CMAKE_CURRENT_BINARY_DIR}/native.map"
  COMMAND "${lld}" -m elf_i386 -T "${script}"
          -Map "${CMAKE_CURRENT_BINARY_DIR}/native.map" -o "${elf}"
          $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:dos32_probe>
          "$<TARGET_FILE:dos32_runtime>"
  DEPENDS dos32_runtime dos32_crt dos32_probe "${script}"
          $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:dos32_probe> "${lld}"
  VERBATIM)
add_custom_command(OUTPUT "${payload}"
  COMMAND "${objcopy}" --output-target=binary "${elf}" "${payload}"
  DEPENDS "${elf}" "${objcopy}"
  VERBATIM)

set(bootstrap "${libc}/startup/dos/loader.S")
set(loader_object "${CMAKE_CURRENT_BINARY_DIR}/loader.o")
add_custom_command(OUTPUT "${loader_object}"
  COMMAND "${CMAKE_ASM_COMPILER}" --target=i386-unknown-none-elf -march=i386
          "-DDOS32_PAYLOAD=\"${payload}\"" -c "${bootstrap}" -o "${loader_object}"
  DEPENDS "${payload}" "${bootstrap}" "${libc}/startup/dos/startup.h"
  VERBATIM)
add_custom_command(OUTPUT "${image}"
  COMMAND "${lld}" -m elf_i386 --oformat=binary --image-base=0 -Ttext=0
          -e dos32_mz_header -o "${image}" "${loader_object}"
  DEPENDS "${loader_object}" "${lld}"
  VERBATIM)
add_custom_target(dos32_native ALL DEPENDS "${image}")
