cmake_minimum_required(VERSION 3.20)

project(NeXTStandaloneAndROM LANGUAGES NONE)

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "This external project requires -G Ninja")
endif()

set(NEXT_MACH_ROOT "" CACHE PATH "Read-only NeXTMach mk-108.1 source root")
set(NEXT_ROM_ROOT "" CACHE PATH "Read-only NeXTROM source root")
set(NEXT_LIBC_ROOT "" CACHE PATH "Read-only NeXTSrc libc-34.1/libc source root")
set(NEXT_SYSROOT "" CACHE PATH "Read-only NeXTSTEP 3.1 SDK root")
set(NEXT_TOOLCHAIN_ROOT "" CACHE PATH "Read-only maintained LLVM toolchain root")
set(NEXT_CLANG "${NEXT_TOOLCHAIN_ROOT}/bin/clang" CACHE FILEPATH "Target Clang")
set(NEXT_LINKER "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld" CACHE FILEPATH "Mach-O linker")
set(NEXT_LLVM_AR "${NEXT_TOOLCHAIN_ROOT}/bin/llvm-ar" CACHE FILEPATH "LLVM archiver")
set(NEXT_LLVM_NM "${NEXT_TOOLCHAIN_ROOT}/bin/llvm-nm" CACHE FILEPATH "LLVM symbol inspector")
include(cmake/OptimizationProfile.cmake)

foreach(variable NEXT_MACH_ROOT NEXT_ROM_ROOT NEXT_LIBC_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN_ROOT)
  if(NOT IS_DIRECTORY "${${variable}}")
    message(FATAL_ERROR "${variable} must name an existing directory")
  endif()
  file(REAL_PATH "${${variable}}" ${variable})
endforeach()
foreach(variable NEXT_CLANG NEXT_LINKER NEXT_LLVM_AR NEXT_LLVM_NM)
  if(NOT EXISTS "${${variable}}" OR IS_DIRECTORY "${${variable}}")
    message(FATAL_ERROR "${variable} must name an existing executable")
  endif()
  file(REAL_PATH "${${variable}}" ${variable}_REAL)
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" NEXT_OUTPUT)
file(REAL_PATH "/mnt/build/llvm" NEXT_ALLOWED_OUTPUT_ROOT)
cmake_path(IS_PREFIX NEXT_ALLOWED_OUTPUT_ROOT "${NEXT_OUTPUT}" NORMALIZE NEXT_OUTPUT_ALLOWED)
if(NOT NEXT_OUTPUT_ALLOWED OR NEXT_OUTPUT STREQUAL NEXT_ALLOWED_OUTPUT_ROOT)
  message(FATAL_ERROR "Use a dedicated build directory below /mnt/build/llvm")
