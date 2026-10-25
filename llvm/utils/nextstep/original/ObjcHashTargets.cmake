# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Focused native object providers for the original NeXT Objective-C hash APIs.
option(NEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS
  "Build unchanged original NeXT Objective-C hash providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original Objective-C hash providers require the Ninja generator")
endif()

foreach(required NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  if(NOT DEFINED ${required} OR NOT IS_DIRECTORY "${${required}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS requires ${required} to name an existing input directory")
  endif()
  file(REAL_PATH "${${required}}" "${required}_REAL")
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_objc_hash_output)
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  set(next_objc_hash_input "${${input}_REAL}")
  cmake_path(IS_PREFIX next_objc_hash_input
    "${next_objc_hash_output}" NORMALIZE output_inside_input)
  cmake_path(IS_PREFIX next_objc_hash_output
    "${next_objc_hash_input}" NORMALIZE input_inside_output)
  if(output_inside_input OR input_inside_output)
    message(FATAL_ERROR
      "Objective-C hash build directory overlaps canonical ${input}: ${next_objc_hash_input}")
  endif()
endforeach()

function(next_objc_hash_reject_symlink_components path description)
  get_filename_component(path_absolute "${path}" ABSOLUTE)
  cmake_path(IS_PREFIX next_objc_hash_output
    "${path_absolute}" NORMALIZE inside_output)
  if(NOT inside_output)
    message(FATAL_ERROR
      "Objective-C hash ${description} is outside its managed output root: ${path_absolute}")
  endif()
  set(cursor "${path_absolute}")
  while(TRUE)
    if(IS_SYMLINK "${cursor}")
      message(FATAL_ERROR
        "Objective-C hash ${description} contains symlink component: ${cursor}")
    endif()
    if(cursor STREQUAL next_objc_hash_output)
      break()
    endif()
    get_filename_component(parent "${cursor}" DIRECTORY)
    if(parent STREQUAL cursor)
      message(FATAL_ERROR
        "Objective-C hash ${description} does not reach the managed output root")
    endif()
    set(cursor "${parent}")
  endwhile()
endfunction()

set(next_objc_hash_build_dir "${next_objc_hash_output}/objc-hash-providers")
set(next_objc_hash_objects_json "${next_objc_hash_build_dir}/objects.json")
set(next_objc_hash_symbols_json "${next_objc_hash_build_dir}/symbols.json")
next_objc_hash_reject_symlink_components(
  "${next_objc_hash_build_dir}" "build directory")
foreach(managed_file objects.json symbols.json)
  next_objc_hash_reject_symlink_components(
    "${next_objc_hash_build_dir}/${managed_file}" "output file")
endforeach()

if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "Original Objective-C hash providers require next_original_common_policy and next_original_soft_float_policy")
endif()
foreach(required NEXT_CLANG NEXT_RUBY)
  if(NOT DEFINED ${required} OR NOT EXISTS "${${required}}" OR
     IS_DIRECTORY "${${required}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS requires ${required}")
  endif()
