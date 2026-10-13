# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
cmake_minimum_required(VERSION 3.20)

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Use -G Ninja for the original-source overlay")
endif()

set(NEXT_SOURCE_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8"
  CACHE PATH "Read-only original NeXTDPS ps-45.8 source root")
set(NEXT_STARTUP_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/libc/next/csu"
  CACHE PATH "Read-only original NeXTSTEP startup source directory")
set(NEXT_LIBC_SOURCE_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1"
  CACHE PATH "Read-only original NeXT libc-34.1 release root")
set(NEXT_KERNEL_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1"
  CACHE PATH "Read-only original NeXT Mach kernel headers")
set(NEXT_PUBLIC_INCLUDE_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include"
  CACHE PATH "Read-only original NeXTSTEP public compatibility headers")
set(NEXT_COMPILER_INCLUDE_ROOT
  "/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1/include"
  CACHE PATH "Read-only original NeXT compiler interface headers")
set(NEXT_SYSROOT "/mnt/build/llvm/nextstep-bringup/sdk-nextstep31"
  CACHE PATH "Read-only original NeXTSTEP 3.1 SDK")
set(NEXT_TOOLCHAIN "/mnt/build/llvm/metachicken-llvm"
  CACHE PATH "Canonical LLVM toolchain")
set(NEXT_SHARED_SOURCE "/mnt/build/llvm/metachicken-source"
  CACHE PATH "Shared LLVM source checkout; build output must remain separate")
set(NEXT_BUILD_STAGE "" CACHE STRING
  "Original Makefile stage: DEVELOP (-O0) or EXPORT (-O1)")
set_property(CACHE NEXT_BUILD_STAGE PROPERTY STRINGS DEVELOP EXPORT)
option(NEXT_STARTUP_DIAGNOSTICS
  "Stage hash-guarded raw-write markers around WindowServer startup calls" OFF)
option(NEXT_EVENT_ABI_DIAGNOSTICS
  "Stage an opt-in NeXTSTEP event-driver ABI probe before shared-memory aliases" OFF)
option(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS
  "Stage an opt-in exploratory per-screen event shared-memory negotiation probe" OFF)

foreach(input NEXT_SOURCE_ROOT NEXT_STARTUP_ROOT NEXT_LIBC_SOURCE_ROOT NEXT_KERNEL_ROOT NEXT_PUBLIC_INCLUDE_ROOT
              NEXT_COMPILER_INCLUDE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must name an existing read-only input directory: ${${input}}")
  endif()
  file(REAL_PATH "${${input}}" ${input})
endforeach()
if(IS_DIRECTORY "${NEXT_SHARED_SOURCE}")
  file(REAL_PATH "${NEXT_SHARED_SOURCE}" NEXT_SHARED_SOURCE)
endif()

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_output)
file(REAL_PATH "/mnt/build/llvm" next_allowed_root)
cmake_path(IS_PREFIX next_allowed_root "${next_output}" NORMALIZE output_under_allowed_root)
if(NOT output_under_allowed_root OR next_output STREQUAL next_allowed_root)
  message(FATAL_ERROR "Use a dedicated build directory below /mnt/build/llvm")
endif()