endif()
foreach(input NEXT_MACH_ROOT NEXT_ROM_ROOT NEXT_LIBC_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN_ROOT
              NEXT_CLANG_REAL NEXT_LINKER_REAL NEXT_LLVM_AR_REAL NEXT_LLVM_NM_REAL)
  cmake_path(IS_PREFIX ${input} "${NEXT_OUTPUT}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX NEXT_OUTPUT "${${input}}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Build directory overlaps read-only input ${${input}}")
  endif()
endforeach()

find_program(NEXT_RUBY ruby REQUIRED)
set(NEXT_FIRMWARE_HELPER "${CMAKE_CURRENT_SOURCE_DIR}/lib/firmware.rb")
set(NEXT_STAND_C_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-standalone-c.rb")
set(NEXT_STAND_ASM_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-standalone-asm.rb")
set(NEXT_STAND_RUNTIME_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-standalone-runtime.rb")
set(NEXT_PRELOAD_CHECKER "${CMAKE_CURRENT_SOURCE_DIR}/lib/check-preload.rb")
set(NEXT_ROM_C_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-rom-c.rb")
set(NEXT_ROM_ASM_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-rom-asm.rb")
set(NEXT_ROM_ASM_UNITS_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/lib/prepare-rom-asm-units.rb")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_STAND_RUNTIME_ADAPTER}" compiler-rt-builtins
          --clang "${NEXT_CLANG}" --llvm-nm "${NEXT_LLVM_NM}"
          --toolchain-root "${NEXT_TOOLCHAIN_ROOT}"
  RESULT_VARIABLE compiler_rt_status
  OUTPUT_VARIABLE NEXT_COMPILER_RT_BUILTINS
  OUTPUT_STRIP_TRAILING_WHITESPACE
  ERROR_VARIABLE compiler_rt_error)
if(NOT compiler_rt_status EQUAL 0 OR NOT EXISTS "${NEXT_COMPILER_RT_BUILTINS}")
  message(FATAL_ERROR "Could not resolve M68k compiler-rt builtins: ${compiler_rt_error}")
endif()
file(REAL_PATH "${NEXT_COMPILER_RT_BUILTINS}" NEXT_COMPILER_RT_BUILTINS)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_MACH_ROOT}/stand/Makefile"
  "${NEXT_MACH_ROOT}/stand/bootvers.c"
  "${NEXT_MACH_ROOT}/stand/diagvers.c"
  "${NEXT_ROM_ROOT}/conf/RELEASE040"
  "${NEXT_ROM_ROOT}/conf/files"
  "${NEXT_ROM_ROOT}/conf/files.next"
  "${NEXT_LIBC_ROOT}/next/ansi/Makefile"
  "${NEXT_LIBC_ROOT}/next/ansi/memcpy.s"
  "${NEXT_STAND_RUNTIME_ADAPTER}"
  "${NEXT_STAND_C_ADAPTER}"
  "${NEXT_STAND_ASM_ADAPTER}"
  "${NEXT_PRELOAD_CHECKER}"
  "${NEXT_ROM_C_ADAPTER}"
  "${NEXT_ROM_ASM_ADAPTER}"
  "${NEXT_ROM_ASM_UNITS_ADAPTER}"
  "${NEXT_FIRMWARE_HELPER}"
  "${NEXT_CLANG_REAL}"
  "${NEXT_LLVM_NM_REAL}")
set(NEXT_STAND_MANIFEST "${CMAKE_BINARY_DIR}/manifests/standalone.json")
set(NEXT_ROM_MANIFEST "${CMAKE_BINARY_DIR}/manifests/RELEASE040.json")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/manifests")

execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" standalone-manifest
          --mach-root "${NEXT_MACH_ROOT}" --output "${NEXT_STAND_MANIFEST}"
          --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
  RESULT_VARIABLE stand_manifest_status
  ERROR_VARIABLE stand_manifest_error)
if(NOT stand_manifest_status EQUAL 0)
  message(FATAL_ERROR "Could not construct standalone source manifest: ${stand_manifest_error}")
endif()
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" release-manifest
          --release "${NEXT_ROM_ROOT}/conf/RELEASE040"
          --files "${NEXT_ROM_ROOT}/conf/files"
          --files-next "${NEXT_ROM_ROOT}/conf/files.next"
          --rom-root "${NEXT_ROM_ROOT}" --output "${NEXT_ROM_MANIFEST}"
  RESULT_VARIABLE rom_manifest_status
  ERROR_VARIABLE rom_manifest_error)
if(NOT rom_manifest_status EQUAL 0)
  message(FATAL_ERROR "Could not construct RELEASE040 source manifest: ${rom_manifest_error}")
endif()
file(READ "${NEXT_STAND_MANIFEST}" stand_manifest_json)
file(READ "${NEXT_ROM_MANIFEST}" rom_manifest_json)
string(JSON NEXT_BOOT_ADDRESS GET "${stand_manifest_json}" boot_text_address)
string(JSON NEXT_DIAG_ADDRESS GET "${stand_manifest_json}" diagnostics_text_address)
string(JSON NEXT_RELEASE_RELOC GET "${rom_manifest_json}" release makeoptions RELOC)
string(JSON stand_boot_count LENGTH "${stand_manifest_json}" boot_sources)
string(JSON stand_diag_count LENGTH "${stand_manifest_json}" diagnostics_sources)
string(JSON stand_startup_count LENGTH "${stand_manifest_json}" startup_sources)
string(JSON stand_libsa_count LENGTH "${stand_manifest_json}" libsa_sources)
string(JSON stand_libsa_object_count LENGTH "${stand_manifest_json}" libsa_objects)
string(JSON rom_source_count LENGTH "${rom_manifest_json}" sources)

set(NEXT_TARGET_FLAGS
  --target=m68k-next-nextstep
  "--sysroot=${NEXT_SYSROOT}"
  -mcpu=M68040
  -std=gnu89
  "${NEXT_OPTIMIZATION_FLAG}"
  -ffreestanding
  -fcommon
  -fwritable-strings
  -fno-builtin
  -fno-stack-protector
  -fno-pic
  -fno-unwind-tables
  -fno-asynchronous-unwind-tables
  -msoft-float
  -Wno-extra-tokens
  -Wno-error=return-mismatch
  -Wno-error=int-conversion
  -Wno-error=incompatible-pointer-types
  -Wno-error=incompatible-function-pointer-types)

set(NEXT_STAND_DEFINES -DSUN_NFS -DSTANDALONE -DMONITOR)
set(NEXT_STAND_INCLUDES "${NEXT_MACH_ROOT}" "${NEXT_MACH_ROOT}/mon")

function(next_make_object out_variable group source_relative)
  set(source "${NEXT_MACH_ROOT}/${source_relative}")
  if(NOT EXISTS "${source}")
    message(FATAL_ERROR "Missing standalone source ${source}")
  endif()
  get_filename_component(object_name "${source_relative}" NAME)
  string(REGEX REPLACE "\\.[^.]+$" ".o" object_name "${object_name}")
  set(object "${CMAKE_BINARY_DIR}/standalone/obj/${group}/${object_name}")
  get_filename_component(object_directory "${object}" DIRECTORY)
  set(compile_flags ${NEXT_TARGET_FLAGS})
  foreach(directory IN LISTS NEXT_STAND_INCLUDES)
    list(APPEND compile_flags "-I${directory}")
  endforeach()
  list(APPEND compile_flags ${NEXT_STAND_DEFINES})
  if(source_relative MATCHES "^stand/(en|sys|diagnostics)\\.c$")
    set(original_source "${source}")
    get_filename_component(original_directory "${original_source}" DIRECTORY)
    set(source "${CMAKE_BINARY_DIR}/standalone/generated/${source_relative}")
    add_custom_command(
      OUTPUT "${source}" "${source}.provenance.json"
      COMMAND "${NEXT_RUBY}" "${NEXT_STAND_C_ADAPTER}"
              --mach-root "${NEXT_MACH_ROOT}" --source "${original_source}"
              --output "${source}" --provenance "${source}.provenance.json"
      DEPENDS "${original_source}" "${NEXT_STAND_C_ADAPTER}"
      VERBATIM
      COMMENT "Preparing pinned standalone C source ${source_relative}")
    list(APPEND compile_flags "-iquote${original_directory}")
  endif()
  if(source_relative MATCHES "\\.s$")
    set(original_source "${source}")
    get_filename_component(stem "${source_relative}" NAME_WE)
    set(stage_directory "${CMAKE_BINARY_DIR}/standalone/generated/assembly/${stem}")
    set(source "${stage_directory}/${stem}.translated.s")
    add_custom_command(
      OUTPUT "${source}" "${stage_directory}/stage-receipt.json"
      COMMAND "${NEXT_RUBY}" "${NEXT_STAND_ASM_ADAPTER}" --translate-only
              --unit "${source_relative}" --mach-root "${NEXT_MACH_ROOT}"
              --sysroot "${NEXT_SYSROOT}" --clang "${NEXT_CLANG}"
              --output-dir "${stage_directory}"
      DEPENDS "${original_source}" "${NEXT_STAND_ASM_ADAPTER}"
              "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
              "${NEXT_MACH_ROOT}/stand/Makefile" "${NEXT_MACH_ROOT}/next/trap.h"
              "${NEXT_MACH_ROOT}/next/cframe.h" "${NEXT_MACH_ROOT}/sys/features.h"
      VERBATIM
      COMMENT "Translating pinned standalone assembly ${source_relative}")
    set_property(GLOBAL APPEND PROPERTY NEXT_STAND_TRANSLATED_SOURCES "${source}")
    add_custom_command(
      OUTPUT "${object}"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${object_directory}"
      COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
              "${NEXT_OPTIMIZATION_FLAG}"
              -x assembler -c "${source}" -o "${object}"
      DEPENDS "${source}" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
      VERBATIM
      COMMENT "Assembling translated NeXTMach ${source_relative}")
    set(${out_variable} "${object}" PARENT_SCOPE)
    return()
  endif()
  add_custom_command(
    OUTPUT "${object}"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${object_directory}"
    COMMAND "${NEXT_CLANG}" ${compile_flags} -MD -MT "${object}" -MF "${object}.d"
            -c "${source}" -o "${object}"
    DEPENDS "${source}" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
    DEPFILE "${object}.d"
    VERBATIM
    COMMENT "Compiling NeXTMach ${source_relative} at ${NEXT_OPTIMIZATION_FLAG}")
  set(${out_variable} "${object}" PARENT_SCOPE)
endfunction()

set(stand_boot_objects)
set(stand_diagnostics_objects)
set(stand_libsa_objects)
set(stand_startup_objects)
foreach(index RANGE 0 ${stand_boot_count})
  if(index LESS stand_boot_count)
    string(JSON source GET "${stand_manifest_json}" boot_sources ${index})
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_MACH_ROOT}/${source}")
    next_make_object(object boot "${source}")
    list(APPEND stand_boot_objects "${object}")
  endif()
endforeach()
foreach(index RANGE 0 ${stand_diag_count})
  if(index LESS stand_diag_count)
    string(JSON source GET "${stand_manifest_json}" diagnostics_sources ${index})
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_MACH_ROOT}/${source}")
    next_make_object(object diagnostics "${source}")
    list(APPEND stand_diagnostics_objects "${object}")
  endif()