endforeach()
set(NEXT_OBJC_HASH_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original Objective-C hash providers")
set(NEXT_OBJC_HASH_READOBJ "${NEXT_TOOLCHAIN}/bin/llvm-readobj"
  CACHE FILEPATH "Native object ABI inspector for original Objective-C hash providers")
foreach(tool NEXT_CLANG NEXT_OBJC_HASH_NM NEXT_OBJC_HASH_READOBJ NEXT_RUBY
    CMAKE_MAKE_PROGRAM)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original Objective-C hash provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" next_objc_hash_tool)
  cmake_path(IS_PREFIX next_objc_hash_output
    "${next_objc_hash_tool}" NORMALIZE output_contains_tool)
  if(output_contains_tool)
    message(FATAL_ERROR
      "Objective-C hash build directory overlaps ${tool}: ${next_objc_hash_tool}")
  endif()
endforeach()

set(next_objc_hash_manifest
  "${CMAKE_CURRENT_LIST_DIR}/objc-hash-providers-manifest.txt")
set(next_objc_hash_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-objc-hash-providers.rb")
set(next_objc_hash_test
  "${CMAKE_CURRENT_LIST_DIR}/test-objc-hash-providers.rb")
set(next_objc_hash_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}" "${next_objc_hash_manifest}"
    "${next_objc_hash_checker}" "${next_objc_hash_test}"
    "${next_objc_hash_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original Objective-C hash input: ${input}")
  endif()
endforeach()

set(next_objc_hash_identity_inputs)
file(STRINGS "${next_objc_hash_manifest}" next_objc_hash_manifest_lines)
foreach(line IN LISTS next_objc_hash_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  if(kind STREQUAL "makefile" OR kind STREQUAL "source" OR
     kind STREQUAL "header")
    list(GET fields 1 root_name)
    list(GET fields 2 relative_path)
    if(root_name STREQUAL "source")
      set(root "${NEXT_SOURCE_ROOT_REAL}")
    elseif(root_name STREQUAL "kernel")
      set(root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}")
    elseif(root_name STREQUAL "sdk")
      set(root "${NEXT_SYSROOT_REAL}")
    else()
      message(FATAL_ERROR
        "Unsupported Objective-C hash manifest root: ${root_name}")
    endif()
    list(APPEND next_objc_hash_identity_inputs "${root}/${relative_path}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_objc_hash_manifest}"
  "${next_objc_hash_checker}" "${next_objc_hash_test}"
  "${next_objc_hash_output_validator}"
  "${NEXT_CLANG}" "${NEXT_OBJC_HASH_NM}" "${NEXT_OBJC_HASH_READOBJ}"
  "${NEXT_RUBY}" "${CMAKE_MAKE_PROGRAM}"
  ${next_objc_hash_identity_inputs})

set(next_objc_hash_check_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  --sysroot "${NEXT_SYSROOT_REAL}"
  --manifest "${next_objc_hash_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_checker}"
    ${next_objc_hash_check_args}
  RESULT_VARIABLE next_objc_hash_identity_status
  OUTPUT_VARIABLE next_objc_hash_identity_output
  ERROR_VARIABLE next_objc_hash_identity_error)
if(NOT next_objc_hash_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original Objective-C hash source identity check failed:\n${next_objc_hash_identity_output}${next_objc_hash_identity_error}")
endif()

add_custom_target(nextstep-original-objc-hash-providers-source-identity
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_checker}"
    ${next_objc_hash_check_args}
  DEPENDS "${next_objc_hash_checker}" "${next_objc_hash_manifest}"
    ${next_objc_hash_identity_inputs}
  VERBATIM)

set(next_objc_hash_libc_include
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include")
set(next_objc_hash_objc_include "${NEXT_SOURCE_ROOT_REAL}/objc-34")
set(next_objc_hash_kernel_include
  "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}/kern")
set(next_objc_hash_kernel_root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}")
foreach(include_dir "${next_objc_hash_libc_include}"
    "${next_objc_hash_objc_include}" "${next_objc_hash_kernel_include}"
    "${next_objc_hash_kernel_root}")
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original Objective-C hash recipe include directory: ${include_dir}")
  endif()
endforeach()

set(next_objc_hash_hashtable
  "${next_objc_hash_objc_include}/hashtable.m")
set(next_objc_hash_globaltext
  "${next_objc_hash_objc_include}/objc-globaltext.m")
foreach(source "${next_objc_hash_hashtable}" "${next_objc_hash_globaltext}")
  get_filename_component(stem "${source}" NAME)
  string(REPLACE ".m" "" target_stem "${stem}")
  add_library("next_original_objc_hash_${target_stem}" OBJECT EXCLUDE_FROM_ALL
    "${source}")
  target_include_directories("next_original_objc_hash_${target_stem}"
    BEFORE PRIVATE "${next_objc_hash_libc_include}"
      "${next_objc_hash_objc_include}" "${next_objc_hash_kernel_include}"
      "${next_objc_hash_kernel_root}")
  # Original default CFLAGS=COMMONFLAGS=-Wimplicit; OBJCFLAGS is empty.
  # O0/O1 are qualification levels, and the historical -pg -O profile recipe
  # is pinned in the manifest but is deliberately not used here.
  target_compile_options("next_original_objc_hash_${target_stem}" PRIVATE
    -Wimplicit)
  target_link_libraries("next_original_objc_hash_${target_stem}" PRIVATE
    next_original_common_policy next_original_soft_float_policy)
  add_dependencies("next_original_objc_hash_${target_stem}"
    nextstep-original-objc-hash-providers-source-identity)
endforeach()

set(next_objc_hash_object_items
  "$<TARGET_OBJECTS:next_original_objc_hash_hashtable>"
  "$<TARGET_OBJECTS:next_original_objc_hash_objc-globaltext>")
set(next_objc_hash_objects_content "{\n  \"object_paths\": [")
set(next_objc_hash_first_object TRUE)
foreach(object IN LISTS next_objc_hash_object_items)
  string(REPLACE "\\" "\\\\" json_object "${object}")
  string(REPLACE "\"" "\\\"" json_object "${json_object}")
  if(next_objc_hash_first_object)
    string(APPEND next_objc_hash_objects_content "\n    \"${json_object}\"")
    set(next_objc_hash_first_object FALSE)
  else()
    string(APPEND next_objc_hash_objects_content ",\n    \"${json_object}\"")
  endif()
endforeach()
string(APPEND next_objc_hash_objects_content "\n  ]\n}\n")

set(next_objc_hash_declared_output_args
  --root "${next_objc_hash_output}"
  --directory "${next_objc_hash_build_dir}"
  --path "${next_objc_hash_objects_json}"
  --path "${next_objc_hash_symbols_json}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_output_validator}"
    ${next_objc_hash_declared_output_args}
  RESULT_VARIABLE next_objc_hash_output_status
  OUTPUT_VARIABLE next_objc_hash_output_output
  ERROR_VARIABLE next_objc_hash_output_error)
if(NOT next_objc_hash_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original Objective-C hash output path validation failed:\n${next_objc_hash_output_output}${next_objc_hash_output_error}")
endif()

file(MAKE_DIRECTORY "${next_objc_hash_build_dir}")
add_custom_target(nextstep-original-objc-hash-providers-output-path-identity
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_output_validator}"
    --root "${next_objc_hash_output}"
    --objects-json "${next_objc_hash_objects_json}"
  DEPENDS "${next_objc_hash_output_validator}"
    "${next_objc_hash_objects_json}"
  VERBATIM)
foreach(object_target next_original_objc_hash_hashtable
    next_original_objc_hash_objc-globaltext)
  add_dependencies(${object_target}
    nextstep-original-objc-hash-providers-output-path-identity)
endforeach()

file(GENERATE OUTPUT "${next_objc_hash_objects_json}"
  CONTENT "${next_objc_hash_objects_content}")

add_custom_target(nextstep-original-objc-hash-providers
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_checker}"
    ${next_objc_hash_check_args}
    --objects-json "${next_objc_hash_objects_json}"
    --build-root "${CMAKE_BINARY_DIR}"
    --nm "${NEXT_OBJC_HASH_NM}"
    --readobj "${NEXT_OBJC_HASH_READOBJ}"
    --ninja "${CMAKE_MAKE_PROGRAM}"
    --symbol-report "${next_objc_hash_symbols_json}"
  DEPENDS next_original_objc_hash_hashtable
    next_original_objc_hash_objc-globaltext
    nextstep-original-objc-hash-providers-source-identity
    "${next_objc_hash_checker}" "${next_objc_hash_manifest}"
    "${NEXT_OBJC_HASH_NM}" "${NEXT_OBJC_HASH_READOBJ}"
    "${CMAKE_MAKE_PROGRAM}"
  VERBATIM)
add_custom_target(nextstep-test-original-objc-hash-providers
  COMMAND "${NEXT_RUBY}" "${next_objc_hash_test}"
    --source-root "${NEXT_SOURCE_ROOT_REAL}"
    --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
    --sysroot "${NEXT_SYSROOT_REAL}"
    --manifest "${next_objc_hash_manifest}"
  DEPENDS "${next_objc_hash_checker}" "${next_objc_hash_test}"
    "${next_objc_hash_manifest}" ${next_objc_hash_identity_inputs}
  VERBATIM)

message(STATUS
  "Configuring the two unchanged original Objective-C hash provider objects at the default non-profile recipe; no runtime closure claim")
