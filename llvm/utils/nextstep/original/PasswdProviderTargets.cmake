# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
option(NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS
  "Build the qualified original 41-object passwd provider closure" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS)
  return()
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^[01]$")
  message(FATAL_ERROR "Original passwd providers are qualified only at O0/O1")
endif()

set(next_passwd_root_names source kernel sdk toolchain mach netinfo)
set(next_passwd_root_vars NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
  NEXT_TOOLCHAIN NEXT_LIBC_PASSWD_MACH_DIR NEXT_LIBC_PASSWD_NETINFO_DIR)
set(next_passwd_check_args)
foreach(index RANGE 0 5)
  list(GET next_passwd_root_names ${index} name)
  list(GET next_passwd_root_vars ${index} variable)
  if(NOT IS_DIRECTORY "${${variable}}")
    message(FATAL_ERROR "Original passwd providers require ${variable}")
  endif()
  file(REAL_PATH "${${variable}}" next_passwd_${name})
  cmake_path(IS_PREFIX next_output "${next_passwd_${name}}" NORMALIZE contains_input)
  cmake_path(IS_PREFIX next_passwd_${name} "${next_output}" NORMALIZE contains_output)
  if(contains_input OR contains_output)
    message(FATAL_ERROR "Original passwd output overlaps ${variable}")
  endif()
  list(APPEND next_passwd_check_args --root "${name}=${next_passwd_${name}}")
endforeach()
if(NOT CMAKE_BINARY_DIR STREQUAL next_output)
  message(FATAL_ERROR "Original passwd build path must be canonical and non-symlinked")
endif()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" next_passwd_module)
cmake_path(IS_PREFIX next_output "${next_passwd_module}" NORMALIZE contains_module)
cmake_path(IS_PREFIX next_passwd_module "${next_output}" NORMALIZE contains_module_output)
if(contains_module OR contains_module_output)
  message(FATAL_ERROR "Original passwd output overlaps its maintained build module")
