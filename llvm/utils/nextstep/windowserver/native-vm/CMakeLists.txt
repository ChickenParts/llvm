# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
cmake_minimum_required(VERSION 3.20)
project(NeXTSTEPNativeVM LANGUAGES NONE)
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Native PS.VM workflow requires Ninja")
endif()
option(NEXT_ENABLE_NATIVE_PSVM "Prepare the original native PS.VM guest workflow" OFF)
if(NOT NEXT_ENABLE_NATIVE_PSVM)
  return()
endif()
set(NEXT_SOURCE_ROOT "/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8"
  CACHE PATH "Read-only original ps-45.8 source")
set(NEXT_PSVM_SERVER "" CACHE FILEPATH "Qualified source-built DEVELOP PS executable")
set(NEXT_PSVM_SERVER_SHA256 "" CACHE STRING "Expected qualified PS executable SHA256")
set(NEXT_CLANG "/mnt/build/llvm/metachicken-llvm/bin/clang" CACHE FILEPATH "Clang preprocessor")
set(NEXT_PSVM_GUEST_RESULTS "" CACHE FILEPATH "Stopped guest native-vm-results.tar")
find_program(NEXT_RUBY ruby REQUIRED)
find_program(NEXT_SED sed REQUIRED)
find_program(NEXT_TAR tar REQUIRED)
set(config "{}")
foreach(pair "build|${CMAKE_BINARY_DIR}" "source_root|${NEXT_SOURCE_ROOT}"
    "server|${NEXT_PSVM_SERVER}" "server_sha256|${NEXT_PSVM_SERVER_SHA256}"
    "clang|${NEXT_CLANG}" "sed|${NEXT_SED}" "tar|${NEXT_TAR}")
  string(FIND "${pair}" "|" separator)
  string(SUBSTRING "${pair}" 0 ${separator} key)
  math(EXPR start "${separator}+1")
  string(SUBSTRING "${pair}" ${start} -1 value)
  string(REPLACE "\\" "\\\\" value "${value}")
  string(REPLACE "\"" "\\\"" value "${value}")
  string(REPLACE "\n" "\\n" value "${value}")
  string(REPLACE "\r" "\\r" value "${value}")
  string(REPLACE "\t" "\\t" value "${value}")
  string(JSON config SET "${config}" "${key}" "\"${value}\"")
endforeach()
set(config_path "${CMAKE_BINARY_DIR}/native-vm-config.json")

set(helper "${CMAKE_CURRENT_SOURCE_DIR}/bundle.rb")
execute_process(COMMAND "${NEXT_RUBY}" "${helper}" configure "${config}"
  RESULT_VARIABLE status ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Invalid native PS.VM profile: ${error}")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${helper}" "${CMAKE_CURRENT_SOURCE_DIR}/inputs.json")
add_custom_target(nextstep-native-psvm-bundle
  COMMAND "${NEXT_RUBY}" "${helper}" bundle "${config_path}"
  BYPRODUCTS "${CMAKE_BINARY_DIR}/nextvm.tar" "${CMAKE_BINARY_DIR}/bundle-receipt.json"
  VERBATIM)
add_custom_target(nextstep-native-psvm-live-check
  COMMAND "${NEXT_RUBY}" "${helper}" check "${config_path}"
  VERBATIM)
add_custom_target(nextstep-native-psvm-tests
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test-bundle.rb"
    "${CMAKE_BINARY_DIR}/tests" "${NEXT_SOURCE_ROOT}" "${NEXT_PSVM_SERVER}" "${NEXT_CLANG}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test-config.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}" "${CMAKE_BINARY_DIR}" "${CMAKE_COMMAND}"
    "${CMAKE_MAKE_PROGRAM}" "${NEXT_SOURCE_ROOT}" "${NEXT_PSVM_SERVER}"
    "${NEXT_PSVM_SERVER_SHA256}" "${NEXT_CLANG}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test-import.rb" "${config_path}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test-freshness.rb" "${config_path}"
  VERBATIM)
if(NEXT_PSVM_GUEST_RESULTS)
  add_custom_target(nextstep-native-psvm-import
    COMMAND "${NEXT_RUBY}" "${helper}" import "${config_path}" "${NEXT_PSVM_GUEST_RESULTS}"
    DEPENDS nextstep-native-psvm-bundle VERBATIM)
endif()
