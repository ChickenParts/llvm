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
add_custom_target(kernel-sound279-model-tests
  COMMAND "${RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-model-test.rb"
  COMMAND "${RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/sound279-alias-model-test.rb"
  COMMAND "${RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/sound279-queue-model-test.rb"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-model.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-model-test.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-alias-model.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-alias-model-test.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-queue-model.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-queue-model-test.rb"
  VERBATIM)
set(NEXT_CONFIG_GENERATED_DIR "" CACHE PATH "Verified outputs of original installed yacc/lex")
if(NOT NEXT_CONFIG_GENERATED_DIR)
  find_program(NEXT_YACC NAMES byacc bison REQUIRED)
  find_program(FLEX flex REQUIRED)
endif()
set(clang "${NEXT_TOOLCHAIN_ROOT}/bin/clang")
add_custom_target(kernel-sound279-owner-state-test
  COMMAND "${clang}" -std=gnu89 -Wall -Wextra -Werror
    "-I${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state-test.c"
    -o "${CMAKE_BINARY_DIR}/sound279-owner-state-test"
  COMMAND "${CMAKE_BINARY_DIR}/sound279-owner-state-test"
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89
    -Wall -Wextra -Werror -ffreestanding -nostdinc
    "-I${CMAKE_CURRENT_SOURCE_DIR}" -c
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state.c"
    -o "${CMAKE_BINARY_DIR}/sound279-owner-state.m68k.o"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-owner-state-test.c"
  VERBATIM)
add_custom_target(kernel-sound279-wire-decode-test
  COMMAND "${clang}" -std=gnu89 -Wall -Wextra -Werror
    "-I${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode-test.c"
    -o "${CMAKE_BINARY_DIR}/sound279-wire-decode-test"
  COMMAND "${CMAKE_BINARY_DIR}/sound279-wire-decode-test"
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89
    -Wall -Wextra -Werror -ffreestanding -nostdinc
    "-I${CMAKE_CURRENT_SOURCE_DIR}" -c
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode.c"
    -o "${CMAKE_BINARY_DIR}/sound279-wire-decode.m68k.o"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-wire-decode-test.c"
  VERBATIM)
add_custom_target(kernel-sound279-lifecycle-test
  COMMAND "${clang}" -std=gnu89 -Wall -Wextra -Werror
    "-I${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle-test.c"
    -o "${CMAKE_BINARY_DIR}/sound279-lifecycle-test"
  COMMAND "${CMAKE_BINARY_DIR}/sound279-lifecycle-test"
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89
    -Wall -Wextra -Werror -ffreestanding -nostdinc
    "-I${CMAKE_CURRENT_SOURCE_DIR}" -c
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle.c"
    -o "${CMAKE_BINARY_DIR}/sound279-lifecycle.m68k.o"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/sound279-lifecycle-test.c"
  VERBATIM)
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
if(NEXT_CONFIG_GENERATED_DIR)
  set(generated_verifier "${CMAKE_CURRENT_SOURCE_DIR}/generated-config.rb")
  execute_process(COMMAND "${RUBY}" "${generated_verifier}"
    "${NEXT_MACH_ROOT}" "${NEXT_CONFIG_GENERATED_DIR}" RESULT_VARIABLE generated_status)
  if(NOT generated_status EQUAL 0)
    message(FATAL_ERROR "Original generator output verification failed")
  endif()
  add_custom_command(OUTPUT config/y.tab.c config/y.tab.h config/lex.yy.c
    COMMAND "${RUBY}" "${generated_verifier}" "${NEXT_MACH_ROOT}"
      "${NEXT_CONFIG_GENERATED_DIR}" "${CMAKE_BINARY_DIR}/config"
    DEPENDS "${generated_verifier}" "${NEXT_CONFIG_GENERATED_DIR}/receipt.json"
      "${NEXT_CONFIG_GENERATED_DIR}/y.tab.c" "${NEXT_CONFIG_GENERATED_DIR}/y.tab.h"
      "${NEXT_CONFIG_GENERATED_DIR}/lex.yy.c" "${config_root}/config.y" "${config_root}/config.l"
    VERBATIM)
else()
add_custom_command(OUTPUT config/y.tab.c config/y.tab.h
  COMMAND "${NEXT_YACC}" -y -d -o y.tab.c "${config_root}/config.y"
  DEPENDS "${config_root}/config.y" WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/config"
  VERBATIM)
add_custom_command(OUTPUT config/lex.yy.c
  COMMAND "${FLEX}" -o lex.yy.c "${config_root}/config.l"
  DEPENDS "${config_root}/config.l" WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/config"
  VERBATIM)