foreach(input NEXT_SOURCE_ROOT NEXT_STARTUP_ROOT NEXT_LIBC_SOURCE_ROOT NEXT_KERNEL_ROOT NEXT_PUBLIC_INCLUDE_ROOT
              NEXT_COMPILER_INCLUDE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN
              NEXT_SHARED_SOURCE CMAKE_CURRENT_SOURCE_DIR)
  if(NOT IS_DIRECTORY "${${input}}")
    continue()
  endif()
  file(REAL_PATH "${${input}}" input_real)
  cmake_path(IS_PREFIX input_real "${next_output}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX next_output "${input_real}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Build directory overlaps read-only or project input ${input}: ${input_real}")
  endif()
endforeach()

project(NeXTWindowServerOriginalSources LANGUAGES C ASM)
if(NOT CMAKE_C_COMPILER_TARGET STREQUAL "m68k-next-nextstep")
  message(FATAL_ERROR "Use cmake/NeXTSTEPToolchain.cmake for m68k-next-nextstep")
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Use -G Ninja for the original-source overlay")
endif()
find_program(NEXT_RUBY ruby REQUIRED)
find_program(NEXT_CSH_EXECUTABLE NAMES csh tcsh)
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/generated")
set(NEXT_PINNED_MANIFEST "${CMAKE_CURRENT_SOURCE_DIR}/manifests/ps-45.8.json")
set(NEXT_ASSEMBLY_TRANSLATOR "${CMAKE_CURRENT_SOURCE_DIR}/scripts/translate_asm.rb")
set(NEXT_PS_LINK_SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/scripts/link_server.rb")
set(NEXT_PSVM_BUNDLE_SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/scripts/stage_psvm_bundle.rb")
set(NEXT_COMPAT_SOURCE "${NEXT_LIBC_SOURCE_ROOT}/libc/mach/compat.c")
set(NEXT_COMPAT_PIN "${CMAKE_CURRENT_SOURCE_DIR}/adapters/legacy-mach-compat.json")
set(NEXT_COMPAT_STATE_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/adapters/legacy_mach_port_state.c")
set(NEXT_COMPAT_STARTUP_ADAPTER "${CMAKE_CURRENT_SOURCE_DIR}/scripts/prepare_compat_startup.rb")
set(NEXT_STARTUP_IND_LIST "${NEXT_LIBC_SOURCE_ROOT}/libc/IND_LIST")
set(NEXT_SOURCE_ADAPTERS "${CMAKE_CURRENT_SOURCE_DIR}/adapters/source-patches.json")
set(NEXT_STARTUP_DIAGNOSTIC_PATCHES "${CMAKE_CURRENT_SOURCE_DIR}/adapters/startup-diagnostics.json")
set(NEXT_EVENT_ABI_DIAGNOSTIC_PATCHES "${CMAKE_CURRENT_SOURCE_DIR}/adapters/event-abi-diagnostics.json")
set(NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_PATCHES "${CMAKE_CURRENT_SOURCE_DIR}/adapters/screen-negotiation-diagnostics.json")
set(NEXT_STARTUP_DIAGNOSTIC_COMPOSER "${CMAKE_CURRENT_SOURCE_DIR}/scripts/compose_source_adapters.rb")
set(NEXT_STARTUP_DIAGNOSTIC_TEST "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_startup_diagnostics.rb")
set(NEXT_EVENT_ABI_DIAGNOSTIC_TEST "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_event_abi_diagnostics.rb")
set(NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_TEST "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_screen_negotiation_diagnostics.rb")
set(NEXT_SDK_EVENT_ABI_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/scripts/sdk_event_abi_probe.c")
set(NEXT_SDK_EVENT_ABI_SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/scripts/build_sdk_event_abi_probe.rb")
set(NEXT_SDK_EVENT_ABI_HEADER "${NEXT_SYSROOT}/usr/include/bsd/dev/m68k/evio.h")
set(NEXT_SDK_EVENT_ABI_HEADER_SHA256
  "334bd9aec4f408bd3fd9a1259c9f448a125e3857b86bcf8d815de5efcebe40ac")
if(NEXT_EVENT_ABI_DIAGNOSTICS AND NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
  message(FATAL_ERROR
    "NEXT_EVENT_ABI_DIAGNOSTICS and NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS both replace routines.c")
endif()
if(NEXT_STARTUP_DIAGNOSTICS OR NEXT_EVENT_ABI_DIAGNOSTICS OR
   NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
  if((NEXT_STARTUP_DIAGNOSTICS AND NEXT_EVENT_ABI_DIAGNOSTICS) OR
     (NEXT_STARTUP_DIAGNOSTICS AND NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS))
    set(NEXT_SOURCE_ADAPTERS
      "${CMAKE_BINARY_DIR}/generated/combined-diagnostic-source-patches.json")
  elseif(NEXT_EVENT_ABI_DIAGNOSTICS)
    set(NEXT_SOURCE_ADAPTERS
      "${CMAKE_BINARY_DIR}/generated/event-abi-diagnostic-source-patches.json")
  elseif(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
    set(NEXT_SOURCE_ADAPTERS
      "${CMAKE_BINARY_DIR}/generated/screen-negotiation-diagnostic-source-patches.json")
  else()
    set(NEXT_SOURCE_ADAPTERS
      "${CMAKE_BINARY_DIR}/generated/startup-diagnostic-source-patches.json")
  endif()
  set(diagnostic_adapter_command
    "${NEXT_RUBY}" "${NEXT_STARTUP_DIAGNOSTIC_COMPOSER}"
    --base-adapters "${CMAKE_CURRENT_SOURCE_DIR}/adapters/source-patches.json"
    --output "${NEXT_SOURCE_ADAPTERS}")
  if(NEXT_STARTUP_DIAGNOSTICS)
    list(APPEND diagnostic_adapter_command
      --diagnostic-patches "${NEXT_STARTUP_DIAGNOSTIC_PATCHES}")
  endif()
  if(NEXT_EVENT_ABI_DIAGNOSTICS)
    list(APPEND diagnostic_adapter_command
      --diagnostic-patches "${NEXT_EVENT_ABI_DIAGNOSTIC_PATCHES}")
  endif()
  if(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
    list(APPEND diagnostic_adapter_command
      --diagnostic-patches "${NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_PATCHES}")
  endif()
  execute_process(
    COMMAND ${diagnostic_adapter_command}
    RESULT_VARIABLE diagnostic_adapter_status
    OUTPUT_VARIABLE diagnostic_adapter_hash
    ERROR_VARIABLE diagnostic_adapter_error
    OUTPUT_STRIP_TRAILING_WHITESPACE)
  if(NOT diagnostic_adapter_status EQUAL 0)
    message(FATAL_ERROR "Could not compose startup diagnostic source adapters:\n${diagnostic_adapter_error}")
  endif()
  message(STATUS "Temporary raw-write diagnostic adapters enabled (${diagnostic_adapter_hash})")
  if(NEXT_STARTUP_DIAGNOSTICS)
    message(STATUS "WindowServer startup diagnostics enabled")
  endif()
  if(NEXT_EVENT_ABI_DIAGNOSTICS)
    message(STATUS "NeXTSTEP event ABI diagnostics enabled; success exit 147 means probe complete only")
  endif()
  if(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
    message(STATUS "Exploratory per-screen negotiation diagnostics enabled; exit 149 means probe complete only")
  endif()
else()
  message(STATUS "Temporary diagnostics disabled; using archival source adapters unchanged")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/adapters/source-patches.json"
  "${NEXT_STARTUP_DIAGNOSTIC_PATCHES}"
  "${NEXT_EVENT_ABI_DIAGNOSTIC_PATCHES}"
  "${NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_PATCHES}"
  "${NEXT_STARTUP_DIAGNOSTIC_COMPOSER}")
file(READ "${NEXT_COMPAT_PIN}" NEXT_COMPAT_PIN_JSON)
string(JSON NEXT_COMPAT_SOURCE_RELATIVE GET "${NEXT_COMPAT_PIN_JSON}" relative_path)
string(JSON NEXT_COMPAT_SOURCE_SHA256 GET "${NEXT_COMPAT_PIN_JSON}" sha256)
string(JSON NEXT_COMPAT_RELEASE GET "${NEXT_COMPAT_PIN_JSON}" release)
if(NOT NEXT_COMPAT_RELEASE STREQUAL "libc-34.1" OR
   NOT NEXT_COMPAT_SOURCE_RELATIVE STREQUAL "mach/compat.c")
  message(FATAL_ERROR "The legacy Mach compatibility pin is not the reviewed libc-34.1 compat.c")
endif()
if(NOT EXISTS "${NEXT_COMPAT_SOURCE}")
  message(FATAL_ERROR "Pinned libc compatibility source is unavailable: ${NEXT_COMPAT_SOURCE}")
endif()
file(SHA256 "${NEXT_COMPAT_SOURCE}" NEXT_COMPAT_SOURCE_ACTUAL_SHA256)
if(NOT NEXT_COMPAT_SOURCE_ACTUAL_SHA256 STREQUAL NEXT_COMPAT_SOURCE_SHA256)
  message(FATAL_ERROR "Pinned libc compatibility source hash changed: expected ${NEXT_COMPAT_SOURCE_SHA256}, got ${NEXT_COMPAT_SOURCE_ACTUAL_SHA256}")
endif()
set(NEXT_BUILD_MANIFEST "${CMAKE_BINARY_DIR}/generated/source-manifest.json")
execute_process(
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/manifest.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --verify "${NEXT_PINNED_MANIFEST}"
    --output "${NEXT_BUILD_MANIFEST}"
  RESULT_VARIABLE manifest_status
  OUTPUT_VARIABLE manifest_output
  ERROR_VARIABLE manifest_error)
if(NOT manifest_status EQUAL 0)
  message(FATAL_ERROR "Original WindowServer source manifest rejected the inputs:\n${manifest_output}${manifest_error}")
endif()
message(STATUS "${manifest_output}")

file(READ "${NEXT_BUILD_MANIFEST}" NEXT_MANIFEST_JSON)
string(JSON NEXT_STAGE_DEFAULT GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config STAGE)
if(NOT NEXT_BUILD_STAGE)
  set(NEXT_BUILD_STAGE "${NEXT_STAGE_DEFAULT}" CACHE STRING
    "Original Makefile stage: DEVELOP (-O0) or EXPORT (-O1)" FORCE)
endif()
if(NOT NEXT_BUILD_STAGE MATCHES "^(DEVELOP|EXPORT)$")
  message(FATAL_ERROR "NEXT_BUILD_STAGE must be DEVELOP or EXPORT")
endif()
string(JSON NEXT_ISP GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config ISP)
string(JSON NEXT_OS GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config OS)
string(JSON NEXT_OBJTAG GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config OBJTAG)
string(JSON NEXT_DEVELOP_FLAGS GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config CFLAGS_DEVELOP)
string(JSON NEXT_EXPORT_FLAGS GET "${NEXT_MANIFEST_JSON}" configured_profile makefile_config CFLAGS_EXPORT)
if(NOT NEXT_ISP STREQUAL "mc68020" OR NOT NEXT_OS STREQUAL "mach" OR
   NOT NEXT_OBJTAG STREQUAL "mc68020" OR
   NOT NEXT_DEVELOP_FLAGS STREQUAL "-g -m68881" OR
   NOT NEXT_EXPORT_FLAGS STREQUAL "-O -g -m68881")
  message(FATAL_ERROR "The pinned project profile is not the archived MC68020/Mach/68881 configuration")
endif()

set(NEXT_PROVENANCE "${CMAKE_BINARY_DIR}/generated/provenance.json")
execute_process(
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/provenance.rb"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --libc-source-root "${NEXT_LIBC_SOURCE_ROOT}"
    --kernel-root "${NEXT_KERNEL_ROOT}"
    --public-include-root "${NEXT_PUBLIC_INCLUDE_ROOT}"
    --compiler-include-root "${NEXT_COMPILER_INCLUDE_ROOT}"
    --sdk-root "${NEXT_SYSROOT}"
    --toolchain "${NEXT_TOOLCHAIN}"
    --source-adapters "${NEXT_SOURCE_ADAPTERS}"
    --source-adapter-script "${CMAKE_CURRENT_SOURCE_DIR}/scripts/source_adapters.rb"
    --assembly-translator-script "${NEXT_ASSEMBLY_TRANSLATOR}"
    --psvm-bundle-script "${NEXT_PSVM_BUNDLE_SCRIPT}"
    --startup-adapter-script "${NEXT_COMPAT_STARTUP_ADAPTER}"
    --compat-pin "${NEXT_COMPAT_PIN}"
    --compat-state "${NEXT_COMPAT_STATE_ADAPTER}"
    --stage-script "${CMAKE_CURRENT_SOURCE_DIR}/scripts/stage_sources.rb"
    --link-script "${NEXT_PS_LINK_SCRIPT}"
    --output "${NEXT_PROVENANCE}"
  RESULT_VARIABLE provenance_status
  OUTPUT_VARIABLE NEXT_PROVENANCE_FINGERPRINT
  ERROR_VARIABLE provenance_error
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT provenance_status EQUAL 0)
  message(FATAL_ERROR "Could not record WindowServer build provenance:\n${provenance_error}")
endif()
file(READ "${NEXT_PROVENANCE}" NEXT_PROVENANCE_JSON)
string(JSON NEXT_COMPILER_RT GET "${NEXT_PROVENANCE_JSON}" compiler compiler_rt path)
set(NEXT_ARCHIVAL_INCLUDE_DIR "${CMAKE_BINARY_DIR}/archival-include")
file(MAKE_DIRECTORY "${NEXT_ARCHIVAL_INCLUDE_DIR}/sys")
configure_file("${CMAKE_CURRENT_SOURCE_DIR}/adapters/mach.h"
  "${NEXT_ARCHIVAL_INCLUDE_DIR}/mach.h" COPYONLY)
file(SHA256 "${CMAKE_CURRENT_SOURCE_DIR}/adapters/mach.h" NEXT_MACH_ADAPTER_SOURCE_SHA256)
file(SHA256 "${NEXT_ARCHIVAL_INCLUDE_DIR}/mach.h" NEXT_MACH_ADAPTER_STAGED_SHA256)
if(NOT NEXT_MACH_ADAPTER_SOURCE_SHA256 STREQUAL NEXT_MACH_ADAPTER_STAGED_SHA256)
  message(FATAL_ERROR "The output-only Mach compatibility adapter was not staged byte-for-byte")
endif()
foreach(header mach_extra.h cthreads.h)
  configure_file("${NEXT_PUBLIC_INCLUDE_ROOT}/${header}"
    "${NEXT_ARCHIVAL_INCLUDE_DIR}/${header}" COPYONLY)
endforeach()
configure_file("${NEXT_COMPILER_INCLUDE_ROOT}/rld.h"
  "${NEXT_ARCHIVAL_INCLUDE_DIR}/rld.h" COPYONLY)
configure_file("${NEXT_SYSROOT}/usr/include/mach-o/loader.h"
  "${NEXT_ARCHIVAL_INCLUDE_DIR}/sys/loader.h" COPYONLY)
message(STATUS "Original profile: ${NEXT_BUILD_STAGE}, MC68020/Mach/68881, provenance ${NEXT_PROVENANCE_FINGERPRINT}")
if(NEXT_CSH_EXECUTABLE)
  message(STATUS "Original operator-table host generator runtime: ${NEXT_CSH_EXECUTABLE}")
else()
  message(STATUS "UNSUPPORTED host stage: csh is unavailable; checked-in operator-table outputs remain pinned compile inputs")
endif()
message(STATUS "PS.VM status: NOT ACCEPTED; exact guest recipe generated a PS.VM, but VM reload and full-server guest acceptance remain open")

set(NEXT_CONFIGURE_INPUTS
  "${NEXT_PINNED_MANIFEST}"
  "${NEXT_COMPAT_PIN}"
  "${NEXT_COMPAT_SOURCE}"
  "${NEXT_COMPAT_STATE_ADAPTER}"
  "${NEXT_COMPAT_STARTUP_ADAPTER}"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/manifest.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/provenance.rb"
  "${NEXT_PS_LINK_SCRIPT}"
  "${NEXT_PSVM_BUNDLE_SCRIPT}"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/stage_sources.rb"
  "${NEXT_ASSEMBLY_TRANSLATOR}"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/source_adapters.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_stage_sources.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_staged_assembly.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_translate_asm.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_source_adapters.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_context_stream_ownership.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_context_stream_rollback.rb"
  "${NEXT_STARTUP_DIAGNOSTIC_TEST}"
  "${NEXT_EVENT_ABI_DIAGNOSTIC_TEST}"
  "${NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_TEST}"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/event_abi_diagnostic_harness.c.in"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/screen_negotiation_diagnostic_harness.c.in"
  "${NEXT_STARTUP_DIAGNOSTIC_COMPOSER}"
  "${NEXT_STARTUP_DIAGNOSTIC_PATCHES}"
  "${NEXT_EVENT_ABI_DIAGNOSTIC_PATCHES}"
  "${NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_PATCHES}"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_provenance.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_ps_link.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_psvm_bundle.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_legacy_mach_compat.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_legacy_mach_compat_semantics.c"
  "${CMAKE_CURRENT_SOURCE_DIR}/adapters/mach.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/adapters/source-patches.json"
  "${NEXT_SOURCE_ADAPTERS}"
  "${NEXT_TOOLCHAIN}/bin/clang"
  "${NEXT_TOOLCHAIN}/bin/ld64.lld"
  "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  "${NEXT_TOOLCHAIN}/bin/llvm-ranlib"
  "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  "${NEXT_COMPILER_RT}"
  "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  "${NEXT_PUBLIC_INCLUDE_ROOT}/mach.h"
  "${NEXT_PUBLIC_INCLUDE_ROOT}/mach_extra.h"
  "${NEXT_PUBLIC_INCLUDE_ROOT}/cthreads.h"
  "${NEXT_COMPILER_INCLUDE_ROOT}/rld.h"
  "${NEXT_SYSROOT}/usr/include/mach/mach.h"
  "${NEXT_SYSROOT}/usr/include/mach-o/loader.h")
file(GLOB_RECURSE NEXT_KERNEL_FILES LIST_DIRECTORIES false "${NEXT_KERNEL_ROOT}/*")
list(FILTER NEXT_KERNEL_FILES INCLUDE REGEX ".*\\.(h|defs)$")
list(FILTER NEXT_KERNEL_FILES EXCLUDE REGEX ".*/\\.places$")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${NEXT_KERNEL_FILES})
string(JSON tracked_input_count LENGTH "${NEXT_MANIFEST_JSON}" tracked_inputs)
if(tracked_input_count GREATER 0)
  math(EXPR tracked_input_last "${tracked_input_count} - 1")
  foreach(index RANGE 0 ${tracked_input_last})
    string(JSON relative_path MEMBER "${NEXT_MANIFEST_JSON}" tracked_inputs ${index})
    list(APPEND NEXT_CONFIGURE_INPUTS "${NEXT_SOURCE_ROOT}/${relative_path}")
  endforeach()
endif()
string(JSON startup_file_count LENGTH "${NEXT_MANIFEST_JSON}" startup_source_manifest files)
if(startup_file_count GREATER 0)
  math(EXPR startup_file_last "${startup_file_count} - 1")
  foreach(index RANGE 0 ${startup_file_last})
    string(JSON file_name MEMBER "${NEXT_MANIFEST_JSON}" startup_source_manifest files ${index})
    list(APPEND NEXT_CONFIGURE_INPUTS "${NEXT_STARTUP_ROOT}/${file_name}")
  endforeach()
endif()
string(JSON indirection_root GET "${NEXT_MANIFEST_JSON}" startup_indirection_manifest root)
string(JSON indirection_file_count LENGTH "${NEXT_MANIFEST_JSON}" startup_indirection_manifest files)
if(indirection_file_count GREATER 0)
  math(EXPR indirection_file_last "${indirection_file_count} - 1")
  foreach(index RANGE 0 ${indirection_file_last})
    string(JSON file_name MEMBER "${NEXT_MANIFEST_JSON}" startup_indirection_manifest files ${index})
    list(APPEND NEXT_CONFIGURE_INPUTS "${indirection_root}/${file_name}")
  endforeach()
endif()
file(GLOB_RECURSE NEXT_SDK_FILES LIST_DIRECTORIES false "${NEXT_SYSROOT}/*")
list(APPEND NEXT_CONFIGURE_INPUTS ${NEXT_SDK_FILES})
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${NEXT_CONFIGURE_INPUTS})

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

set(NEXT_STAGE_SOURCE_DIR "${CMAKE_BINARY_DIR}/staged-source")
set(NEXT_STAGE_STATUS "${NEXT_STAGE_SOURCE_DIR}/stage-status.json")
set(NEXT_STAGE_OUTPUTS "${NEXT_STAGE_STATUS}")
set(NEXT_STAGE_PSVM_INPUTS)
set(NEXT_STAGE_DEPENDS ${NEXT_CONFIGURE_INPUTS})
list(APPEND NEXT_STAGE_DEPENDS
  "${NEXT_SOURCE_ROOT}/bin/update_registered_names"
  "${NEXT_SOURCE_ROOT}/bin/make_register_names")
set(NEXT_PACKAGE_COUNT 0)
string(JSON NEXT_PACKAGE_COUNT LENGTH "${NEXT_MANIFEST_JSON}" packages)
if(NEXT_PACKAGE_COUNT GREATER 0)
  math(EXPR NEXT_PACKAGE_LAST "${NEXT_PACKAGE_COUNT} - 1")
  foreach(index RANGE 0 ${NEXT_PACKAGE_LAST})
    string(JSON package GET "${NEXT_MANIFEST_JSON}" packages ${index} package)
    string(JSON c_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} sources ${NEXT_BUILD_STAGE})
    if(c_count GREATER 0)
      math(EXPR c_last "${c_count} - 1")
      foreach(source_index RANGE 0 ${c_last})
        string(JSON source_name GET "${NEXT_MANIFEST_JSON}" packages ${index} sources ${NEXT_BUILD_STAGE} ${source_index})
        list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${package}/${source_name}")
      endforeach()
    endif()
    string(JSON asm_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} assembly_sources)
    if(asm_count GREATER 0)
      math(EXPR asm_last "${asm_count} - 1")
      foreach(source_index RANGE 0 ${asm_last})
        string(JSON source_name GET "${NEXT_MANIFEST_JSON}" packages ${index} assembly_sources ${source_index})
        string(REGEX REPLACE "\\.s$" ".S" staged_name "${source_name}")
        list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${package}/${staged_name}")
        list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${package}/${staged_name}.translation.json")
      endforeach()
    endif()
    string(JSON header_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} headers)
    if(header_count GREATER 0)
      math(EXPR header_last "${header_count} - 1")
      foreach(header_index RANGE 0 ${header_last})
        string(JSON header_name GET "${NEXT_MANIFEST_JSON}" packages ${index} headers ${header_index})
        if(EXISTS "${NEXT_SOURCE_ROOT}/${package}/${header_name}")
          list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${package}/${header_name}")
        endif()
      endforeach()
    endif()
    string(JSON generator_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} operator_generators)
    if(generator_count GREATER 0)
      math(EXPR generator_last "${generator_count} - 1")
      foreach(generator_index RANGE 0 ${generator_last})
        string(JSON generator_header GET "${NEXT_MANIFEST_JSON}" packages ${index} operator_generators ${generator_index} header)
        get_filename_component(generator_header_name "${generator_header}" NAME)
        list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${package}/${generator_header_name}")
        string(JSON ps_output GET "${NEXT_MANIFEST_JSON}" packages ${index} operator_generators ${generator_index} postscript_output)
        if(EXISTS "${NEXT_SOURCE_ROOT}/${ps_output}" OR NEXT_CSH_EXECUTABLE)
          list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${ps_output}")
        endif()
        string(JSON ops_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} operator_generators ${generator_index} operator_outputs)
        if(ops_count GREATER 0)
          math(EXPR ops_last "${ops_count} - 1")
          foreach(ops_index RANGE 0 ${ops_last})
            string(JSON ops_output GET "${NEXT_MANIFEST_JSON}" packages ${index} operator_generators ${generator_index} operator_outputs ${ops_index})
            if(EXISTS "${NEXT_SOURCE_ROOT}/${ops_output}" OR NEXT_CSH_EXECUTABLE)
              list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/${ops_output}")
            endif()
          endforeach()
        endif()
      endforeach()
    endif()
    string(JSON adobe_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} adobe_objects)
    if(adobe_count GREATER 0)
      math(EXPR adobe_last "${adobe_count} - 1")
      foreach(adobe_index RANGE 0 ${adobe_last})
        string(JSON adobe_name GET "${NEXT_MANIFEST_JSON}" packages ${index} adobe_objects ${adobe_index})
        string(REGEX REPLACE "\\.o$" ".o.adobe-${NEXT_BUILD_STAGE}-${NEXT_OBJTAG}" adobe_input "${adobe_name}")
        list(APPEND NEXT_STAGE_DEPENDS "${NEXT_SOURCE_ROOT}/${package}/${adobe_input}")
      endforeach()
    endif()
  endforeach()
endif()
string(JSON psvm_input_count LENGTH "${NEXT_MANIFEST_JSON}" psvm inputs)
if(psvm_input_count GREATER 0)
  math(EXPR psvm_input_last "${psvm_input_count} - 1")
  foreach(index RANGE 0 ${psvm_input_last})
    string(JSON psvm_input GET "${NEXT_MANIFEST_JSON}" psvm inputs ${index})
    list(APPEND NEXT_STAGE_OUTPUTS "${NEXT_STAGE_SOURCE_DIR}/psvm/${psvm_input}")
    list(APPEND NEXT_STAGE_PSVM_INPUTS "${NEXT_STAGE_SOURCE_DIR}/psvm/${psvm_input}")
    list(APPEND NEXT_STAGE_DEPENDS "${NEXT_SOURCE_ROOT}/${psvm_input}")
  endforeach()
endif()
list(REMOVE_DUPLICATES NEXT_STAGE_OUTPUTS)
list(REMOVE_DUPLICATES NEXT_STAGE_DEPENDS)

set(stage_command
  "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/stage_sources.rb"
  --source-root "${NEXT_SOURCE_ROOT}"
  --startup-root "${NEXT_STARTUP_ROOT}"
  --manifest "${NEXT_BUILD_MANIFEST}"
  --pinned-manifest "${NEXT_PINNED_MANIFEST}"
  --source-adapters "${NEXT_SOURCE_ADAPTERS}"
  --stage "${NEXT_BUILD_STAGE}"
  --destination "${NEXT_STAGE_SOURCE_DIR}"
  --allowed-output-root "/mnt/build/llvm")
if(NEXT_CSH_EXECUTABLE)
  list(APPEND stage_command --csh "${NEXT_CSH_EXECUTABLE}")
endif()
add_custom_command(
  OUTPUT ${NEXT_STAGE_OUTPUTS}
  COMMAND ${stage_command}
  DEPENDS ${NEXT_STAGE_DEPENDS}
  COMMENT "Staging pinned original C and translating assembly with per-file receipts"
  VERBATIM)
add_custom_target(nextstep-windowserver-stage DEPENDS ${NEXT_STAGE_OUTPUTS})

add_library(nextws_original_policy INTERFACE)
if(NEXT_BUILD_STAGE STREQUAL "DEVELOP")
  set(NEXT_STAGE_OPTIMIZATION "-O0")
else()
  # The archived EXPORT profile uses GCC's -O; Clang's equivalent is -O1.
  set(NEXT_STAGE_OPTIMIZATION "-O1")
endif()
target_compile_options(nextws_original_policy INTERFACE
  "$<$<COMPILE_LANGUAGE:C>:-mcpu=M68020>"
  "$<$<COMPILE_LANGUAGE:C>:-m68881>"
  "$<$<COMPILE_LANGUAGE:C>:-g>"
  "$<$<COMPILE_LANGUAGE:C>:${NEXT_STAGE_OPTIMIZATION}>"
  "$<$<COMPILE_LANGUAGE:C>:-std=gnu89>"
  "$<$<COMPILE_LANGUAGE:C>:-fcommon>"
  "$<$<COMPILE_LANGUAGE:C>:-Wno-error=return-mismatch>"
  "$<$<COMPILE_LANGUAGE:C>:-Wno-error=int-conversion>"
  "$<$<COMPILE_LANGUAGE:C>:-Wno-error=incompatible-function-pointer-types>"
  "$<$<COMPILE_LANGUAGE:C>:-Wno-error=incompatible-pointer-types>"
  "$<$<COMPILE_LANGUAGE:ASM>:-mcpu=M68020>"
  "$<$<COMPILE_LANGUAGE:ASM>:-m68881>"
  "$<$<COMPILE_LANGUAGE:ASM>:-g>")
target_compile_definitions(nextws_original_policy INTERFACE
  "STAGE=${NEXT_BUILD_STAGE}"
  "ISP=isp_${NEXT_ISP}"
  "OS=os_${NEXT_OS}"
  "PACKAGE_SPECS=\"package_specs.h\""
  "NEXT_WS_PROVENANCE=\"${NEXT_PROVENANCE_FINGERPRINT}\"")

set(NEXT_ALL_STAGE_INCLUDE_DIRS
  "${NEXT_SOURCE_ROOT}/include"
  "${NEXT_ARCHIVAL_INCLUDE_DIR}"
  "${NEXT_KERNEL_ROOT}"
  "${NEXT_SYSROOT}/usr/include/mach")
foreach(package_index RANGE 0 ${NEXT_PACKAGE_LAST})
  string(JSON package GET "${NEXT_MANIFEST_JSON}" packages ${package_index} package)
  list(APPEND NEXT_ALL_STAGE_INCLUDE_DIRS
    "${NEXT_STAGE_SOURCE_DIR}/${package}"
    "${NEXT_SOURCE_ROOT}/${package}")
endforeach()
list(REMOVE_DUPLICATES NEXT_ALL_STAGE_INCLUDE_DIRS)

set(NEXT_COMPAT_ADAPTED_STARTUP "${CMAKE_BINARY_DIR}/generated/legacy-mach/crt0.compat.S")
set(NEXT_COMPAT_STARTUP_REPORT "${NEXT_COMPAT_ADAPTED_STARTUP}.receipt.json")
set(NEXT_COMPAT_STARTUP_OBJECT "${CMAKE_BINARY_DIR}/generated/legacy-mach/pscrt0.compat.o")
set(NEXT_COMPAT_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnextstep-windowserver-legacy-mach-compat.a")
set_source_files_properties("${NEXT_COMPAT_ADAPTED_STARTUP}" PROPERTIES GENERATED TRUE)
add_custom_command(
  OUTPUT "${NEXT_COMPAT_ADAPTED_STARTUP}" "${NEXT_COMPAT_STARTUP_REPORT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_COMPAT_STARTUP_ADAPTER}"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --pinned-manifest "${NEXT_PINNED_MANIFEST}"
    --clang "${NEXT_TOOLCHAIN}/bin/clang"
    --sysroot "${NEXT_SYSROOT}"
    --output "${NEXT_COMPAT_ADAPTED_STARTUP}"
    --report "${NEXT_COMPAT_STARTUP_REPORT}"
    --allow-drop-stabs
    --allowed-output-root "/mnt/build/llvm"
  DEPENDS "${NEXT_COMPAT_STARTUP_ADAPTER}" "${NEXT_PINNED_MANIFEST}"
    "${NEXT_ASSEMBLY_TRANSLATOR}" "${NEXT_BUILD_MANIFEST}"
    "${NEXT_STARTUP_ROOT}/crt0.s" "${NEXT_STARTUP_IND_LIST}"
  COMMENT "Applying pinned indr -n startup symbol namespace and compatibility hook"
  VERBATIM)
add_custom_target(nextws_compat_startup_source
  DEPENDS "${NEXT_COMPAT_ADAPTED_STARTUP}" "${NEXT_COMPAT_STARTUP_REPORT}")

add_library(nextws_legacy_mach_compat STATIC
  "${NEXT_COMPAT_SOURCE}"
  "${NEXT_COMPAT_STATE_ADAPTER}")
set_target_properties(nextws_legacy_mach_compat PROPERTIES
  OUTPUT_NAME "nextstep-windowserver-legacy-mach-compat")
target_link_libraries(nextws_legacy_mach_compat PRIVATE nextws_original_policy)
target_include_directories(nextws_legacy_mach_compat PRIVATE ${NEXT_ALL_STAGE_INCLUDE_DIRS})

add_library(nextws_legacy_mach_startup_objects OBJECT
  "${NEXT_COMPAT_ADAPTED_STARTUP}"
  "${NEXT_STARTUP_ROOT}/init_shlibs.c")
target_link_libraries(nextws_legacy_mach_startup_objects PRIVATE nextws_original_policy)
target_compile_definitions(nextws_legacy_mach_startup_objects PRIVATE
  "$<$<COMPILE_LANGUAGE:ASM>:CRT0>"
  "$<$<COMPILE_LANGUAGE:ASM>:POSTSCRIPT>"
  "$<$<COMPILE_LANGUAGE:ASM>:ASSEMBLER>")
target_include_directories(nextws_legacy_mach_startup_objects PRIVATE
  "${NEXT_PUBLIC_INCLUDE_ROOT}")
add_dependencies(nextws_legacy_mach_startup_objects nextws_compat_startup_source)

set(NEXT_COMPAT_STARTUP_OBJECT_INPUTS
  "$<TARGET_OBJECTS:nextws_legacy_mach_startup_objects>")
add_custom_command(
  OUTPUT "${NEXT_COMPAT_STARTUP_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r -X -o "${NEXT_COMPAT_STARTUP_OBJECT}"
    ${NEXT_COMPAT_STARTUP_OBJECT_INPUTS}
  DEPENDS nextws_legacy_mach_startup_objects ${NEXT_COMPAT_STARTUP_OBJECT_INPUTS}
  COMMAND_EXPAND_LISTS
  COMMENT "Combining adapted PS crt0 and original init_shlibs with the original ld -X -r invocation"
  VERBATIM)
add_custom_target(nextstep-windowserver-legacy-mach-compat
  DEPENDS nextws_legacy_mach_compat "${NEXT_COMPAT_STARTUP_OBJECT}"
    "${NEXT_COMPAT_STARTUP_REPORT}")
include("${CMAKE_CURRENT_SOURCE_DIR}/guest/LegacyMachPortSmoke.cmake")

set(NEXT_ARCHIVE_TARGETS)
foreach(index RANGE 0 ${NEXT_PACKAGE_LAST})
  string(JSON package GET "${NEXT_MANIFEST_JSON}" packages ${index} package)
  set(target "nextws_${package}")
  set(target_sources)
  string(JSON c_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} sources ${NEXT_BUILD_STAGE})
  if(c_count GREATER 0)
    math(EXPR c_last "${c_count} - 1")
    foreach(source_index RANGE 0 ${c_last})
      string(JSON source_name GET "${NEXT_MANIFEST_JSON}" packages ${index} sources ${NEXT_BUILD_STAGE} ${source_index})
      list(APPEND target_sources "${NEXT_STAGE_SOURCE_DIR}/${package}/${source_name}")
    endforeach()
  endif()
  string(JSON asm_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} assembly_sources)
  if(asm_count GREATER 0)
    math(EXPR asm_last "${asm_count} - 1")
    foreach(source_index RANGE 0 ${asm_last})
      string(JSON source_name GET "${NEXT_MANIFEST_JSON}" packages ${index} assembly_sources ${source_index})
      string(REGEX REPLACE "\\.s$" ".S" staged_name "${source_name}")
      list(APPEND target_sources "${NEXT_STAGE_SOURCE_DIR}/${package}/${staged_name}")
    endforeach()
  endif()
  string(JSON adobe_count LENGTH "${NEXT_MANIFEST_JSON}" packages ${index} adobe_objects)
  if(adobe_count GREATER 0)
    math(EXPR adobe_last "${adobe_count} - 1")
    foreach(adobe_index RANGE 0 ${adobe_last})
      string(JSON adobe_name GET "${NEXT_MANIFEST_JSON}" packages ${index} adobe_objects ${adobe_index})
      string(REGEX REPLACE "\\.o$" ".o.adobe-${NEXT_BUILD_STAGE}-${NEXT_OBJTAG}" adobe_input "${adobe_name}")
      set(adobe_path "${NEXT_SOURCE_ROOT}/${package}/${adobe_input}")
      set_source_files_properties("${adobe_path}" PROPERTIES EXTERNAL_OBJECT TRUE GENERATED TRUE)
      list(APPEND target_sources "${adobe_path}")
    endforeach()
  endif()
  add_library(${target} STATIC ${target_sources})
  set_target_properties(${target} PROPERTIES
    OUTPUT_NAME "nextstep-windowserver-${package}")
  target_link_libraries(${target} PRIVATE nextws_original_policy)
  target_include_directories(${target} PRIVATE ${NEXT_ALL_STAGE_INCLUDE_DIRS})
  string(JSON package_switches GET "${NEXT_MANIFEST_JSON}" packages ${index} other_switches)
  separate_arguments(package_switch_list UNIX_COMMAND "${package_switches}")
  foreach(package_switch IN LISTS package_switch_list)
    if(package_switch MATCHES "^-I\\$\\(ROOT\\)/(.*)$")
      target_include_directories(${target} PRIVATE "${NEXT_SOURCE_ROOT}/${CMAKE_MATCH_1}")
    elseif(package_switch MATCHES "^-D")
      target_compile_options(${target} PRIVATE "${package_switch}")
    endif()
  endforeach()
  add_dependencies(${target} nextstep-windowserver-stage)
  list(APPEND NEXT_ARCHIVE_TARGETS ${target})
endforeach()

add_custom_target(nextstep-windowserver-archives DEPENDS ${NEXT_ARCHIVE_TARGETS})
set(NEXT_DEVELOP_PS "${CMAKE_BINARY_DIR}/DEVELOP-${NEXT_OBJTAG}/PS")
set(NEXT_PS_LINK_DIR "${CMAKE_BINARY_DIR}/link/DEVELOP-${NEXT_OBJTAG}")
set(NEXT_PS_LINK_MAP "${NEXT_PS_LINK_DIR}/PS.link.map")
set(NEXT_PS_LINK_LOG "${NEXT_PS_LINK_DIR}/PS.link.log")
set(NEXT_PS_LINK_RECEIPT "${NEXT_PS_LINK_DIR}/PS.link.json")
set(NEXT_PS_NORMALIZED_ARCHIVES "${CMAKE_BINARY_DIR}/link-inputs/DEVELOP-${NEXT_OBJTAG}")
if(NEXT_BUILD_STAGE STREQUAL "DEVELOP")
  add_custom_command(
    OUTPUT "${NEXT_DEVELOP_PS}" "${NEXT_PS_LINK_LOG}" "${NEXT_PS_LINK_RECEIPT}"
    BYPRODUCTS "${NEXT_PS_LINK_MAP}"
    COMMAND "${NEXT_RUBY}" "${NEXT_PS_LINK_SCRIPT}"
      --manifest "${NEXT_BUILD_MANIFEST}"
      --source-root "${NEXT_SOURCE_ROOT}"
      --startup-root "${NEXT_STARTUP_ROOT}"
      --pinned-manifest "${NEXT_PINNED_MANIFEST}"
      --stage "${NEXT_BUILD_STAGE}"
      --provenance "${NEXT_PROVENANCE}"
      --expected-provenance-fingerprint "${NEXT_PROVENANCE_FINGERPRINT}"
      --stage-status "${NEXT_STAGE_STATUS}"
      --archive-dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}"
      --adapted-startup-object "${NEXT_COMPAT_STARTUP_OBJECT}"
      --startup-adapter-report "${NEXT_COMPAT_STARTUP_REPORT}"
      --compat-archive "${NEXT_COMPAT_ARCHIVE}"
      --compat-source "${NEXT_COMPAT_SOURCE}"
      --compat-pin "${NEXT_COMPAT_PIN}"
      --linker "${NEXT_LINKER}"
      --archiver "${CMAKE_AR}"
      --ranlib "${CMAKE_RANLIB}"
      --compiler-rt "${NEXT_COMPILER_RT}"
      --syslib "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
      --normalized-dir "${NEXT_PS_NORMALIZED_ARCHIVES}"
      --output "${NEXT_DEVELOP_PS}"
      --map "${NEXT_PS_LINK_MAP}"
      --log "${NEXT_PS_LINK_LOG}"
      --receipt "${NEXT_PS_LINK_RECEIPT}"
    DEPENDS nextstep-windowserver-stage nextstep-windowserver-legacy-mach-compat ${NEXT_ARCHIVE_TARGETS}
      ${NEXT_CONFIGURE_INPUTS} "${NEXT_BUILD_MANIFEST}" "${NEXT_PROVENANCE}"
      "${NEXT_STAGE_STATUS}"
    COMMENT "Attempting the pinned original DEVELOP PS link"
    VERBATIM)
  add_custom_target(nextstep-windowserver-develop-ps
    DEPENDS "${NEXT_DEVELOP_PS}" "${NEXT_PS_LINK_LOG}" "${NEXT_PS_LINK_RECEIPT}")