endforeach()
foreach(index RANGE 0 ${stand_startup_count})
  if(index LESS stand_startup_count)
    string(JSON source GET "${stand_manifest_json}" startup_sources ${index})
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_MACH_ROOT}/${source}")
    next_make_object(object common "${source}")
    list(APPEND stand_startup_objects "${object}")
  endif()
endforeach()
foreach(index RANGE 0 ${stand_libsa_count})
  if(index LESS stand_libsa_count)
    string(JSON source GET "${stand_manifest_json}" libsa_sources ${index})
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_MACH_ROOT}/${source}")
    next_make_object(object libsa "${source}")
    list(APPEND stand_libsa_objects "${object}")
  endif()
endforeach()

set(stand_libsa_archive "${CMAKE_BINARY_DIR}/standalone/lib/libsa.a")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/standalone/lib")
set(stand_archive_arguments)
foreach(object IN LISTS stand_libsa_objects)
  list(APPEND stand_archive_arguments --object "${object}")
endforeach()
add_custom_command(
  OUTPUT "${stand_libsa_archive}"
  COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" archive
          --archiver "${NEXT_LLVM_AR}" --archive "${stand_libsa_archive}"
          ${stand_archive_arguments}
  DEPENDS "${NEXT_FIRMWARE_HELPER}" "${NEXT_STAND_MANIFEST}"
          "${NEXT_LLVM_AR}" "${NEXT_LLVM_AR_REAL}" ${stand_libsa_objects}
  VERBATIM
  COMMENT "Archiving original standalone libsa members")

set(stand_memcpy_stage_dir "${CMAKE_BINARY_DIR}/standalone/generated/libc-memcpy")
set(stand_memcpy_preprocessed "${stand_memcpy_stage_dir}/memcpy.pp.s")
set(stand_memcpy_depfile "${stand_memcpy_stage_dir}/memcpy.d")
set(stand_memcpy_translated "${stand_memcpy_stage_dir}/memcpy.translated.s")
set(stand_memcpy_provenance "${stand_memcpy_stage_dir}/memcpy.provenance.json")
set(stand_memcpy_object "${CMAKE_BINARY_DIR}/standalone/obj/runtime/memcpy.o")
get_filename_component(stand_memcpy_object_directory "${stand_memcpy_object}" DIRECTORY)
add_custom_command(
  OUTPUT "${stand_memcpy_preprocessed}" "${stand_memcpy_depfile}"
         "${stand_memcpy_translated}" "${stand_memcpy_provenance}"
  COMMAND "${NEXT_RUBY}" "${NEXT_STAND_RUNTIME_ADAPTER}" prepare-memcpy
          --libc-root "${NEXT_LIBC_ROOT}" --sysroot "${NEXT_SYSROOT}"
          --clang "${NEXT_CLANG}" --output-dir "${stand_memcpy_stage_dir}"
  DEPENDS "${NEXT_STAND_RUNTIME_ADAPTER}" "${NEXT_STAND_ASM_ADAPTER}"
          "${NEXT_LIBC_ROOT}/next/ansi/Makefile"
          "${NEXT_LIBC_ROOT}/next/ansi/memcpy.s"
          "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
  VERBATIM
  COMMENT "Preprocessing and translating original NeXTSrc memcpy.s")
add_custom_command(
  OUTPUT "${stand_memcpy_object}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${stand_memcpy_object_directory}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
          "${NEXT_OPTIMIZATION_FLAG}"
          -x assembler -c "${stand_memcpy_translated}" -o "${stand_memcpy_object}"
  DEPENDS "${stand_memcpy_translated}" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
  VERBATIM
  COMMENT "Assembling original standalone memcpy implementation")

