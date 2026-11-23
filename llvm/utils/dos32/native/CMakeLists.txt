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

find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(hdrgen "${libc}/utils/hdrgen")
file(GLOB hdrgen_sources CONFIGURE_DEPENDS "${hdrgen}/hdrgen/*.py")
set(sdk_headers "${CMAKE_CURRENT_BINARY_DIR}/include")

# Generate the public declarations for the entrypoints built below.
function(add_dos32_header name)
  set(output "${sdk_headers}/${name}.h")
  set(spec "${libc}/include/${name}.yaml")
  set(entrypoints ${ARGN})
  list(TRANSFORM entrypoints PREPEND "--entry-point=")
  add_custom_command(OUTPUT "${output}"
    COMMAND "${CMAKE_COMMAND}" -E env PYTHONDONTWRITEBYTECODE=1
            "${Python3_EXECUTABLE}" "${hdrgen}/main.py"
            --output "${output}" --depfile "${output}.d"
            --write-if-changed "${spec}" ${entrypoints}
    DEPENDS "${spec}" "${hdrgen}/main.py" ${hdrgen_sources}
    DEPFILE "${output}.d"
    VERBATIM)
  install(FILES "${output}" DESTINATION lib/dos32/include)
  set(public_headers ${public_headers} "${output}" PARENT_SCOPE)
endfunction()

add_dos32_header(errno)
add_dos32_header(stdio puts)
add_dos32_header(stdlib _Exit atexit calloc exit free malloc realloc)
add_custom_target(dos32_headers ALL DEPENDS ${public_headers})

add_library(dos32_flags INTERFACE)
target_compile_options(dos32_flags INTERFACE
  -march=i386 -Os -ffreestanding -fno-pic -fno-pie -fno-stack-protector
  -fno-asynchronous-unwind-tables
  $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions;-fno-rtti>)

add_library(dos32_runtime STATIC
  "${libc}/src/__support/CPP/new.cpp"
  "${libc}/src/__support/OSUtil/baremetal/exit.cpp"
  "${libc}/src/__support/OSUtil/baremetal/io.cpp"
  "${libc}/src/__support/freelist.cpp"
  "${libc}/src/__support/freelist_heap.cpp"
  "${libc}/src/__support/freetrie.cpp"
  "${libc}/src/errno/libc_errno.cpp"
  "${libc}/src/errno/program_invocation_name.cpp"
  "${libc}/src/errno/program_invocation_short_name.cpp"
  "${libc}/src/stdio/baremetal/puts.cpp"
  "${libc}/src/stdio/baremetal/stderr.cpp"
  "${libc}/src/stdio/baremetal/stdin.cpp"
  "${libc}/src/stdio/baremetal/stdout.cpp"
  "${libc}/src/stdlib/_Exit.cpp"
  "${libc}/src/stdlib/atexit.cpp"
  "${libc}/src/stdlib/exit.cpp"
  "${libc}/src/stdlib/baremetal/calloc.cpp"
  "${libc}/src/stdlib/baremetal/free.cpp"
  "${libc}/src/stdlib/baremetal/malloc.cpp"
  "${libc}/src/stdlib/baremetal/realloc.cpp"
  "${libc}/src/string/memcpy.cpp"
  "${libc}/src/string/memset.cpp"
  "${libc}/src/unistd/environ.cpp"
  "${libc}/startup/baremetal/fini.cpp"
  "${libc}/startup/baremetal/init.cpp"
  "${libc}/startup/dos/start.cpp"
  "${builtins}/udivdi3.c"
  "${builtins}/udivmoddi4.c"
  "${libc}/src/__support/OSUtil/dos/io.cpp"
  "${libc}/src/__support/OSUtil/dos/stdio.cpp")
target_compile_features(dos32_runtime PRIVATE cxx_std_17)
target_compile_definitions(dos32_runtime PRIVATE
  LIBC_FULL_BUILD LIBC_COPT_PUBLIC_PACKAGING LIBC_NAMESPACE=__llvm_libc
  LIBC_ERRNO_MODE=LIBC_ERRNO_MODE_SHARED
  LIBC_THREAD_MODE=LIBC_THREAD_MODE_SINGLE)
target_include_directories(dos32_runtime PRIVATE "${libc}")
target_link_libraries(dos32_runtime PRIVATE dos32_flags)

add_library(dos32_crt OBJECT "${libc}/startup/dos/start.S")
target_link_libraries(dos32_crt PRIVATE dos32_flags)
add_library(dos32_loader OBJECT "${libc}/startup/dos/loader.S")
target_link_libraries(dos32_loader PRIVATE dos32_flags)
set(script "${CMAKE_CURRENT_SOURCE_DIR}/payload.ld")

function(add_dos32_image target name source)
  add_library(${target}_objects OBJECT ${source})
  add_dependencies(${target}_objects dos32_headers)
  target_include_directories(${target}_objects PRIVATE "${sdk_headers}"
                                                       "${libc}/include")
  target_link_libraries(${target}_objects PRIVATE dos32_flags)
  set(image "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  set(map "${CMAKE_CURRENT_BINARY_DIR}/${target}.map")
  add_custom_command(OUTPUT "${image}"
    BYPRODUCTS "${map}"
    COMMAND "${lld}" -m elf_i386 --oformat=binary -T "${script}"
            -Map "${map}" -o "${image}"
            $<TARGET_OBJECTS:dos32_loader>
            $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:${target}_objects>
            "$<TARGET_FILE:dos32_runtime>"
    DEPENDS dos32_runtime dos32_loader dos32_crt ${target}_objects "${script}"
            $<TARGET_OBJECTS:dos32_loader>
            $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:${target}_objects> "${lld}"
    VERBATIM)
  add_custom_target(${target} ALL DEPENDS "${image}")
endfunction()

add_dos32_image(dos32_native NATIVE.EXE probe.c)
add_dos32_image(dos32_child CHILD.EXE child.c)
add_dependencies(dos32_native dos32_child)

# Install with the compiler resource directory as CMAKE_INSTALL_PREFIX.
install(TARGETS dos32_runtime ARCHIVE DESTINATION lib/dos32)
install(FILES $<TARGET_OBJECTS:dos32_crt> DESTINATION lib/dos32 RENAME crt0.o)
install(FILES $<TARGET_OBJECTS:dos32_loader> DESTINATION lib/dos32 RENAME loader.o)
install(FILES "${script}" DESTINATION lib/dos32 RENAME dos32.ld)
install(FILES "${libc}/include/__llvm-libc-common.h"
        DESTINATION lib/dos32/include)
install(DIRECTORY "${libc}/include/llvm-libc-macros"
                  "${libc}/include/llvm-libc-types"
        DESTINATION lib/dos32/include FILES_MATCHING PATTERN "*.h")