else()
  add_custom_target(nextstep-windowserver-develop-ps
    COMMAND "${CMAKE_COMMAND}" -E echo
      "UNSUPPORTED: nextstep-windowserver-develop-ps requires NEXT_BUILD_STAGE=DEVELOP."
    VERBATIM)
endif()
if(NEXT_CSH_EXECUTABLE)
  add_custom_target(nextstep-windowserver-host-generators DEPENDS nextstep-windowserver-stage)
else()
  add_custom_target(nextstep-windowserver-host-generators
    COMMAND "${CMAKE_COMMAND}" -E echo
      "UNSUPPORTED: csh host runtime is absent; staged generator outputs are source-pinned inputs. See staged-source/stage-status.json."
    DEPENDS nextstep-windowserver-stage
    VERBATIM)
endif()
if(NEXT_BUILD_STAGE STREQUAL "DEVELOP")
  set(NEXT_PSVM_BUNDLE_DIR "${CMAKE_BINARY_DIR}/psvm-bundle")
  set(NEXT_PSVM_BUNDLE_RUN_DIR "${NEXT_PSVM_BUNDLE_DIR}/DEVELOP-${NEXT_OBJTAG}")
  set(NEXT_PSVM_BUNDLE_RECEIPT "${NEXT_PSVM_BUNDLE_DIR}/bundle-receipt.json")
  set(NEXT_PSVM_BUNDLE_OUTPUTS
    "${NEXT_PSVM_BUNDLE_RECEIPT}"
    "${NEXT_PSVM_BUNDLE_RUN_DIR}/PS"
    "${NEXT_PSVM_BUNDLE_RUN_DIR}/generate-vm.sh"
    "${NEXT_PSVM_BUNDLE_RUN_DIR}/makevm.ps"
    "${NEXT_PSVM_BUNDLE_RUN_DIR}/registernames.ps"
    "${NEXT_PSVM_BUNDLE_RUN_DIR}/exec_copyright.ps")
  foreach(staged_psvm_input IN LISTS NEXT_STAGE_PSVM_INPUTS)
    file(RELATIVE_PATH psvm_relative "${NEXT_STAGE_SOURCE_DIR}/psvm" "${staged_psvm_input}")
    list(APPEND NEXT_PSVM_BUNDLE_OUTPUTS "${NEXT_PSVM_BUNDLE_DIR}/${psvm_relative}")
  endforeach()
  list(REMOVE_DUPLICATES NEXT_PSVM_BUNDLE_OUTPUTS)
  set(NEXT_PSVM_BUNDLE_FORBIDDEN_ROOTS
    "${NEXT_STARTUP_ROOT}"
    "${NEXT_LIBC_SOURCE_ROOT}"
    "${NEXT_KERNEL_ROOT}"
    "${NEXT_PUBLIC_INCLUDE_ROOT}"
    "${NEXT_COMPILER_INCLUDE_ROOT}"
    "${NEXT_SYSROOT}"
    "${NEXT_TOOLCHAIN}"
    "${CMAKE_CURRENT_SOURCE_DIR}")
  if(IS_DIRECTORY "${NEXT_SHARED_SOURCE}")
    list(APPEND NEXT_PSVM_BUNDLE_FORBIDDEN_ROOTS "${NEXT_SHARED_SOURCE}")
  endif()
  set(NEXT_PSVM_BUNDLE_COMMAND
    "${NEXT_RUBY}" "${NEXT_PSVM_BUNDLE_SCRIPT}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --stage-dir "${NEXT_STAGE_SOURCE_DIR}"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --pinned-manifest "${NEXT_PINNED_MANIFEST}"
    --provenance "${NEXT_PROVENANCE}"
    --expected-provenance-fingerprint "${NEXT_PROVENANCE_FINGERPRINT}"
    --ps "${NEXT_DEVELOP_PS}"
    --link-receipt "${NEXT_PS_LINK_RECEIPT}"
    --destination "${NEXT_PSVM_BUNDLE_DIR}"
    --allowed-output-root "/mnt/build/llvm")
  foreach(forbidden_root IN LISTS NEXT_PSVM_BUNDLE_FORBIDDEN_ROOTS)
    list(APPEND NEXT_PSVM_BUNDLE_COMMAND --forbidden-root "${forbidden_root}")
  endforeach()
  add_custom_command(
    OUTPUT ${NEXT_PSVM_BUNDLE_OUTPUTS}
    COMMAND ${NEXT_PSVM_BUNDLE_COMMAND}
    DEPENDS nextstep-windowserver-stage nextstep-windowserver-develop-ps
      ${NEXT_STAGE_PSVM_INPUTS} "${NEXT_PSVM_BUNDLE_SCRIPT}"
      "${NEXT_BUILD_MANIFEST}" "${NEXT_PINNED_MANIFEST}" "${NEXT_PROVENANCE}"
      "${NEXT_DEVELOP_PS}" "${NEXT_PS_LINK_RECEIPT}"
    WORKING_DIRECTORY "${NEXT_SOURCE_ROOT}"
    COMMENT "Staging the pinned DEVELOP PS.VM guest bundle without running target code"
    VERBATIM)
  add_custom_target(nextstep-windowserver-psvm-bundle
    DEPENDS ${NEXT_PSVM_BUNDLE_OUTPUTS})
