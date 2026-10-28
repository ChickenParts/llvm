# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Eight unmodified sound-33 C members and the genuine generated version member.
option(NEXT_ENABLE_ORIGINAL_SOUND_PROVIDERS "Build original sound C providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_SOUND_PROVIDERS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original sound providers require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" sound_build)
if(NOT CMAKE_BINARY_DIR STREQUAL sound_build)
  message(FATAL_ERROR "Original sound build path must be canonical")
endif()
foreach(var NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SOUND_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${var}}")
    continue()
  endif()
  file(REAL_PATH "${${var}}" ${var}_SOUND_REAL)
  cmake_path(IS_PREFIX ${var}_SOUND_REAL "${sound_build}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX sound_build "${${var}_SOUND_REAL}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Original sound output overlaps ${var}")
  endif()
endforeach()
set(sound_dir "${sound_build}/sound-providers")
set(sound_archive "${sound_dir}/libnext-original-sound-providers.a")
set(sound_receipt "${sound_dir}/receipt.json")
set(sound_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
set(sound_checker "${CMAKE_CURRENT_LIST_DIR}/check-sound-providers.rb")
set(sound_manifest "${CMAKE_CURRENT_LIST_DIR}/sound-provider-manifest.json")
set(sound_compile "${CMAKE_CURRENT_LIST_DIR}/compile-sound-provider.rb")
set(sound_archive_helper "${CMAKE_CURRENT_LIST_DIR}/archive-sound-providers.rb")
set(sound_ar "${NEXT_TOOLCHAIN_SOUND_REAL}/bin/llvm-ar")
set(sound_nm "${NEXT_TOOLCHAIN_SOUND_REAL}/bin/llvm-nm")
set(sound_names sounderror utilsound filesound editsound sounddriver accesssound convertsound performsound)
set(sound_version_requested FALSE)
if(NEXT_SOUND_VERSION_ROOT)
  if(NOT IS_DIRECTORY "${NEXT_SOUND_VERSION_ROOT}")
    message(FATAL_ERROR "Sound version receipt directory is missing")
  endif()
  file(REAL_PATH "${NEXT_SOUND_VERSION_ROOT}" sound_version_root)
  cmake_path(IS_PREFIX sound_version_root "${sound_build}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX sound_build "${sound_version_root}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Sound version input overlaps output")
  endif()
  set(sound_version_requested TRUE)
endif()
set(sound_guard --root "${sound_build}" --directory "${sound_dir}" --path "${sound_archive}" --path "${sound_archive}.provenance.json" --path "${sound_receipt}")
set(sound_objects)
set(sound_sidecars)
foreach(name IN LISTS sound_names)
  set(object "${sound_dir}/${name}.o")
  list(APPEND sound_objects "${object}")
  list(APPEND sound_sidecars "${object}.provenance.json")
  list(APPEND sound_guard --path "${object}" --path "${object}.d" --path "${object}.provenance.json")
endforeach()
if(sound_version_requested)
  list(APPEND sound_guard --path "${sound_dir}/sound_vers.o" --path "${sound_dir}/sound_vers.o.d" --path "${sound_dir}/sound_vers.o.provenance.json")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
  RESULT_VARIABLE status ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original sound output validation: ${error}")
endif()
file(REMOVE "${sound_receipt}")
foreach(var NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SOUND_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${var}}")
    message(FATAL_ERROR "Original sound require ${var}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" sound_compiler_real)
file(REAL_PATH "${NEXT_TOOLCHAIN_SOUND_REAL}/bin/clang" sound_selected_clang)
if(NOT sound_compiler_real STREQUAL sound_selected_clang)
  message(FATAL_ERROR "Original sound require NEXT_TOOLCHAIN clang")
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR "Original sound providers require O0 or O1")
endif()
set(sound_check --manifest "${sound_manifest}" --source-root "${NEXT_SOURCE_ROOT_SOUND_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" --sound-root "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" --sdk-root "${NEXT_SYSROOT_SOUND_REAL}")
execute_process(COMMAND "${NEXT_RUBY}" "${sound_checker}" ${sound_check}
  RESULT_VARIABLE status ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original sound input validation: ${error}")
endif()
file(READ "${sound_manifest}" sound_json)
string(JSON sound_count LENGTH "${sound_json}" inputs)
math(EXPR sound_last "${sound_count}-1")
set(sound_inputs)
foreach(i RANGE 0 ${sound_last})
  string(JSON root GET "${sound_json}" inputs ${i} root)
  string(JSON path GET "${sound_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(base "${NEXT_SOURCE_ROOT_SOUND_REAL}")
  elseif(root STREQUAL "kernel")
    set(base "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}")
  elseif(root STREQUAL "sound")
    set(base "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}")
  elseif(root STREQUAL "sdk")
    set(base "${NEXT_SYSROOT_SOUND_REAL}")
  else()
    message(FATAL_ERROR "Invalid sound input root")
  endif()
  list(APPEND sound_inputs "${base}/${path}")
endforeach()
file(MAKE_DIRECTORY "${sound_dir}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${sound_manifest}" "${sound_checker}" ${sound_inputs})
add_custom_target(nextstep-original-sound-provider-inputs
  COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${sound_receipt}"
  COMMAND "${NEXT_RUBY}" "${sound_checker}" ${sound_check} VERBATIM)
foreach(name IN LISTS sound_names)
  set(object "${sound_dir}/${name}.o")
  set(sound_extra)
  if(name STREQUAL "editsound")
    set(sound_extra -fgnu-knr-calls)
  elseif(name STREQUAL "sounddriver")
    set(sound_extra -fgnu-lvalue-casts)
  endif()
  add_custom_command(OUTPUT "${object}" "${object}.provenance.json" BYPRODUCTS "${object}.d"
    COMMAND "${NEXT_RUBY}" "${sound_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}" --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT_SOUND_REAL}"
      "-I${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "-I${NEXT_SOURCE_ROOT_SOUND_REAL}/libc-34.1/usr.include" "-I${NEXT_SOURCE_ROOT_SOUND_REAL}/cc-31.1/include" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}/kern"
      -DEXPORT_BOOLEAN -fnext-pointer-target-qualifier-compat ${sound_extra} -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float "-O${NEXT_OPTIMIZATION_LEVEL}" -MD -MF "${object}.d" -c "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}/${name}.c" -o "${object}"
    DEPENDS nextstep-original-sound-provider-inputs ${sound_inputs} "${NEXT_CLANG}" "${NEXT_RUBY}" "${sound_compile}" "${sound_validator}" "${sound_checker}"
    DEPFILE "${object}.d" VERBATIM)
endforeach()
add_custom_target(nextstep-original-sound-provider-objects
  COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
  COMMAND "${NEXT_RUBY}" "${sound_checker}" ${sound_check} --build-root "${sound_build}" --compiler "${NEXT_CLANG}" --nm "${sound_nm}" --profile "${NEXT_OPTIMIZATION_LEVEL}"
  DEPENDS ${sound_objects} ${sound_sidecars} "${sound_checker}" "${sound_nm}" VERBATIM)

# The complete recipe is exposed only when an independently generated receipt
# and its explicitly pinned C source are supplied. The assets in the manifest
# are shipped inputs; they are not regenerated or installed by this profile.
if(sound_version_requested)
if(NOT EXISTS "${NEXT_SOUND_VERSION_ACCEPTANCE}")
  message(FATAL_ERROR "Sound version acceptance receipt is missing")
endif()
file(REAL_PATH "${NEXT_SOUND_VERSION_ACCEPTANCE}" sound_version_acceptance)
cmake_path(IS_PREFIX sound_build "${sound_version_acceptance}" NORMALIZE acceptance_inside_output)
if(acceptance_inside_output)
  message(FATAL_ERROR "Sound version acceptance overlaps output")
endif()
get_filename_component(sound_version_acceptance_dir "${sound_version_acceptance}" DIRECTORY)
set(sound_version_args --version-root "${sound_version_root}" --version-sha256 "${NEXT_SOUND_VERSION_SHA256}" --version-acceptance "${sound_version_acceptance}" --version-acceptance-sha256 "${NEXT_SOUND_VERSION_ACCEPTANCE_SHA256}")
  set(sound_version_source "${sound_version_root}/sound-33/sound_vers.c")
  set(sound_version_inputs "${sound_version_root}/vers_string" "${sound_version_root}/results.txt" "${sound_version_root}/sound-33/cwd.txt" "${sound_version_root}/sound-33/generation.err" "${sound_version_source}" "${sound_version_root}/run.sh" "${sound_version_root}/environment.txt" "${sound_version_acceptance}" "${sound_version_acceptance_dir}/results/vers217-results.tar")
  execute_process(COMMAND "${NEXT_RUBY}" "${sound_checker}" ${sound_check} ${sound_version_args} RESULT_VARIABLE status ERROR_VARIABLE error)
  if(NOT status EQUAL 0)
    message(FATAL_ERROR "Original sound version validation: ${error}")
  endif()
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${sound_version_inputs})
  set(version_object "${sound_dir}/sound_vers.o")
  add_custom_command(OUTPUT "${version_object}" "${version_object}.provenance.json" BYPRODUCTS "${version_object}.d"
    COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
    COMMAND "${NEXT_RUBY}" "${sound_checker}" ${sound_check} ${sound_version_args}
    COMMAND "${NEXT_RUBY}" "${sound_compile}" "${version_object}.provenance.json" "${version_object}" "${NEXT_CLANG}" --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT_SOUND_REAL}"
      "-I${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "-I${NEXT_SOURCE_ROOT_SOUND_REAL}/libc-34.1/usr.include" "-I${NEXT_SOURCE_ROOT_SOUND_REAL}/cc-31.1/include" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}/kern"
      -DEXPORT_BOOLEAN -fnext-pointer-target-qualifier-compat -fkeep-static-consts -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float "-O${NEXT_OPTIMIZATION_LEVEL}" -MD -MF "${version_object}.d" -c "${sound_version_source}" -o "${version_object}"
    DEPENDS nextstep-original-sound-provider-inputs ${sound_version_inputs} "${NEXT_CLANG}" "${NEXT_RUBY}" "${sound_compile}" "${sound_checker}" "${sound_validator}"
    DEPFILE "${version_object}.d" VERBATIM)
  list(APPEND sound_objects "${version_object}")
  list(APPEND sound_sidecars "${version_object}.provenance.json")
  add_custom_command(OUTPUT "${sound_archive}" "${sound_archive}.provenance.json"
    COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
    COMMAND "${CMAKE_COMMAND}" -E rm -f "${sound_archive}"
    COMMAND "${NEXT_RUBY}" "${sound_archive_helper}" "${sound_archive}.provenance.json" "${sound_archive}" "${sound_ar}" ${sound_objects}
    DEPENDS ${sound_objects} ${sound_sidecars} "${sound_ar}" "${NEXT_RUBY}" "${sound_archive_helper}" "${sound_validator}" VERBATIM)
  add_custom_target(nextstep-original-sound-providers
    COMMAND "${NEXT_RUBY}" "${sound_validator}" ${sound_guard}
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${sound_checker}" ${sound_check} ${sound_version_args} --build-root "${sound_build}" --compiler "${NEXT_CLANG}" --ar "${sound_ar}" --nm "${sound_nm}" --receipt "${sound_receipt}" --profile "${NEXT_OPTIMIZATION_LEVEL}"
    DEPENDS "${sound_archive}" "${sound_archive}.provenance.json" "${sound_checker}" "${sound_nm}" "${sound_ar}" "${sound_validator}" "${NEXT_RUBY}" VERBATIM)
endif()

if(sound_version_requested)
  add_custom_target(nextstep-test-original-sound-providers
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-inputs.rb" "${sound_checker}" "${sound_manifest}" "${NEXT_SOURCE_ROOT_SOUND_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "${NEXT_SYSROOT_SOUND_REAL}"
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-provenance.rb" "${sound_checker}" "${sound_manifest}" "${NEXT_SOURCE_ROOT_SOUND_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "${NEXT_SYSROOT_SOUND_REAL}" "${sound_build}" "${NEXT_CLANG}" "${sound_nm}" "${NEXT_OPTIMIZATION_LEVEL}"
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-archive.rb" "${sound_checker}" "${sound_manifest}" "${NEXT_SOURCE_ROOT_SOUND_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "${NEXT_SYSROOT_SOUND_REAL}" "${sound_build}" "${NEXT_CLANG}" "${sound_ar}" "${sound_nm}" "${NEXT_OPTIMIZATION_LEVEL}" "${sound_version_root}" "${NEXT_SOUND_VERSION_SHA256}" "${sound_version_acceptance}" "${NEXT_SOUND_VERSION_ACCEPTANCE_SHA256}"
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-warnings.rb" "${sound_build}"
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-version.rb" "${sound_build}" "${sound_nm}" "${sound_version_source}"
    COMMAND "${CMAKE_COMMAND}" -E env "TMPDIR=${sound_build}" "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-sound-config.rb" "${CMAKE_CURRENT_LIST_FILE}" "${NEXT_SOURCE_ROOT_SOUND_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_SOUND_REAL}" "${NEXT_SOUND_SOURCE_ROOT_SOUND_REAL}" "${NEXT_SYSROOT_SOUND_REAL}" "${NEXT_TOOLCHAIN_SOUND_REAL}" "${NEXT_CLANG}" "${CMAKE_COMMAND}" "${CMAKE_MAKE_PROGRAM}" "${sound_build}"
    DEPENDS nextstep-original-sound-providers VERBATIM)
endif()
