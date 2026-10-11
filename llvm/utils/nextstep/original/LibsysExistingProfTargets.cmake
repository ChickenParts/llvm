# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Profile the maintained ordinary libm, Objective-C runtime, and libdb source sets.

if(NOT DEFINED NEXT_SOURCE_ROOT OR NOT DEFINED NEXT_TOOLCHAIN OR NOT DEFINED NEXT_RUBY)
  message(FATAL_ERROR "LibsysExistingProfTargets.cmake requires source root, toolchain, and Ruby")
endif()
foreach(next_required_target next_libm next_objc_runtime next_libdb)
  if(NOT TARGET "${next_required_target}")
    message(FATAL_ERROR "Missing standard NeXT library target ${next_required_target}")
  endif()
endforeach()

# CMake emits compile_commands.json for the exact per-source PROF command
# receipt consumed after the archive is built.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

set(NEXT_LIBSYS_EXISTING_PROF_DIR "${CMAKE_BINARY_DIR}/libsys-existing-prof")
set(NEXT_LIBSYS_EXISTING_PROF_ARCHIVE_DIR "${NEXT_LIBSYS_EXISTING_PROF_DIR}/archives")
set(NEXT_LIBSYS_EXISTING_PROF_VERSION_DIR "${NEXT_LIBSYS_EXISTING_PROF_DIR}/version")
set(NEXT_LIBSYS_EXISTING_PROF_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-existing-prof-archive.rb")
set(NEXT_LIBSYS_EXISTING_PROF_VERSION_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libsys-prof-version.rb")
set(NEXT_LIBSYS_EXISTING_PROF_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libsys-existing-prof-manifest.txt")

add_custom_target(nextstep-test-libsys-existing-prof
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_EXISTING_PROF_VERSION_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libsys-existing-prof.rb"
  DEPENDS "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}"
    "${NEXT_LIBSYS_EXISTING_PROF_VERSION_HELPER}"
    "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libsys-existing-prof.rb"
  VERBATIM)

function(next_libsys_existing_prof_clone source_target profile_target output_name group)
  get_target_property(profile_sources "${source_target}" SOURCES)
  if(NOT profile_sources)
    message(FATAL_ERROR "Standard target ${source_target} has no sources")
  endif()

  set(version_name "${group}_vers")
  set(version_source "${NEXT_LIBSYS_EXISTING_PROF_VERSION_DIR}/${version_name}.c")
  set(version_receipt "${NEXT_LIBSYS_EXISTING_PROF_VERSION_DIR}/${version_name}-receipt.json")
  set(source_project_dir "")
  if(group STREQUAL "libm")
    set(source_project_dir "libm-11")
  elseif(group STREQUAL "objc")
    set(source_project_dir "objc-34")
  elseif(group STREQUAL "db")
    set(source_project_dir "libdb-25")
  else()
    message(FATAL_ERROR "Unsupported existing libsys PROF group ${group}")
  endif()

  add_custom_command(OUTPUT "${version_source}" "${version_receipt}"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_EXISTING_PROF_VERSION_HELPER}"
      --group "${group}"
      --source-root "${NEXT_SOURCE_ROOT}"
      --output-root "${CMAKE_BINARY_DIR}"
      --output-dir "${NEXT_LIBSYS_EXISTING_PROF_VERSION_DIR}"
      --manifest "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
    DEPENDS "${NEXT_LIBSYS_EXISTING_PROF_VERSION_HELPER}"
      "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}"
      "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
      "${NEXT_SOURCE_ROOT}/${source_project_dir}/Makefile"
      "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/vers_string.csh"
    COMMENT "Generating original ${group} PROF -l version source"
    VERBATIM)
  set_source_files_properties("${version_source}" PROPERTIES GENERATED TRUE)

  if(group STREQUAL "libm")
    # libm's historical root FILES place libm_vers.o between the 23 root
    # C objects and the seven IEEE/Makefile MORE objects.
    set(ordered_sources)
    set(source_index 0)
    foreach(source IN LISTS profile_sources)
      list(APPEND ordered_sources "${source}")
      math(EXPR source_index "${source_index} + 1")
      if(source_index EQUAL 23)
        list(APPEND ordered_sources "${version_source}")
      endif()
    endforeach()
    if(NOT source_index EQUAL 30)
      message(FATAL_ERROR "libm source membership changed: expected 30 C files")
    endif()
  else()
    set(ordered_sources ${profile_sources} "${version_source}")
  endif()

  add_library("${profile_target}" STATIC EXCLUDE_FROM_ALL ${ordered_sources})
  set_target_properties("${profile_target}" PROPERTIES
    OUTPUT_NAME "${output_name}"
    ARCHIVE_OUTPUT_DIRECTORY "${NEXT_LIBSYS_EXISTING_PROF_ARCHIVE_DIR}")

  foreach(property COMPILE_DEFINITIONS COMPILE_OPTIONS)
    get_target_property(value "${source_target}" "${property}")
    if(value AND NOT value MATCHES "-NOTFOUND$")
      if(property STREQUAL "COMPILE_DEFINITIONS")
        target_compile_definitions("${profile_target}" PRIVATE ${value})
      else()
        target_compile_options("${profile_target}" PRIVATE ${value})
      endif()
    endif()
  endforeach()
  get_target_property(include_dirs "${source_target}" INCLUDE_DIRECTORIES)
  if(include_dirs AND NOT include_dirs MATCHES "-NOTFOUND$")
    target_include_directories("${profile_target}" BEFORE PRIVATE ${include_dirs})
  endif()
  get_target_property(system_include_dirs "${source_target}" SYSTEM_INCLUDE_DIRECTORIES)
  if(system_include_dirs AND NOT system_include_dirs MATCHES "-NOTFOUND$")
    target_include_directories("${profile_target}" SYSTEM PRIVATE ${system_include_dirs})
  endif()
  get_target_property(link_libraries "${source_target}" LINK_LIBRARIES)
  if(link_libraries AND NOT link_libraries MATCHES "-NOTFOUND$")
    target_link_libraries("${profile_target}" PRIVATE ${link_libraries})
  endif()

  # The historical PROF flags are project-specific. Keep -pg scoped to
  # compiler-produced C/Objective-C units; objc-msg.s remains uninstrumented.
  target_compile_options("${profile_target}" PRIVATE
    "$<$<COMPILE_LANGUAGE:C>:-pg>"
    "$<$<COMPILE_LANGUAGE:C>:-fno-omit-frame-pointer>"
    "$<$<COMPILE_LANGUAGE:OBJC>:-pg>"
    "$<$<COMPILE_LANGUAGE:OBJC>:-fno-omit-frame-pointer>")
  if(group STREQUAL "objc")
    target_compile_options("${profile_target}" PRIVATE -Wimplicit)
  elseif(group STREQUAL "db")
    target_compile_options("${profile_target}" PRIVATE -g)
  endif()

  set(archive_path "${NEXT_LIBSYS_EXISTING_PROF_ARCHIVE_DIR}/lib${output_name}${CMAKE_STATIC_LIBRARY_SUFFIX}")
  set(receipt_path "${NEXT_LIBSYS_EXISTING_PROF_ARCHIVE_DIR}/${group}-receipt.json")
  add_custom_target("next_libsys_prof_${group}_paths"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}" --validate-paths
      --output-root "${CMAKE_BINARY_DIR}"
      --archive "${archive_path}"
      --receipt "${receipt_path}"
      --source-root "${NEXT_SOURCE_ROOT}"
    DEPENDS "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}"
      "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
    VERBATIM)
  add_dependencies("${profile_target}" "next_libsys_prof_${group}_paths")

  set(checker_args
    --group "${group}"
    --archive "$<TARGET_FILE:${profile_target}>"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --source-root "${NEXT_SOURCE_ROOT}"
    --build-root "${CMAKE_BINARY_DIR}"
    --output-root "${CMAKE_BINARY_DIR}"
    --receipt "${receipt_path}"
    --manifest "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
    --compile-commands "${CMAKE_BINARY_DIR}/compile_commands.json"
    --object-dir "CMakeFiles/${profile_target}.dir"
    --target "${profile_target}"
    --compiler "${NEXT_CLANG}"
    --version-source "${version_source}"
    --version-receipt "${version_receipt}")
  set(checker_depends
    "${profile_target}" "$<TARGET_FILE:${profile_target}>"
    "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}"
    "${NEXT_LIBSYS_EXISTING_PROF_MANIFEST}"
    "${NEXT_SOURCE_ROOT}/${source_project_dir}/Makefile"
    "${NEXT_SOURCE_ROOT}/build_files-15.0.1/Makefile.lib"
    "${NEXT_SOURCE_ROOT}/build_files-15.0.1/Makefile.common"
    "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/vers_string.csh"
    "${CMAKE_BINARY_DIR}/compile_commands.json"
    "${NEXT_TOOLCHAIN}/bin/llvm-ar" "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    "${NEXT_CLANG}" "${NEXT_RUBY}" "${version_source}" "${version_receipt}")

  if(group STREQUAL "libm")
    set(adapter_root "${CMAKE_BINARY_DIR}/libm-sdk-adapter")
    list(APPEND checker_args
      --stage-root "${adapter_root}"
      --adapter-root "${adapter_root}"
      --adapter-receipt "${adapter_root}/inputs.json"
      --sysroot "${NEXT_SYSROOT}")
    list(APPEND checker_depends
      "${adapter_root}/inputs.json" "${adapter_root}/math.h"
      "${adapter_root}/ansi/m68k/math.h"
      "${NEXT_SYSROOT}/usr/include/ansi/math.h"
      "${NEXT_SYSROOT}/usr/include/ansi/m68k/math.h"
      "${CMAKE_CURRENT_LIST_DIR}/prepare-libm-sdk.rb")
  elseif(group STREQUAL "objc")
    set(stage_root "${CMAKE_BINARY_DIR}/original-objc/objc-34-compat")
    list(APPEND checker_args --stage-root "${stage_root}")
    list(APPEND checker_depends
      "${stage_root}/inputs.json" "${CMAKE_CURRENT_LIST_DIR}/prepare-objc.rb")
  elseif(group STREQUAL "db")
    set(stage_root "${CMAKE_BINARY_DIR}/libdb-25-compat")
    list(APPEND checker_args --stage-root "${stage_root}")
    list(APPEND checker_depends
      "${stage_root}/.prepare-libdb-fingerprint"
      "${CMAKE_CURRENT_LIST_DIR}/prepare-libdb.rb"
      "${CMAKE_CURRENT_LIST_DIR}/libdb-compat.patch")
  endif()

  add_custom_command(OUTPUT "${receipt_path}"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_EXISTING_PROF_CHECKER}" ${checker_args}
    DEPENDS ${checker_depends}
    COMMENT "Checking exact ${group} PROF recipe, instrumentation, and archive provenance"
    VERBATIM)
  if(group STREQUAL "db")
    set(public_target nextstep-original-libdb-prof)
  else()
    set(public_target "nextstep-original-${group}-prof")
  endif()
  add_custom_target("${public_target}"
    DEPENDS "${profile_target}" "${receipt_path}")
endfunction()

next_libsys_existing_prof_clone(next_libm next_libm_prof m_p libm)
next_libsys_existing_prof_clone(next_objc_runtime next_objc_runtime_prof objc_p objc)
next_libsys_existing_prof_clone(next_libdb next_libdb_prof db_p db)

add_custom_target(nextstep-original-libsys-existing-prof
  DEPENDS nextstep-original-libm-prof nextstep-original-objc-prof nextstep-original-libdb-prof)