else()
  add_custom_target(nextstep-windowserver-psvm-bundle
    COMMAND "${CMAKE_COMMAND}" -E echo
      "UNSUPPORTED: PS.VM bundle staging requires NEXT_BUILD_STAGE=DEVELOP."
    VERBATIM)
endif()
add_custom_target(nextstep-windowserver-psvm
  COMMAND "${CMAKE_COMMAND}" -E echo
    "NOT ACCEPTED: exact guest recipe generated and reloaded PS.VM; full-server guest acceptance remains open. See staged-source/stage-status.json."
  DEPENDS nextstep-windowserver-stage nextstep-windowserver-develop-ps
  VERBATIM)
set(NEXT_SDK_EVENT_ABI_DIR "${CMAKE_BINARY_DIR}/generated/abi")
set(NEXT_SDK_EVENT_ABI_OBJECT "${NEXT_SDK_EVENT_ABI_DIR}/sdk-event-abi-probe.o")
set(NEXT_SDK_EVENT_ABI_DEPFILE "${NEXT_SDK_EVENT_ABI_DIR}/sdk-event-abi-probe.d")
set(NEXT_SDK_EVENT_ABI_TRACE "${NEXT_SDK_EVENT_ABI_DIR}/sdk-event-abi-include-trace.log")
set(NEXT_SDK_EVENT_ABI_RECEIPT "${NEXT_SDK_EVENT_ABI_DIR}/sdk-event-abi-receipt.json")
add_custom_command(
  OUTPUT "${NEXT_SDK_EVENT_ABI_OBJECT}"
  BYPRODUCTS "${NEXT_SDK_EVENT_ABI_DEPFILE}"
    "${NEXT_SDK_EVENT_ABI_TRACE}" "${NEXT_SDK_EVENT_ABI_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_SDK_EVENT_ABI_SCRIPT}"
    --clang "${NEXT_TOOLCHAIN}/bin/clang"
    --source "${NEXT_SDK_EVENT_ABI_SOURCE}"
    --sdk-include-root "${NEXT_SYSROOT}/usr/include"
    --expected-header-sha256 "${NEXT_SDK_EVENT_ABI_HEADER_SHA256}"
    --output-dir "${NEXT_SDK_EVENT_ABI_DIR}"
  DEPENDS "${NEXT_SDK_EVENT_ABI_SOURCE}" "${NEXT_SDK_EVENT_ABI_SCRIPT}"
    "${NEXT_SDK_EVENT_ABI_HEADER}" "${NEXT_TOOLCHAIN}/bin/clang"
  DEPFILE "${NEXT_SDK_EVENT_ABI_DEPFILE}"
  COMMENT "Compiling the pinned NeXTSTEP 3.1 event ABI assertions"
  VERBATIM)