find_program(NEXT_GIT git REQUIRED)
execute_process(
  COMMAND "${NEXT_GIT}" -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse --verify "HEAD^{commit}"
  RESULT_VARIABLE NEXT_OVERLAY_GIT_STATUS
  OUTPUT_VARIABLE NEXT_LLVM_OVERLAY_GIT
  ERROR_VARIABLE NEXT_OVERLAY_GIT_ERROR
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT NEXT_OVERLAY_GIT_STATUS EQUAL 0)
  message(FATAL_ERROR "Could not derive LLVM overlay Git revision: ${NEXT_OVERLAY_GIT_ERROR}")
endif()
if(NOT NEXT_LLVM_OVERLAY_GIT MATCHES "^[0-9a-f]+$")
  message(FATAL_ERROR "Malformed LLVM overlay Git revision: ${NEXT_LLVM_OVERLAY_GIT}")
endif()
string(LENGTH "${NEXT_LLVM_OVERLAY_GIT}" NEXT_OVERLAY_GIT_LENGTH)
if(NOT NEXT_OVERLAY_GIT_LENGTH EQUAL 40)
  message(FATAL_ERROR "LLVM overlay Git revision must be a full 40-hex hash")
endif()

execute_process(
  COMMAND "${NEXT_GIT}" -C "${CMAKE_CURRENT_SOURCE_DIR}" status --porcelain --untracked-files=normal
  RESULT_VARIABLE NEXT_OVERLAY_STATUS_STATUS
  OUTPUT_VARIABLE NEXT_OVERLAY_STATUS_OUTPUT
  ERROR_VARIABLE NEXT_OVERLAY_STATUS_ERROR
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT NEXT_OVERLAY_STATUS_STATUS EQUAL 0)
  message(FATAL_ERROR "Could not determine LLVM overlay Git dirty state: ${NEXT_OVERLAY_STATUS_ERROR}")
endif()
if(NEXT_OVERLAY_STATUS_OUTPUT STREQUAL "")
  set(NEXT_LLVM_OVERLAY_DIRTY_ARGS)
else()
  set(NEXT_LLVM_OVERLAY_DIRTY_ARGS --dirty)
endif()

# Make Ninja reconfigure when the checked-out commit or its active ref changes.
execute_process(
  COMMAND "${NEXT_GIT}" -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse --git-path HEAD
  RESULT_VARIABLE NEXT_GIT_HEAD_PATH_STATUS
  OUTPUT_VARIABLE NEXT_GIT_HEAD_PATH
  ERROR_VARIABLE NEXT_GIT_HEAD_PATH_ERROR
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT NEXT_GIT_HEAD_PATH_STATUS EQUAL 0)
  message(FATAL_ERROR "Could not locate LLVM overlay Git HEAD: ${NEXT_GIT_HEAD_PATH_ERROR}")
endif()
if(NOT IS_ABSOLUTE "${NEXT_GIT_HEAD_PATH}")
  get_filename_component(NEXT_GIT_HEAD_PATH "${NEXT_GIT_HEAD_PATH}" ABSOLUTE
                         BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
endif()
if(NOT EXISTS "${NEXT_GIT_HEAD_PATH}")
  message(FATAL_ERROR "LLVM overlay Git HEAD is missing: ${NEXT_GIT_HEAD_PATH}")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_GIT_HEAD_PATH}")
execute_process(
  COMMAND "${NEXT_GIT}" -C "${CMAKE_CURRENT_SOURCE_DIR}" symbolic-ref --quiet HEAD
  RESULT_VARIABLE NEXT_GIT_HEAD_REF_STATUS
  OUTPUT_VARIABLE NEXT_GIT_HEAD_REF
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NEXT_GIT_HEAD_REF_STATUS EQUAL 0)
  execute_process(
    COMMAND "${NEXT_GIT}" -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse --git-path "${NEXT_GIT_HEAD_REF}"
    RESULT_VARIABLE NEXT_GIT_REF_PATH_STATUS
    OUTPUT_VARIABLE NEXT_GIT_REF_PATH
    ERROR_VARIABLE NEXT_GIT_REF_PATH_ERROR
    OUTPUT_STRIP_TRAILING_WHITESPACE)
  if(NOT NEXT_GIT_REF_PATH_STATUS EQUAL 0)
    message(FATAL_ERROR "Could not locate LLVM overlay Git ref: ${NEXT_GIT_REF_PATH_ERROR}")
  endif()
  if(NOT IS_ABSOLUTE "${NEXT_GIT_REF_PATH}")
    get_filename_component(NEXT_GIT_REF_PATH "${NEXT_GIT_REF_PATH}" ABSOLUTE
                           BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
  get_filename_component(NEXT_GIT_REF_DIRECTORY "${NEXT_GIT_REF_PATH}" DIRECTORY)
  while(NOT IS_DIRECTORY "${NEXT_GIT_REF_DIRECTORY}")
    get_filename_component(NEXT_GIT_REF_PARENT "${NEXT_GIT_REF_DIRECTORY}" DIRECTORY)
    if(NEXT_GIT_REF_PARENT STREQUAL NEXT_GIT_REF_DIRECTORY)
      break()
    endif()
    set(NEXT_GIT_REF_DIRECTORY "${NEXT_GIT_REF_PARENT}")
  endwhile()
  if(IS_DIRECTORY "${NEXT_GIT_REF_DIRECTORY}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_GIT_REF_DIRECTORY}")
  endif()
  if(EXISTS "${NEXT_GIT_REF_PATH}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${NEXT_GIT_REF_PATH}")
  endif()
endif()

function(next_make_version out_variable program)
  set(source "${NEXT_MACH_ROOT}/stand/${program}vers.c")
  if(program STREQUAL "diag")
    set(output_name "diagvers.c")
  else()
    set(output_name "${program}vers.c")
  endif()
  set(output "${CMAKE_BINARY_DIR}/standalone/generated/${output_name}")
  add_custom_command(
    OUTPUT "${output}"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_BINARY_DIR}/standalone/generated"
    COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" version-source
            --program "${program}" --input "${source}" --output "${output}"
            --git-revision "${NEXT_LLVM_OVERLAY_GIT}" ${NEXT_LLVM_OVERLAY_DIRTY_ARGS}
    DEPENDS "${NEXT_FIRMWARE_HELPER}" "${source}"
    VERBATIM
    COMMENT "Generating archived ${program} version source")
  set(${out_variable} "${output}" PARENT_SCOPE)