endif()
set(next_passwd_manifest "${CMAKE_CURRENT_LIST_DIR}/libc-passwd-provider-manifest.json")
set(next_passwd_checker "${CMAKE_CURRENT_LIST_DIR}/check-libc-passwd-providers.rb")
set(next_passwd_test "${CMAKE_CURRENT_LIST_DIR}/test-libc-passwd-providers.rb")
set(next_passwd_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
list(APPEND next_passwd_check_args --manifest "${next_passwd_manifest}")
set(next_passwd_mc "${next_passwd_toolchain}/bin/llvm-mc")
set(next_passwd_nm "${next_passwd_toolchain}/bin/llvm-nm")
foreach(tool "${NEXT_CLANG}" "${next_passwd_mc}" "${next_passwd_nm}" "${NEXT_RUBY}")
  if(NOT EXISTS "${tool}" OR IS_DIRECTORY "${tool}")
    message(FATAL_ERROR "Missing original passwd provider tool: ${tool}")
  endif()
endforeach()
execute_process(COMMAND "${NEXT_RUBY}" "${next_passwd_checker}"
  ${next_passwd_check_args} RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original passwd identity check failed:\n${output}${error}")
endif()

file(READ "${next_passwd_manifest}" next_passwd_manifest_json)
string(JSON count LENGTH "${next_passwd_manifest_json}" files)
math(EXPR last "${count} - 1")
set(next_passwd_identity_inputs)
foreach(index RANGE 0 ${last})
  string(JSON root GET "${next_passwd_manifest_json}" files ${index} root)
  string(JSON path GET "${next_passwd_manifest_json}" files ${index} path)
  list(APPEND next_passwd_identity_inputs "${next_passwd_${root}}/${path}")
endforeach()
set(next_passwd_dir "${next_output}/libc-passwd-providers")
set(next_passwd_objects_json "${next_passwd_dir}/objects.json")
set(next_passwd_guards_json "${next_passwd_dir}/output-guards.json")
set(next_passwd_output_args --root "${next_output}" --directory "${next_passwd_dir}"
  --path "${next_passwd_objects_json}" --path "${next_passwd_guards_json}")
set(next_passwd_objects)
set(next_passwd_outputs)
foreach(index RANGE 0 40)
  string(JSON name GET "${next_passwd_manifest_json}" sources ${index} name)
  string(JSON language GET "${next_passwd_manifest_json}" sources ${index} language)
  list(APPEND next_passwd_objects "${next_passwd_dir}/${name}.o")
  list(APPEND next_passwd_outputs "${next_passwd_dir}/${name}.o" "${next_passwd_dir}/${name}.o.d")
  if(language STREQUAL "asm")
    list(APPEND next_passwd_outputs "${next_passwd_dir}/${name}.pp.s")
  endif()
endforeach()
foreach(path IN LISTS next_passwd_outputs)
  list(APPEND next_passwd_output_args --path "${path}")
endforeach()
# Validate metadata paths before file(GENERATE), including hard-link aliases.
execute_process(COMMAND "${NEXT_RUBY}" "${next_passwd_validator}"
  ${next_passwd_output_args} RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original passwd output check failed:\n${output}${error}")
endif()
file(MAKE_DIRECTORY "${next_passwd_dir}")
list(JOIN next_passwd_objects "\",\n    \"" next_passwd_object_list)
list(JOIN next_passwd_outputs "\",\n    \"" next_passwd_output_list)
file(GENERATE OUTPUT "${next_passwd_objects_json}"
  CONTENT "{\n  \"object_paths\": [\n    \"${next_passwd_object_list}\"\n  ]\n}\n")
file(GENERATE OUTPUT "${next_passwd_guards_json}"
  CONTENT "{\n  \"object_paths\": [\n    \"${next_passwd_output_list}\"\n  ]\n}\n")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_passwd_manifest}" "${next_passwd_checker}"
  "${next_passwd_validator}" ${next_passwd_identity_inputs})
add_custom_target(nextstep-original-libc-passwd-provider-inputs
  COMMAND "${NEXT_RUBY}" "${next_passwd_checker}" ${next_passwd_check_args}
  COMMAND "${NEXT_RUBY}" "${next_passwd_validator}" ${next_passwd_output_args}
  VERBATIM)

set(next_passwd_libc "${next_passwd_source}/libc-34.1/libc")
set(next_passwd_includes
  "-I${next_passwd_netinfo}" "-I${next_passwd_mach}"
  "-I${next_passwd_libc}" "-I${next_passwd_source}/libc-34.1/usr.include"
  "-I${next_passwd_kernel}" "-I${next_passwd_sdk}/usr/include/defaults")
foreach(index RANGE 0 40)
  string(JSON source GET "${next_passwd_manifest_json}" sources ${index})
  foreach(key name language root path)
    string(JSON ${key} GET "${source}" ${key})
  endforeach()
  set(input "${next_passwd_${root}}/${path}")
  set(object "${next_passwd_dir}/${name}.o")
  string(JSON flag_count LENGTH "${source}" flags)
  set(flags)
  if(flag_count GREATER 0)
    math(EXPR flag_last "${flag_count} - 1")
    foreach(flag_index RANGE 0 ${flag_last})
      string(JSON flag GET "${source}" flags ${flag_index})
      list(APPEND flags "${flag}")
    endforeach()
  endif()
  if(language STREQUAL "c")
    add_custom_command(OUTPUT "${object}"
      COMMAND "${NEXT_RUBY}" "${next_passwd_validator}" ${next_passwd_output_args}
      COMMAND "${NEXT_CLANG}" ${NEXT_RUNTIME_RESOURCE_DIR_FLAG}
        --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}"
        -D__GNU__=1 ${next_passwd_includes} -g -mcpu=M68040 -std=gnu89
        -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic
        -fno-unwind-tables -fno-asynchronous-unwind-tables
        "-O${NEXT_OPTIMIZATION_LEVEL}" -msoft-float ${flags}
        -MD -MF "${object}.d" -c "${input}" -o "${object}"
      DEPENDS ${next_passwd_identity_inputs} "${NEXT_CLANG}"
        nextstep-original-libc-passwd-provider-inputs
      DEPFILE "${object}.d" VERBATIM)
  else()
    set(preprocessed "${next_passwd_dir}/${name}.pp.s")
    add_custom_command(OUTPUT "${object}" "${preprocessed}"
      COMMAND "${NEXT_RUBY}" "${next_passwd_validator}" ${next_passwd_output_args}
      COMMAND "${NEXT_CLANG}" ${NEXT_RUNTIME_RESOURCE_DIR_FLAG}
        --target=m68k-next-nextstep -E -x assembler-with-cpp
        -DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash "-O${NEXT_OPTIMIZATION_LEVEL}" -g
        "-I${next_passwd_libc}/next" "-I${next_passwd_source}/libc-34.1/usr.include"
        "-I${next_passwd_kernel}" -MD -MF "${object}.d"
        "${input}" -o "${preprocessed}"
      COMMAND "${next_passwd_mc}" -triple=m68k-next-nextstep -mcpu=M68040
        -m68k-register-prefix-optional -filetype=obj "${preprocessed}" -o "${object}"
      DEPENDS ${next_passwd_identity_inputs} "${NEXT_CLANG}" "${next_passwd_mc}"
        nextstep-original-libc-passwd-provider-inputs
      DEPFILE "${object}.d" VERBATIM)
  endif()
endforeach()
add_custom_target(nextstep-original-libc-passwd-providers
  COMMAND "${NEXT_RUBY}" "${next_passwd_checker}" ${next_passwd_check_args}
    --objects-json "${next_passwd_objects_json}" --build-root "${next_output}"
    --profile "${NEXT_OPTIMIZATION_LEVEL}" --nm "${next_passwd_nm}"
  DEPENDS ${next_passwd_objects} nextstep-original-libc-passwd-provider-inputs VERBATIM)
add_custom_target(nextstep-test-original-libc-passwd-providers
  COMMAND "${NEXT_RUBY}" "${next_passwd_test}" ${next_passwd_check_args}
    --build-root "${next_output}" --profile "${NEXT_OPTIMIZATION_LEVEL}" --nm "${next_passwd_nm}"
  DEPENDS nextstep-original-libc-passwd-providers VERBATIM)