add_custom_target(nextstep-windowserver-sdk-event-abi
  DEPENDS "${NEXT_SDK_EVENT_ABI_OBJECT}")
if(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS)
  add_dependencies(nextstep-windowserver-stage
    nextstep-windowserver-sdk-event-abi)
endif()
add_custom_target(nextstep-windowserver-manifest-tests
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_manifest.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_stage_sources.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_source_adapters.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_context_stream_ownership.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_context_stream_rollback.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_STARTUP_DIAGNOSTIC_TEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_EVENT_ABI_DIAGNOSTIC_TEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --test-root "${CMAKE_BINARY_DIR}/event-abi-diagnostic-test"
  COMMAND "${NEXT_RUBY}" "${NEXT_SCREEN_NEGOTIATION_DIAGNOSTIC_TEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --sdk-root "${NEXT_SYSROOT}"
    --test-root "${CMAKE_BINARY_DIR}/screen-negotiation-diagnostic-test"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_translate_asm.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_psvm_bundle.rb"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_legacy_mach_compat.rb"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --pinned-manifest "${NEXT_PINNED_MANIFEST}"
    --compat-source "${NEXT_COMPAT_SOURCE}"
    --sdk-root "${NEXT_SYSROOT}"
    --clang "${NEXT_TOOLCHAIN}/bin/clang"
    --sysroot "${NEXT_SYSROOT}"
    --startup-object "${NEXT_COMPAT_STARTUP_OBJECT}"
    --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_ps_link.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --pinned-manifest "${NEXT_PINNED_MANIFEST}"
    --compat-source "${NEXT_COMPAT_SOURCE}"
    --compat-pin "${NEXT_COMPAT_PIN}"
    --clang "${NEXT_TOOLCHAIN}/bin/clang"
    --sysroot "${NEXT_SYSROOT}"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --provenance "${NEXT_PROVENANCE}"
    --expected-provenance-fingerprint "${NEXT_PROVENANCE_FINGERPRINT}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_staged_assembly.rb"
    --source-root "${NEXT_SOURCE_ROOT}"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --stage-dir "${NEXT_STAGE_SOURCE_DIR}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/scripts/test_provenance.rb"
    --provenance-script "${CMAKE_CURRENT_SOURCE_DIR}/scripts/provenance.rb"
    --manifest "${NEXT_BUILD_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --startup-root "${NEXT_STARTUP_ROOT}"
    --libc-source-root "${NEXT_LIBC_SOURCE_ROOT}"
    --kernel-root "${NEXT_KERNEL_ROOT}"
    --public-include-root "${NEXT_PUBLIC_INCLUDE_ROOT}"
    --compiler-include-root "${NEXT_COMPILER_INCLUDE_ROOT}"
    --sdk-root "${NEXT_SYSROOT}"
    --toolchain "${NEXT_TOOLCHAIN}"
    --source-adapters "${NEXT_SOURCE_ADAPTERS}"
    --source-adapter-script "${CMAKE_CURRENT_SOURCE_DIR}/scripts/source_adapters.rb"
    --assembly-translator-script "${NEXT_ASSEMBLY_TRANSLATOR}"
    --psvm-bundle-script "${NEXT_PSVM_BUNDLE_SCRIPT}"
    --startup-adapter-script "${NEXT_COMPAT_STARTUP_ADAPTER}"
    --compat-pin "${NEXT_COMPAT_PIN}"
    --compat-state "${NEXT_COMPAT_STATE_ADAPTER}"
    --stage-script "${CMAKE_CURRENT_SOURCE_DIR}/scripts/stage_sources.rb"
    --link-script "${NEXT_PS_LINK_SCRIPT}"
  DEPENDS nextstep-windowserver-stage nextstep-windowserver-legacy-mach-compat
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  COMMENT "Checking manifest, staging, and provenance cases"
  VERBATIM)

message(STATUS "WindowServer overlay declares ${NEXT_PACKAGE_COUNT} package/archive groups for ${NEXT_BUILD_STAGE}")