endfunction()

function(next_make_version_object out_variable program)
  next_make_version(version_source "${program}")
  string(REPLACE "/" "_" object_name "${program}vers.c")
  string(REGEX REPLACE "\\.c$" ".o" object_name "${object_name}")
  set(object "${CMAKE_BINARY_DIR}/standalone/obj/${program}/${object_name}")
  get_filename_component(object_directory "${object}" DIRECTORY)
  add_custom_command(
    OUTPUT "${object}"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${object_directory}"
    COMMAND "${NEXT_CLANG}" ${NEXT_TARGET_FLAGS} "-I${NEXT_MACH_ROOT}"
            "-I${NEXT_MACH_ROOT}/mon" ${NEXT_STAND_DEFINES}
            -MD -MT "${object}" -MF "${object}.d" -c "${version_source}" -o "${object}"
    DEPENDS "${version_source}" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
    DEPFILE "${object}.d"
    VERBATIM
    COMMENT "Compiling archived ${program} version source")
  set(${out_variable} "${object}" PARENT_SCOPE)
endfunction()

next_make_version_object(stand_boot_version_object boot)
next_make_version_object(stand_diag_version_object diag)

set(stand_boot "${CMAKE_BINARY_DIR}/standalone/bin/boot")
set(stand_diagnostics "${CMAKE_BINARY_DIR}/standalone/bin/diagnostics")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/standalone/bin")
set(NEXT_STAND_LINK_FLAGS
  --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" -mcpu=M68040
  -ffreestanding -msoft-float -nostdlib "-fuse-ld=${NEXT_LINKER}" -Wl,-preload)
add_custom_command(
  OUTPUT "${stand_boot}"
  COMMAND "${NEXT_CLANG}" ${NEXT_STAND_LINK_FLAGS}
          "-Wl,-segaddr,__TEXT,${NEXT_BOOT_ADDRESS}" -Wl,-e,_entry
          ${stand_startup_objects} ${stand_boot_objects}
          "${stand_boot_version_object}"
          "${stand_libsa_archive}"
          "${stand_memcpy_object}"
          "${NEXT_COMPILER_RT_BUILTINS}" -o "${stand_boot}"
  COMMAND "${NEXT_RUBY}" "${NEXT_PRELOAD_CHECKER}" --input "${stand_boot}"
          --text-address "${NEXT_BOOT_ADDRESS}" --entry _entry --nm "${NEXT_LLVM_NM}"
  DEPENDS "${NEXT_CLANG}" "${NEXT_CLANG_REAL}" "${NEXT_LINKER}" "${NEXT_LINKER_REAL}"
          "${NEXT_PRELOAD_CHECKER}" "${NEXT_LLVM_NM}" "${NEXT_LLVM_NM_REAL}"
          ${stand_startup_objects} ${stand_boot_objects}
          "${stand_boot_version_object}" "${stand_libsa_archive}"
          "${stand_memcpy_object}" "${NEXT_COMPILER_RT_BUILTINS}"
  VERBATIM
  COMMENT "Linking standalone boot at ${NEXT_BOOT_ADDRESS}")
add_custom_command(
  OUTPUT "${stand_diagnostics}"
  COMMAND "${NEXT_CLANG}" ${NEXT_STAND_LINK_FLAGS}
          "-Wl,-segaddr,__TEXT,${NEXT_DIAG_ADDRESS}" -Wl,-e,_entry
          ${stand_startup_objects} ${stand_diagnostics_objects}
          "${stand_diag_version_object}"
          "${stand_libsa_archive}"
          "${stand_memcpy_object}"
          "${NEXT_COMPILER_RT_BUILTINS}" -o "${stand_diagnostics}"
  COMMAND "${NEXT_RUBY}" "${NEXT_PRELOAD_CHECKER}" --input "${stand_diagnostics}"
          --text-address "${NEXT_DIAG_ADDRESS}" --entry _entry --nm "${NEXT_LLVM_NM}"
  DEPENDS "${NEXT_CLANG}" "${NEXT_CLANG_REAL}" "${NEXT_LINKER}" "${NEXT_LINKER_REAL}"
          "${NEXT_PRELOAD_CHECKER}" "${NEXT_LLVM_NM}" "${NEXT_LLVM_NM_REAL}"
          ${stand_startup_objects} ${stand_diagnostics_objects}
          "${stand_diag_version_object}" "${stand_libsa_archive}"
          "${stand_memcpy_object}" "${NEXT_COMPILER_RT_BUILTINS}"
  VERBATIM
  COMMENT "Linking standalone diagnostics at ${NEXT_DIAG_ADDRESS}")
add_custom_target(boot DEPENDS "${stand_boot}")
add_custom_target(diagnostics DEPENDS "${stand_diagnostics}")
add_custom_target(standalone-runtime DEPENDS "${stand_memcpy_object}")
add_custom_target(standalone-manifest DEPENDS "${NEXT_STAND_MANIFEST}")
get_property(stand_translated_sources GLOBAL PROPERTY NEXT_STAND_TRANSLATED_SOURCES)
add_custom_target(standalone-assembly-stage DEPENDS ${stand_translated_sources})

