# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build the original sound-33 and streams-21 PROF object pools.  The aggregate
# libsys_p.a rule remains owned by the top-level project and is not modeled here.
if(NOT DEFINED NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR "LibsysSoundStreamsProfTargets.cmake requires NEXT_SOURCE_ROOT")
endif()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR "LibsysSoundStreamsProfTargets.cmake requires next_original_policy")
endif()
if(NOT DEFINED NEXT_CLANG OR NOT EXISTS "${NEXT_CLANG}")
  message(FATAL_ERROR "LibsysSoundStreamsProfTargets.cmake requires NEXT_CLANG")
endif()
if(NOT DEFINED NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}")
  message(FATAL_ERROR "LibsysSoundStreamsProfTargets.cmake requires NEXT_RUBY")
endif()

get_filename_component(NEXT_LIBSYS_ARCHIVE_ROOT "${NEXT_SOURCE_ROOT}/.." REALPATH)
set(NEXT_LIBSYS_SOUND_STREAMS_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libsys-sound-streams-prof-manifest.json")
set(NEXT_LIBSYS_SOUND_STREAMS_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libsys-sound-streams-prof.rb")
set(NEXT_LIBSYS_SOUND_STREAMS_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libsys-sound-streams-prof.rb")
get_filename_component(NEXT_LIBSYS_SOUND_STREAMS_OVERLAY_ROOT
  "${CMAKE_CURRENT_LIST_DIR}/../../../.." REALPATH)
set(NEXT_LIBSYS_SOUND_ROOT "${NEXT_LIBSYS_ARCHIVE_ROOT}/NeXTDSP/sound-33")
set(NEXT_LIBSYS_STREAMS_ROOT "${NEXT_LIBSYS_ARCHIVE_ROOT}/NeXTMach/streams-21")
set(NEXT_LIBSYS_MACH_ROOT "${NEXT_LIBSYS_ARCHIVE_ROOT}/NeXTMach/mk-108.1")
set(NEXT_LIBSYS_SOUND_STAGE_DIR "${CMAKE_BINARY_DIR}/libsys-prof-stage/sound")
set(NEXT_LIBSYS_STREAMS_STAGE_DIR "${CMAKE_BINARY_DIR}/libsys-prof-stage/streams")
set(NEXT_LIBSYS_SOUND_PROF_DIR "${CMAKE_BINARY_DIR}/libsys-prof/sound/profile_obj")
set(NEXT_LIBSYS_STREAMS_PROF_DIR "${CMAKE_BINARY_DIR}/libsys-prof/streams/profile_obj")
set(NEXT_LIBSYS_SOUND_PROF_RECEIPT
  "${NEXT_LIBSYS_SOUND_PROF_DIR}/profile-pool-receipt.json")
set(NEXT_LIBSYS_STREAMS_PROF_RECEIPT
  "${NEXT_LIBSYS_STREAMS_PROF_DIR}/profile-pool-receipt.json")
set(NEXT_LIBSYS_SOUND_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(NEXT_LIBSYS_SOUND_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump")

foreach(input NEXT_LIBSYS_SOUND_STREAMS_MANIFEST NEXT_LIBSYS_SOUND_STREAMS_HELPER
    NEXT_LIBSYS_SOUND_STREAMS_TEST NEXT_LIBSYS_SOUND_NM NEXT_LIBSYS_SOUND_OBJDUMP)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing sound/streams PROF input ${input}: ${${input}}")
  endif()
endforeach()
foreach(tool NEXT_LIBSYS_SOUND_NM NEXT_LIBSYS_SOUND_OBJDUMP)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Invalid sound/streams PROF tool ${tool}: ${${tool}}")
  endif()
endforeach()

file(READ "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}" NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON)
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
    --manifest "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}" --list-inputs
  RESULT_VARIABLE NEXT_LIBSYS_SOUND_INPUT_STATUS
  OUTPUT_VARIABLE NEXT_LIBSYS_SOUND_INPUT_OUTPUT
  ERROR_VARIABLE NEXT_LIBSYS_SOUND_INPUT_ERROR)
if(NOT NEXT_LIBSYS_SOUND_INPUT_STATUS EQUAL 0)
  message(FATAL_ERROR
    "Could not validate pinned sound/streams PROF inputs: ${NEXT_LIBSYS_SOUND_INPUT_ERROR}")
endif()
string(REPLACE "\r" "" NEXT_LIBSYS_SOUND_INPUT_OUTPUT
  "${NEXT_LIBSYS_SOUND_INPUT_OUTPUT}")
string(REPLACE "\n" ";" NEXT_LIBSYS_SOUND_INPUTS
  "${NEXT_LIBSYS_SOUND_INPUT_OUTPUT}")
list(FILTER NEXT_LIBSYS_SOUND_INPUTS EXCLUDE REGEX "^$")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}"
  "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
  "${NEXT_LIBSYS_SOUND_STREAMS_TEST}"
  ${NEXT_LIBSYS_SOUND_INPUTS})

function(next_libsys_sound_streams_prof_project name source_root stage_dir profile_dir
    object_target pool_target)
  string(JSON member_count LENGTH "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" members)
  if(member_count LESS 1)
    message(FATAL_ERROR "No source-derived PROF members recorded for ${name}")
  endif()
  set(staged_sources)
  set(stage_outputs)
  math(EXPR member_last "${member_count} - 1")
  foreach(index RANGE 0 ${member_last})
    string(JSON source GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
      projects "${name}" members ${index})
    list(APPEND staged_sources "${stage_dir}/${source}")
    list(APPEND stage_outputs "${stage_dir}/${source}")
  endforeach()
  string(JSON version_source GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" version_source)
  list(APPEND staged_sources "${stage_dir}/${version_source}")
  list(APPEND stage_outputs "${stage_dir}/${version_source}")
  string(JSON adapter_count LENGTH "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" compatibility_adapters)
  if(adapter_count GREATER 0)
    math(EXPR adapter_last "${adapter_count} - 1")
    foreach(index RANGE 0 ${adapter_last})
      string(JSON adapter_path GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
        projects "${name}" compatibility_adapters ${index} staged_path)
      list(APPEND stage_outputs "${stage_dir}/${adapter_path}")
    endforeach()
  endif()
  string(JSON source_adapter_count LENGTH
    "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" source_adapters)
  if(source_adapter_count GREATER 0)
    math(EXPR source_adapter_last "${source_adapter_count} - 1")
    foreach(index RANGE 0 ${source_adapter_last})
      string(JSON adapter_path GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
        projects "${name}" source_adapters ${index} staged_path)
      list(APPEND stage_outputs "${stage_dir}/${adapter_path}")
    endforeach()
  endif()
  string(JSON staged_header_count LENGTH
    "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" staged_headers)
  if(staged_header_count GREATER 0)
    math(EXPR staged_header_last "${staged_header_count} - 1")
    foreach(index RANGE 0 ${staged_header_last})
      string(JSON staged_header_path GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
        projects "${name}" staged_headers ${index} staged_path)
      list(APPEND stage_outputs "${stage_dir}/${staged_header_path}")
    endforeach()
  endif()
  set(stage_receipt "${stage_dir}/source-stage-receipt.json")
  list(APPEND stage_outputs "${stage_receipt}")
  list(REMOVE_DUPLICATES stage_outputs)

  add_custom_command(
    OUTPUT ${stage_outputs}
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
      --manifest "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}"
      --project "${name}"
      --build-root "${CMAKE_BINARY_DIR}"
      --output-dir "${stage_dir}"
      --overlay-root "${NEXT_LIBSYS_SOUND_STREAMS_OVERLAY_ROOT}"
      --stage
    DEPENDS "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
      "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}" ${NEXT_LIBSYS_SOUND_INPUTS}
    VERBATIM
    COMMENT "Staging pinned original ${name} PROF translation units and version source")
  set_source_files_properties(${staged_sources} PROPERTIES GENERATED TRUE)

  add_library(${object_target} OBJECT EXCLUDE_FROM_ALL ${staged_sources})
  target_link_libraries(${object_target} PRIVATE next_original_policy)
  target_include_directories(${object_target} BEFORE PRIVATE "${source_root}")
  if(name STREQUAL "sound")
    # The SDK's NeXT Mach headers are installed below usr/include/mach,
    # whereas sound-33 includes <mach.h> directly as it did in the original
    # system include path. Original snd_msgs.h imports the pre-relocation
    # <kern/mach_types.h>; a narrow staged forwarding header preserves one
    # SDK type definition rather than exposing the whole source tree first.
    target_include_directories(${object_target} BEFORE PRIVATE
      "${stage_dir}/compat-include"
      "${NEXT_SYSROOT}/usr/include/mach" "${NEXT_LIBSYS_MACH_ROOT}")
  elseif(name STREQUAL "streams")
    # streams-21's archived #import <sys/port.h> comes from the matching
    # NeXTMach source tree; the 3.1 SDK exposes only mach/port.h. Its private
    # zone header is staged alone to avoid exposing unrelated legacy libc APIs.
    target_include_directories(${object_target} BEFORE PRIVATE
      "${stage_dir}/compat-include"
      "${NEXT_SYSROOT}/usr/include/mach" "${NEXT_LIBSYS_MACH_ROOT}")
  endif()
  string(JSON flag_count LENGTH "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" profile_flags)
  set(profile_flags)
  math(EXPR flag_last "${flag_count} - 1")
  foreach(index RANGE 0 ${flag_last})
    string(JSON flag GET "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
      projects "${name}" profile_flags ${index})
    if(flag STREQUAL "-I.")
      # The archived recipe's working directory is the project root; use its
      # exact absolute equivalent because Ninja builds from the binary tree.
      continue()
    endif()
    list(APPEND profile_flags "${flag}")
  endforeach()
  target_compile_options(${object_target} PRIVATE ${profile_flags})
  string(JSON compatibility_source_count LENGTH
    "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
    projects "${name}" source_compatibility_flags)
  if(compatibility_source_count GREATER 0)
    math(EXPR compatibility_source_last "${compatibility_source_count} - 1")
    foreach(index RANGE 0 ${compatibility_source_last})
      string(JSON compatibility_source MEMBER
        "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
        projects "${name}" source_compatibility_flags ${index})
      string(JSON compatibility_flag_count LENGTH
        "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
        projects "${name}" source_compatibility_flags "${compatibility_source}")
      set(compatibility_flags)
      math(EXPR compatibility_flag_last "${compatibility_flag_count} - 1")
      foreach(flag_index RANGE 0 ${compatibility_flag_last})
        string(JSON compatibility_flag GET
          "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST_JSON}"
          projects "${name}" source_compatibility_flags
          "${compatibility_source}" ${flag_index})
        list(APPEND compatibility_flags "${compatibility_flag}")
      endforeach()
      set_source_files_properties("${stage_dir}/${compatibility_source}" APPEND
        PROPERTIES COMPILE_OPTIONS "${compatibility_flags}")
    endforeach()
  endif()
  set_source_files_properties("${stage_dir}/${version_source}" PROPERTIES
    COMPILE_OPTIONS "-fkeep-static-consts")

  add_custom_target("nextstep-validate-original-${name}-prof-inputs"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
      --manifest "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}"
      --project "${name}"
      --build-root "${CMAKE_BINARY_DIR}"
      --stage-dir "${stage_dir}"
      --profile-dir "${profile_dir}"
      --validate
    VERBATIM
    COMMENT "Validating pinned original ${name} PROF inputs and output paths")
  add_dependencies(${object_target} "nextstep-validate-original-${name}-prof-inputs")

  set(object_list "${CMAKE_BINARY_DIR}/libsys-prof-object-lists/${name}.txt")
  file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/libsys-prof-object-lists")
  file(GENERATE OUTPUT "${object_list}"
    CONTENT "$<JOIN:$<TARGET_OBJECTS:${object_target}>,\n>\n")
  set(pool_outputs "${profile_dir}/profile-pool-receipt.json")
  foreach(source IN LISTS staged_sources)
    get_filename_component(member "${source}" NAME)
    string(REGEX REPLACE "\\.c$" ".o" member "${member}")
    list(APPEND pool_outputs "${profile_dir}/${member}")
  endforeach()
  add_custom_target(${pool_target}
    BYPRODUCTS ${pool_outputs}
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
      --manifest "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}"
      --project "${name}"
      --build-root "${CMAKE_BINARY_DIR}"
      --stage-dir "${stage_dir}"
      --output-dir "${profile_dir}"
      --object-list "${object_list}"
      --overlay-root "${NEXT_LIBSYS_SOUND_STREAMS_OVERLAY_ROOT}"
      --compiler "${NEXT_CLANG}"
      --compiler-target "${CMAKE_C_COMPILER_TARGET}"
      --sysroot "${CMAKE_SYSROOT}"
      --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
      --llvm-nm "${NEXT_LIBSYS_SOUND_NM}"
      --llvm-objdump "${NEXT_LIBSYS_SOUND_OBJDUMP}"
      --collect
    DEPENDS ${object_target} "${object_list}"
    VERBATIM
    COMMENT "Collecting original ${name} PROF profile_obj pool")
endfunction()

next_libsys_sound_streams_prof_project(sound "${NEXT_LIBSYS_SOUND_ROOT}"
  "${NEXT_LIBSYS_SOUND_STAGE_DIR}" "${NEXT_LIBSYS_SOUND_PROF_DIR}"
  next_original_libsound_prof_objects nextstep-original-libsound-prof-pool)
next_libsys_sound_streams_prof_project(streams "${NEXT_LIBSYS_STREAMS_ROOT}"
  "${NEXT_LIBSYS_STREAMS_STAGE_DIR}" "${NEXT_LIBSYS_STREAMS_PROF_DIR}"
  next_original_libstreams_prof_objects nextstep-original-libstreams-prof-pool)

add_custom_target(nextstep-test-original-libsys-sound-streams-prof
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_SOUND_STREAMS_TEST}"
  DEPENDS "${NEXT_LIBSYS_SOUND_STREAMS_TEST}"
    "${NEXT_LIBSYS_SOUND_STREAMS_HELPER}"
    "${NEXT_LIBSYS_SOUND_STREAMS_MANIFEST}" ${NEXT_LIBSYS_SOUND_INPUTS}
  VERBATIM
  COMMENT "Checking original sound/streams PROF source and recipe manifests")

add_custom_target(nextstep-original-libsys-sound-streams-prof-pools
  DEPENDS nextstep-original-libsound-prof-pool
    nextstep-original-libstreams-prof-pool)
