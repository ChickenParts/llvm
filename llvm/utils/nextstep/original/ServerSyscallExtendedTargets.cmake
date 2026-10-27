# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Sixteen original WindowServer syscall veneers; separate, default-off profile.
option(NEXT_ENABLE_ORIGINAL_LIBC_SERVER_SYSCALLS_EXTENDED "Build original server syscall providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_SERVER_SYSCALLS_EXTENDED)
  return()
endif()
set(server_dir "${CMAKE_CURRENT_LIST_DIR}")
set(validator "${server_dir}/validate-provider-outputs.rb")
set(build_dir "${CMAKE_BINARY_DIR}/libc-server-syscalls-extended")
set(receipt "${build_dir}/receipt.json")
set(stems chdir chmod creat dup dup2 execve getgroups getpagesize mmap setgroups setregid setreuid setrlimit umask execv pipe)
set(output_args --root "${CMAKE_BINARY_DIR}" --directory "${build_dir}"
  --path "${receipt}" --path "${build_dir}/objects.json"
  --path "${build_dir}/libnext-original-libc-server-syscalls-extended.a")
foreach(stem IN LISTS stems)
  foreach(suffix .o .o.json .pp.s .pp.s.d)
    list(APPEND output_args --path "${build_dir}/${stem}${suffix}")
  endforeach()
endforeach()
execute_process(COMMAND "${NEXT_RUBY}" "${validator}" ${output_args}
  COMMAND_ERROR_IS_FATAL ANY)
set(missing_inputs)
file(REAL_PATH "${CMAKE_BINARY_DIR}" output_root)
foreach(root NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${root}}")
    list(APPEND missing_inputs "${root}")
    continue()
  endif()
  file(REAL_PATH "${${root}}" ${root})
  file(REAL_PATH "${CMAKE_BINARY_DIR}" output_root)
  cmake_path(IS_PREFIX ${root} "${output_root}" NORMALIZE output_in_input)
  cmake_path(IS_PREFIX output_root "${${root}}" NORMALIZE input_in_output)
  if(output_in_input OR input_in_output)
    message(FATAL_ERROR "Server syscall build directory overlaps ${root}")
  endif()
endforeach()
set(NEXT_SERVER_SYSCALL_EXTENDED_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH "Native MC")
set(NEXT_SERVER_SYSCALL_EXTENDED_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar" CACHE FILEPATH "Native archiver")
set(NEXT_SERVER_SYSCALL_EXTENDED_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm" CACHE FILEPATH "Native symbol inspector")
foreach(tool NEXT_CLANG NEXT_SERVER_SYSCALL_EXTENDED_MC NEXT_SERVER_SYSCALL_EXTENDED_AR NEXT_SERVER_SYSCALL_EXTENDED_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    list(APPEND missing_inputs "${tool}")
    continue()
  endif()
  file(REAL_PATH "${${tool}}" tool_real)
  cmake_path(IS_PREFIX output_root "${tool_real}" NORMALIZE tool_in_output)
  if(tool_in_output)
    message(FATAL_ERROR "Server syscall build directory overlaps ${tool}")
  endif()
endforeach()
# Path containment must be checked before removing even an old receipt.
file(REMOVE "${receipt}")
if(missing_inputs)
  message(FATAL_ERROR "Missing server syscall inputs: ${missing_inputs}")
endif()
set(manifest "${server_dir}/libc-server-syscall-extended-manifest.txt")
set(checker "${server_dir}/check-libc-server-syscalls.rb")
set(compiler "${server_dir}/compile-libc-server-syscall.rb")
set(finalizer "${server_dir}/finalize-libc-server-syscalls.rb")
set(check_args --source-root "${NEXT_SOURCE_ROOT}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT}" --manifest "${manifest}" --extended)

execute_process(COMMAND "${NEXT_RUBY}" "${checker}" ${check_args} COMMAND_ERROR_IS_FATAL ANY)
file(MAKE_DIRECTORY "${build_dir}")
add_custom_target(nextstep-original-libc-server-syscall-extended-invalidate
  COMMAND "${NEXT_RUBY}" "${validator}" ${output_args}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${receipt}" VERBATIM)
add_custom_target(nextstep-original-libc-server-syscall-extended-identity
  COMMAND "${NEXT_RUBY}" "${checker}" ${check_args}
  DEPENDS nextstep-original-libc-server-syscall-extended-invalidate VERBATIM)
set(objects)
set(evidence)
foreach(stem IN LISTS stems)
  set(input "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/sys/${stem}.s")
  set(object "${build_dir}/${stem}.o")
  set(pp "${build_dir}/${stem}.pp.s")
  add_custom_command(OUTPUT "${object}" "${object}.json" "${pp}"
    COMMAND "${NEXT_RUBY}" "${compiler}" "${NEXT_CLANG}" "${NEXT_SERVER_SYSCALL_EXTENDED_MC}"
      "${NEXT_SOURCE_ROOT}" "${NEXT_LIBC_MACH_KERNEL_ROOT}" "${input}" "${object}" "${manifest}" "${checker}" "${NEXT_RUBY}" "${validator}" "${CMAKE_BINARY_DIR}" --extended
    DEPENDS "${NEXT_CLANG}" "${NEXT_SERVER_SYSCALL_EXTENDED_MC}" "${compiler}" nextstep-original-libc-server-syscall-extended-identity
    DEPFILE "${pp}.d" VERBATIM)
  list(APPEND objects "${object}")
  list(APPEND evidence "${object}.json" "${pp}")
endforeach()
set(objects_json "${build_dir}/objects.json")
set(json "{\"object_paths\":[")
foreach(object IN LISTS objects)
  if(NOT json STREQUAL "{\"object_paths\":[")
    string(APPEND json ",")
  endif()
  string(REPLACE "\\" "\\\\" escaped "${object}")
  string(REPLACE "\"" "\\\"" escaped "${escaped}")
  string(APPEND json "\"${escaped}\"")
endforeach()
string(APPEND json "]}\n")
file(GENERATE OUTPUT "${objects_json}" CONTENT "${json}")
set(archive "${build_dir}/libnext-original-libc-server-syscalls-extended.a")
add_custom_target(nextstep-original-libc-server-syscalls-extended
  COMMAND "${NEXT_RUBY}" "${validator}" ${output_args}
  COMMAND "${NEXT_RUBY}" "${checker}" ${check_args} --objects-json "${objects_json}" --nm "${NEXT_SERVER_SYSCALL_EXTENDED_NM}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${archive}"
  COMMAND "${NEXT_SERVER_SYSCALL_EXTENDED_AR}" rcD "${archive}" ${objects}
  COMMAND "${NEXT_RUBY}" "${finalizer}" "${archive}" "${receipt}" "${NEXT_SERVER_SYSCALL_EXTENDED_AR}" "${NEXT_SERVER_SYSCALL_EXTENDED_NM}" "${objects_json}" "${manifest}" "${NEXT_CLANG}" "${NEXT_SERVER_SYSCALL_EXTENDED_MC}" "${NEXT_SOURCE_ROOT}" "${NEXT_LIBC_MACH_KERNEL_ROOT}" --extended
  DEPENDS ${objects} ${evidence} "${objects_json}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-server-syscalls-extended
  COMMAND "${NEXT_RUBY}" "${server_dir}/test-libc-server-syscalls-extended.rb" ${check_args}
  VERBATIM)
add_custom_target(nextstep-test-original-libc-server-syscall-extended-artifacts
  COMMAND "${NEXT_RUBY}" "${server_dir}/test-libc-server-syscall-artifacts.rb"
    "${build_dir}" "${NEXT_SERVER_SYSCALL_EXTENDED_AR}" "${NEXT_SERVER_SYSCALL_EXTENDED_NM}" "${manifest}"
    "${NEXT_CLANG}" "${NEXT_SERVER_SYSCALL_EXTENDED_MC}" "${NEXT_SOURCE_ROOT}" "${NEXT_LIBC_MACH_KERNEL_ROOT}" --extended
  DEPENDS nextstep-original-libc-server-syscalls-extended VERBATIM)