endif()
add_custom_target(kernel-config-parser DEPENDS config/y.tab.c config/y.tab.h config/lex.yy.c)
set(host_objects)
set(target_objects)
set(NEXT_CONFIG_C_FLAGS "" CACHE STRING "Explicit extra flags for the original M68k config generator")
separate_arguments(next_config_c_flags NATIVE_COMMAND "${NEXT_CONFIG_C_FLAGS}")
foreach(name main mkioconf mkmakefile mkglue mkheaders mkswapconf)
  set(parser_dependency config/y.tab.h)
  if(name STREQUAL "mkswapconf")
    set(parser_dependency)
  endif()
  add_custom_command(OUTPUT "config/${name}.o"
    COMMAND "${clang}" -std=gnu89 -O0 -fcommon -DCMU
      "-I${CMAKE_BINARY_DIR}/config" "-I${config_root}"
      -MD -MF "config/${name}.d"
      -c "${config_root}/${name}.c" -o "config/${name}.o"
    DEPENDS "${config_root}/${name}.c" "${config_root}/config.h" ${parser_dependency} "${clang}"
    DEPFILE "config/${name}.d"
    VERBATIM)
  list(APPEND host_objects "config/${name}.o")
  # Original config Makefile requests -bsd. The SDK implements that environment
  # with __STRICT_BSD__, including the genuine bsd_sprintf interface.
  add_custom_command(OUTPUT "config/${name}.m68k.o"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -O0 -fcommon -fno-builtin ${next_config_c_flags}
      -DCMU -D__STRICT_BSD__ "-I${CMAKE_BINARY_DIR}/config" "-I${config_root}"
      "-I${NEXT_MACH_ROOT}" "-isystem${NEXT_SYSROOT}/usr/include/ansi"
      "-isystem${NEXT_SYSROOT}/usr/include/bsd"
      -MD -MF "config/${name}.m68k.d"
      -c "${config_root}/${name}.c" -o "config/${name}.m68k.o"
    DEPENDS "${config_root}/${name}.c" "${config_root}/config.h" ${parser_dependency} "${clang}"
    DEPFILE "config/${name}.m68k.d"
    VERBATIM)
  list(APPEND target_objects "config/${name}.m68k.o")
endforeach()
# No host tool is linked or executed until native libc/API compatibility is qualified.
add_custom_target(kernel-config-host-objects DEPENDS ${host_objects})
foreach(name y.tab lex.yy)
  add_custom_command(OUTPUT "config/${name}.m68k.o"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -O0 -fcommon -fno-builtin ${next_config_c_flags}
      -DCMU -D__STRICT_BSD__ "-I${CMAKE_BINARY_DIR}/config" "-I${config_root}"
      "-I${NEXT_MACH_ROOT}" "-isystem${NEXT_SYSROOT}/usr/include/ansi"
      "-isystem${NEXT_SYSROOT}/usr/include/bsd"
      -MD -MF "config/${name}.m68k.d"
      -c "config/${name}.c" -o "config/${name}.m68k.o"
    DEPENDS "config/${name}.c" config/y.tab.h "${config_root}/config.h" "${clang}"
    DEPFILE "config/${name}.m68k.d"
    VERBATIM)
  list(APPEND target_objects "config/${name}.m68k.o")
endforeach()
add_custom_target(kernel-config-target-objects DEPENDS ${target_objects})
set(NEXT_CONFIG_LEX_ARCHIVE "" CACHE FILEPATH "Original M68k libl.a for config tool linking")
if(NEXT_CONFIG_LEX_ARCHIVE)
  if(NOT EXISTS "${NEXT_CONFIG_LEX_ARCHIVE}" OR IS_DIRECTORY "${NEXT_CONFIG_LEX_ARCHIVE}")
    message(FATAL_ERROR "NEXT_CONFIG_LEX_ARCHIVE must name the original libl.a")
  endif()
  add_custom_command(OUTPUT config/config.m68k
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      "--sysroot=${NEXT_SYSROOT}" "-fuse-ld=${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
      ${target_objects} "${NEXT_CONFIG_LEX_ARCHIVE}" -o config/config.m68k
    DEPENDS ${target_objects} "${NEXT_CONFIG_LEX_ARCHIVE}" "${clang}"
      "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
      "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    VERBATIM)
  add_custom_target(kernel-config-target DEPENDS config/config.m68k)
endif()
add_custom_command(OUTPUT objects/checksum_16.o
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -O0 -ffreestanding -fno-builtin
    -fno-stack-protector -fno-pic -fcommon -DKERNEL -DNeXT
    "-I${NEXT_MACH_ROOT}" -MD -MF objects/checksum_16.d
    -c "${NEXT_MACH_ROOT}/next/checksum_16.c" -o objects/checksum_16.o
  DEPENDS "${NEXT_MACH_ROOT}/next/checksum_16.c" "${clang}"
  DEPFILE objects/checksum_16.d VERBATIM)
add_custom_target(kernel-checksum-object DEPENDS objects/checksum_16.o)
message(STATUS "Kernel preparation targets: no kernel link or boot claim")
include(cmake/ReleaseObjects.cmake)
include(cmake/MigTool.cmake)
include(cmake/Assym.cmake)
include(cmake/Fpsp.cmake)
include(cmake/KernelLink.cmake)
