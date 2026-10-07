if(DEFINED NEXT_PROFILE_PROBE)
  include("${CMAKE_CURRENT_LIST_DIR}/../cmake/OptimizationProfile.cmake")
  if(DEFINED NEXT_PROFILE_EXPECTED AND
     NOT NEXT_OPTIMIZATION_FLAG STREQUAL NEXT_PROFILE_EXPECTED)
    message(FATAL_ERROR
      "Expected ${NEXT_PROFILE_EXPECTED}, got ${NEXT_OPTIMIZATION_FLAG}")
  endif()
  return()
endif()

function(check_profile_case label expected)
  set(arguments -DNEXT_PROFILE_PROBE=ON "-DNEXT_PROFILE_EXPECTED=${expected}")
  if(ARGC GREATER 2)
    list(APPEND arguments "-DNEXT_OPTIMIZATION_LEVEL=${ARGV2}")
  endif()
  execute_process(
    COMMAND "${CMAKE_COMMAND}" ${arguments} -P "${CMAKE_CURRENT_LIST_FILE}"
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE error)
  if(NOT result EQUAL 0)
    message(FATAL_ERROR "${label} profile check failed: ${output}${error}")
  endif()
endfunction()

check_profile_case("default" "-O0")
check_profile_case("explicit O0" "-O0" "0")
check_profile_case("explicit O1" "-O1" "1")

execute_process(
  COMMAND "${CMAKE_COMMAND}" -DNEXT_PROFILE_PROBE=ON
          -DNEXT_OPTIMIZATION_LEVEL=2
          -P "${CMAKE_CURRENT_LIST_FILE}"
  RESULT_VARIABLE rejected_result
  OUTPUT_VARIABLE rejected_output
  ERROR_VARIABLE rejected_error)
if(rejected_result EQUAL 0 OR
   NOT "${rejected_output}${rejected_error}" MATCHES
       "NEXT_OPTIMIZATION_LEVEL must be 0 or 1")
  message(FATAL_ERROR
    "Unsupported optimization level was not rejected by policy: ${rejected_output}${rejected_error}")
endif()

message(STATUS "Firmware optimization profile tests passed (default O0, O0, O1, invalid level)")
