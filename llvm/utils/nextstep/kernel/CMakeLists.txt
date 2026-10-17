cmake_minimum_required(VERSION 3.20)
project(NeXTMachKernelProbes LANGUAGES NONE)
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Use -G Ninja")
endif()
set(NEXT_MACH_ROOT "" CACHE PATH "Read-only mk-108.1 source")
set(NEXT_SYSROOT "" CACHE PATH "Read-only original NeXT SDK")
set(NEXT_TOOLCHAIN_ROOT "/mnt/build/llvm/metachicken-llvm" CACHE PATH "Shared compiler")
foreach(input NEXT_MACH_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN_ROOT)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must exist")
  endif()
  file(REAL_PATH "${${input}}" ${input})
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" output_root)
set(allowed_root "/mnt/build/llvm")
cmake_path(IS_PREFIX allowed_root "${output_root}" NORMALIZE allowed)
if(NOT allowed OR output_root STREQUAL allowed_root)
  message(FATAL_ERROR "Use a dedicated build below /mnt/build/llvm")
endif()
foreach(input NEXT_MACH_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN_ROOT)
  cmake_path(IS_PREFIX ${input} "${output_root}" NORMALIZE overlaps_input)
  cmake_path(IS_PREFIX output_root "${${input}}" NORMALIZE contains_input)
  if(overlaps_input OR contains_input)
    message(FATAL_ERROR "Build output overlaps read-only input ${input}")
  endif()
endforeach()
find_program(RUBY ruby REQUIRED)
find_program(BISON bison REQUIRED)
find_program(FLEX flex REQUIRED)
set(clang "${NEXT_TOOLCHAIN_ROOT}/bin/clang")
set(inventory "${CMAKE_CURRENT_SOURCE_DIR}/inventory.rb")
set(receipt "${CMAKE_BINARY_DIR}/source-inventory.json")
# Preserve the first receipt across incremental reconfiguration.
if(EXISTS "${receipt}")
  set(receipt_arguments --verify "${receipt}")
else()
  set(receipt_arguments --output "${receipt}")
endif()
execute_process(COMMAND "${RUBY}" "${inventory}" --source "${NEXT_MACH_ROOT}"
  ${receipt_arguments} RESULT_VARIABLE inventory_status)
if(NOT inventory_status EQUAL 0)
  message(FATAL_ERROR "Original-source inventory failed")
endif()
add_custom_target(kernel-source-identity ALL
  COMMAND "${RUBY}" "${inventory}" --source "${NEXT_MACH_ROOT}" --verify "${receipt}"
  VERBATIM)
set(config_root "${NEXT_MACH_ROOT}/src/config")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/config" "${CMAKE_BINARY_DIR}/objects")
add_custom_command(OUTPUT config/y.tab.c config/y.tab.h
  COMMAND "${BISON}" -y -d -o y.tab.c "${config_root}/config.y"
  DEPENDS "${config_root}/config.y" WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/config"
  VERBATIM)
add_custom_command(OUTPUT config/lex.yy.c
  COMMAND "${FLEX}" -o lex.yy.c "${config_root}/config.l"
  DEPENDS "${config_root}/config.l" WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/config"
  VERBATIM)
add_custom_target(kernel-config-parser DEPENDS config/y.tab.c config/y.tab.h config/lex.yy.c)
set(host_objects)
foreach(name main mkioconf mkmakefile mkglue mkheaders mkswapconf)
  set(parser_dependency config/y.tab.h)
  if(name STREQUAL "mkswapconf")
    set(parser_dependency)
  endif()
  add_custom_command(OUTPUT "config/${name}.o"
    COMMAND "${clang}" -std=gnu89 -O0 -fcommon -DCMU
      "-I${CMAKE_BINARY_DIR}/config" "-I${config_root}"
      -c "${config_root}/${name}.c" -o "config/${name}.o"
    DEPENDS "${config_root}/${name}.c" "${config_root}/config.h" ${parser_dependency}
    VERBATIM)
  list(APPEND host_objects "config/${name}.o")
endforeach()
# No host tool is linked or executed until native libc/API compatibility is qualified.
add_custom_target(kernel-config-host-objects DEPENDS ${host_objects})
add_custom_command(OUTPUT objects/checksum_16.o
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -O0 -ffreestanding -fno-builtin
    -fno-stack-protector -fno-pic -fcommon -DKERNEL -DNeXT
    "-I${NEXT_MACH_ROOT}" -MD -MF objects/checksum_16.d
    -c "${NEXT_MACH_ROOT}/next/checksum_16.c" -o objects/checksum_16.o
  DEPENDS "${NEXT_MACH_ROOT}/next/checksum_16.c" "${clang}"
  DEPFILE objects/checksum_16.d VERBATIM)
add_custom_target(kernel-checksum-object DEPENDS objects/checksum_16.o)
message(STATUS "Probes only: no generated RELEASE configuration, kernel link or boot claim")