add_custom_target(helper-tests
  COMMAND "${CMAKE_COMMAND}"
          -P "${CMAKE_CURRENT_SOURCE_DIR}/test/optimization-profile_test.cmake"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/rom_asm_units_test.rb"
  COMMAND "${CMAKE_COMMAND}" -E env "NEXT_ROM_ROOT=${NEXT_ROM_ROOT}"
          "NEXT_MACH_ROOT=${NEXT_MACH_ROOT}" "NEXT_CLANG=${NEXT_CLANG}"
          "NEXT_TOOLCHAIN_ROOT=${NEXT_TOOLCHAIN_ROOT}"
          "NEXT_ROM_ASM_TEST_TMPDIR=${CMAKE_BINARY_DIR}/tests/rom-asm"
          "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/rom_asm_test.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/firmware_test.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/preload_test.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/test-standalone-asm.rb"
  COMMAND "${CMAKE_COMMAND}" -E env
          "NEXT_ROM_ROOT=${NEXT_ROM_ROOT}"
          "NEXT_MACH_ROOT=${NEXT_MACH_ROOT}"
          "NEXT_SYSROOT=${NEXT_SYSROOT}"
          "NEXT_CLANG=${NEXT_CLANG}"
          "NEXT_TOOLCHAIN_ROOT=${NEXT_TOOLCHAIN_ROOT}"
          "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/rom_c_test.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/rom_package_test.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/rom_capacity_test.rb"
  COMMAND "${CMAKE_COMMAND}" -E env "NEXT_MACH_ROOT=${NEXT_MACH_ROOT}"
          "NEXT_STANDALONE_C_TEST_TMPDIR=${CMAKE_BINARY_DIR}/tests"
          "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/test-standalone-c.rb"
  COMMAND "${CMAKE_COMMAND}" -E env
          "NEXT_LIBC_ROOT=${NEXT_LIBC_ROOT}"
          "NEXT_SYSROOT=${NEXT_SYSROOT}"
          "NEXT_CLANG=${NEXT_CLANG}"
          "NEXT_LLVM_NM=${NEXT_LLVM_NM}"
          "NEXT_TOOLCHAIN_ROOT=${NEXT_TOOLCHAIN_ROOT}"
          "NEXT_STANDALONE_RUNTIME_TEST_TMPDIR=${CMAKE_BINARY_DIR}/tests/standalone-runtime"
          "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test/standalone-runtime_test.rb"
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  VERBATIM)

set(rom_release "${NEXT_ROM_ROOT}/conf/RELEASE040")
set(rom_assym "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/assym.h")
set(rom_assym_provenance "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/assym.inputs.json")
set(rom_assym_ir "${rom_assym}.ll")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated")
add_custom_command(
  OUTPUT "${rom_assym}" "${rom_assym_provenance}" "${rom_assym_ir}"
  COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" generate-assym
          --clang "${NEXT_CLANG}" --sysroot "${NEXT_SYSROOT}"
          --mach-root "${NEXT_MACH_ROOT}" --rom-root "${NEXT_ROM_ROOT}"
          --release "${rom_release}" --output "${rom_assym}"
          --provenance "${rom_assym_provenance}"
  DEPENDS "${NEXT_FIRMWARE_HELPER}" "${rom_release}" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
          "${NEXT_ROM_ROOT}/sys/genassym.c"
  DEPFILE "${rom_assym}.d"
  VERBATIM
  COMMENT "Extracting RELEASE040 assym values from M68k LLVM IR")
add_custom_target(rom-assym DEPENDS "${rom_assym}")
add_custom_target(release040-host-manifest DEPENDS "${NEXT_ROM_MANIFEST}")

string(JSON rom_ident GET "${rom_manifest_json}" release ident)
string(JSON rom_capacity GET "${rom_manifest_json}" rom_capacity_bytes)
string(JSON rom_cpu GET "${rom_manifest_json}" release cpu)
string(JSON rom_define_count LENGTH "${rom_manifest_json}" defines)
set(rom_defines)
foreach(index RANGE 0 ${rom_define_count})
  if(index LESS rom_define_count)
    string(JSON define GET "${rom_manifest_json}" defines ${index})
    list(APPEND rom_defines "${define}")
  endif()
endforeach()
set(rom_objects)
set(rom_translated_units)
set(rom_spl "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/next/spl.h")
add_custom_command(
  OUTPUT "${rom_spl}" "${rom_spl}.json"
  COMMAND "${NEXT_RUBY}" "${NEXT_ROM_C_ADAPTER}"
          --rom-root "${NEXT_MACH_ROOT}" --source "${NEXT_MACH_ROOT}/next/spl.h"
          --output "${rom_spl}" --provenance "${rom_spl}.json"
  DEPENDS "${NEXT_MACH_ROOT}/next/spl.h" "${NEXT_ROM_C_ADAPTER}"
          "${NEXT_STAND_C_ADAPTER}" "${NEXT_STAND_ASM_ADAPTER}"
  VERBATIM)
set(rom_pot_header "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/pot/POT.h")
add_custom_command(
  OUTPUT "${rom_pot_header}" "${rom_pot_header}.json"
  COMMAND "${NEXT_RUBY}" "${NEXT_ROM_C_ADAPTER}"
          --rom-root "${NEXT_ROM_ROOT}" --source "${NEXT_ROM_ROOT}/pot/POT.h"
          --output "${rom_pot_header}" --provenance "${rom_pot_header}.json"
  DEPENDS "${NEXT_ROM_ROOT}/pot/POT.h" "${NEXT_ROM_C_ADAPTER}"
          "${NEXT_STAND_C_ADAPTER}" "${NEXT_STAND_ASM_ADAPTER}"
  VERBATIM)
foreach(index RANGE 0 ${rom_source_count})
  if(index LESS rom_source_count)
    string(JSON source GET "${rom_manifest_json}" sources ${index})
    set(full_source "${NEXT_ROM_ROOT}/${source}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${full_source}")
    string(REPLACE "/" "_" object_name "${source}")
    string(REGEX REPLACE "\\.[^.]+$" ".o" object_name "${object_name}")
    set(object "${CMAKE_BINARY_DIR}/rom/RELEASE040/obj/${object_name}")
    get_filename_component(object_directory "${object}" DIRECTORY)
    set(compile_flags ${NEXT_TARGET_FLAGS} ${rom_defines})
    list(APPEND compile_flags "-I${CMAKE_BINARY_DIR}/rom/RELEASE040/generated"
         "-I${NEXT_ROM_ROOT}" "-I${NEXT_MACH_ROOT}")
    if(source MATCHES "^(dev/(km|sc)|subr/prf|boot/boot|dev/en|pot/POT|sys/main)\\.c$")
      set(original_source "${full_source}")
      get_filename_component(original_directory "${original_source}" DIRECTORY)
      set(full_source "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/${source}")
      add_custom_command(
        OUTPUT "${full_source}" "${full_source}.json"
        COMMAND "${NEXT_RUBY}" "${NEXT_ROM_C_ADAPTER}"
                --rom-root "${NEXT_ROM_ROOT}" --source "${original_source}"
                --output "${full_source}" --provenance "${full_source}.json"
        DEPENDS "${original_source}" "${NEXT_ROM_C_ADAPTER}"
                "${NEXT_STAND_C_ADAPTER}" "${NEXT_STAND_ASM_ADAPTER}"
        VERBATIM)
      list(APPEND compile_flags "-iquote${original_directory}")
    endif()
    if(full_source MATCHES "\\.s$")
      # ROM assembly includes deliberate FPU instructions even though its C
      # callers use the soft-float ABI. Do not disable the assembler's FPU.
      list(REMOVE_ITEM compile_flags -msoft-float)
      if(source STREQUAL "subr/libc.s")
        set(original_source "${full_source}")
        set(full_source "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/subr/libc.s")
        set(preprocessed "${full_source}.pp.s")
        add_custom_command(
          OUTPUT "${full_source}" "${full_source}.json"
          COMMAND "${CMAKE_COMMAND}" -E make_directory
                  "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/subr"
          COMMAND "${NEXT_CLANG}" ${compile_flags} -DASSEMBLER -x assembler-with-cpp
                  -E -MD -MT "${full_source}" -MF "${full_source}.d"
                  "${original_source}" -o "${preprocessed}"
          COMMAND "${NEXT_RUBY}" "${NEXT_ROM_ASM_ADAPTER}"
                  --rom-root "${NEXT_ROM_ROOT}" --source "${original_source}"
                  --mach-root "${NEXT_MACH_ROOT}"
                  --preprocessed "${preprocessed}" --output "${full_source}"
                  --provenance "${full_source}.json"
          DEPENDS "${original_source}" "${rom_assym}" "${NEXT_ROM_ASM_ADAPTER}"
                  "${NEXT_MACH_ROOT}/next/cframe.h" "${NEXT_MACH_ROOT}/sys/features.h"
                  "${NEXT_STAND_ASM_ADAPTER}" "${NEXT_STAND_C_ADAPTER}"
                  "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
          BYPRODUCTS "${preprocessed}"
          DEPFILE "${full_source}.d"
          VERBATIM)
      elseif(source MATCHES "^(pot/(MemoryTest|POTUtils|fpu_utils)|sys/locore)\\.s$")
        set(original_source "${full_source}")
        set(full_source "${CMAKE_BINARY_DIR}/rom/RELEASE040/generated/${source}")
        get_filename_component(generated_directory "${full_source}" DIRECTORY)
        set(preprocessed "${full_source}.pp.s")
        add_custom_command(
          OUTPUT "${full_source}" "${full_source}.json"
          COMMAND "${CMAKE_COMMAND}" -E make_directory "${generated_directory}"
          COMMAND "${NEXT_CLANG}" ${compile_flags} -DASSEMBLER -x assembler-with-cpp
                  -E -MD -MT "${full_source}" -MF "${full_source}.d"
                  "${original_source}" -o "${preprocessed}"
          COMMAND "${NEXT_RUBY}" "${NEXT_ROM_ASM_UNITS_ADAPTER}"
                  --rom-root "${NEXT_ROM_ROOT}" --source "${original_source}"
                  --preprocessed "${preprocessed}" --output "${full_source}"
                  --provenance "${full_source}.json"
          DEPENDS "${original_source}" "${rom_assym}" "${NEXT_ROM_ASM_UNITS_ADAPTER}"
                  "${NEXT_STAND_ASM_ADAPTER}" "${NEXT_STAND_C_ADAPTER}"
                  "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
          BYPRODUCTS "${preprocessed}"
          DEPFILE "${full_source}.d"
          VERBATIM
          COMMENT "Translating pinned RELEASE040 assembly ${source}")
        list(APPEND rom_translated_units "${full_source}" "${full_source}.json")
      endif()
      list(APPEND compile_flags -DASSEMBLER -x assembler-with-cpp)
    endif()
    set(object_dependencies "${full_source}" "${rom_assym}" "${rom_spl}"
        "${NEXT_CLANG}" "${NEXT_CLANG_REAL}")
    if(source STREQUAL "pot/POT.c")
      list(APPEND object_dependencies "${rom_pot_header}")
    endif()
    add_custom_command(
      OUTPUT "${object}"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${object_directory}"
      COMMAND "${NEXT_CLANG}" ${compile_flags} -MD -MT "${object}" -MF "${object}.d"
              -c "${full_source}" -o "${object}"
      DEPENDS ${object_dependencies}
      DEPFILE "${object}.d"
      VERBATIM
      COMMENT "Compiling RELEASE040 ${source} at ${NEXT_OPTIMIZATION_FLAG}")
    list(APPEND rom_objects "${object}")
  endif()
endforeach()
add_custom_target(rom-assembly-stage DEPENDS ${rom_translated_units})

set(rom_mon "${CMAKE_BINARY_DIR}/rom/RELEASE040/bin/mon")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/rom/RELEASE040/bin")
add_custom_command(
  OUTPUT "${rom_mon}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}"
          -mcpu=M68040 -ffreestanding -nostdlib "-fuse-ld=${NEXT_LINKER}"
          -Wl,-preload -Wl,-segalign,0x10
  "-Wl,-segaddr,__TEXT,0x${NEXT_RELEASE_RELOC}"
          ${rom_objects} "${stand_memcpy_object}"
          "${NEXT_COMPILER_RT_BUILTINS}" -o "${rom_mon}"
  COMMAND "${NEXT_RUBY}" "${NEXT_FIRMWARE_HELPER}" check-rom-size
          --input "${rom_mon}" --maximum "${rom_capacity}"
  DEPENDS "${NEXT_CLANG}" "${NEXT_CLANG_REAL}" "${NEXT_LINKER}" "${NEXT_LINKER_REAL}"
          "${NEXT_FIRMWARE_HELPER}" ${rom_objects} "${rom_assym}" "${stand_memcpy_object}"
          "${NEXT_COMPILER_RT_BUILTINS}"
  VERBATIM
  COMMENT "Linking RELEASE040 monitor (${rom_capacity}-byte configured allocation gate)")
add_custom_target(release040 DEPENDS "${rom_mon}")
add_custom_target(rom DEPENDS release040)

set(rom_package_dir "${CMAKE_BINARY_DIR}/rom/RELEASE040/package")
set(rom_packager "${CMAKE_CURRENT_SOURCE_DIR}/lib/package-rom.rb")
add_custom_command(
  OUTPUT "${rom_package_dir}/mon.bin" "${rom_package_dir}/mon.srec"
         "${rom_package_dir}/mon.prom" "${rom_package_dir}/package-receipt.json"
  COMMAND "${NEXT_RUBY}" "${rom_packager}" --input "${rom_mon}"
          --rom-root "${NEXT_ROM_ROOT}" --output-dir "${rom_package_dir}"
          --address "0x${NEXT_RELEASE_RELOC}" --nm "${NEXT_LLVM_NM}"
          --release "${rom_release}"
  DEPENDS "${rom_mon}" "${rom_packager}" "${NEXT_PRELOAD_CHECKER}"
          "${NEXT_STAND_C_ADAPTER}" "${NEXT_LLVM_NM}" "${NEXT_LLVM_NM_REAL}"
          "${NEXT_FIRMWARE_HELPER}" "${rom_release}"
          "${NEXT_ROM_ROOT}/srec/srec.c" "${NEXT_ROM_ROOT}/srec2crc/main.c"
          "${NEXT_ROM_ROOT}/srec2crc/calculateCRC.s"
  VERBATIM
  COMMENT "Packaging original monitor as 128 KB PROM, S-records and CRC receipt")
add_custom_target(rom-package DEPENDS "${rom_package_dir}/mon.bin"
  "${rom_package_dir}/mon.srec" "${rom_package_dir}/mon.prom"
  "${rom_package_dir}/package-receipt.json")

set(rom_probe "${CMAKE_BINARY_DIR}/tests/rom-package-probe")
add_custom_command(
  OUTPUT "${rom_probe}/probe.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${rom_probe}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
          "${NEXT_OPTIMIZATION_FLAG}"
          -x assembler -c "${CMAKE_CURRENT_SOURCE_DIR}/test/rom-package-probe.s"
          -o "${rom_probe}/probe.o"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/test/rom-package-probe.s"
          "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
  VERBATIM)
add_custom_command(
  OUTPUT "${rom_probe}/probe.mon"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
          -nostdlib "-fuse-ld=${NEXT_LINKER}" -Wl,-preload -Wl,-segalign,0x10
          -Wl,-segaddr,__TEXT,0x01000000 -Wl,-e,_entry
          "${rom_probe}/probe.o" -o "${rom_probe}/probe.mon"
  DEPENDS "${rom_probe}/probe.o" "${NEXT_CLANG}" "${NEXT_CLANG_REAL}"
          "${NEXT_LINKER}" "${NEXT_LINKER_REAL}"
  VERBATIM)
add_custom_command(
  OUTPUT "${rom_probe}/package/mon.bin" "${rom_probe}/package/mon.srec"
         "${rom_probe}/package/mon.prom" "${rom_probe}/package/package-receipt.json"
  COMMAND "${NEXT_RUBY}" "${rom_packager}" --input "${rom_probe}/probe.mon"
          --rom-root "${NEXT_ROM_ROOT}" --output-dir "${rom_probe}/package"
          --address 0x01000000 --nm "${NEXT_LLVM_NM}"
  DEPENDS "${rom_probe}/probe.mon" "${rom_packager}" "${NEXT_PRELOAD_CHECKER}"
          "${NEXT_STAND_C_ADAPTER}" "${NEXT_LLVM_NM}" "${NEXT_LLVM_NM_REAL}"
          "${NEXT_ROM_ROOT}/srec/srec.c" "${NEXT_ROM_ROOT}/srec2crc/main.c"
          "${NEXT_ROM_ROOT}/srec2crc/calculateCRC.s"
  VERBATIM)
add_custom_target(rom-package-probe DEPENDS "${rom_probe}/package/mon.bin"
  "${rom_probe}/package/mon.srec" "${rom_probe}/package/mon.prom"
  "${rom_probe}/package/package-receipt.json")

message(STATUS "Firmware optimization profile: ${NEXT_OPTIMIZATION_FLAG}")
message(STATUS "Standalone source root: ${NEXT_MACH_ROOT}")
message(STATUS "RELEASE040 source root: ${NEXT_ROM_ROOT}")
message(STATUS "ROM text address: 0x${NEXT_RELEASE_RELOC}; configured PROM capacity: ${rom_capacity} bytes (__TEXT + __DATA including BSS; MEGABIT selects 128 KB, otherwise 64 KB)")
message(STATUS "Native host: Ruby manifest/version and ROM packaging; no target host tool is run")
message(STATUS "rom-package supports image/S-record/CRC generation after monitor linking; hardware programming is not configured")
