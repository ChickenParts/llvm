# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

if(NOT DEFINED WIN95_READOBJ OR NOT DEFINED WIN95_IMAGE)
  message(FATAL_ERROR "WIN95_READOBJ and WIN95_IMAGE are required")
endif()

execute_process(
  COMMAND "${WIN95_READOBJ}" --file-headers --coff-imports "${WIN95_IMAGE}"
  RESULT_VARIABLE _readobj_result
  OUTPUT_VARIABLE _readobj_output
  ERROR_VARIABLE _readobj_error)
if(NOT _readobj_result EQUAL 0)
  message(FATAL_ERROR "llvm-readobj failed: ${_readobj_error}")
endif()

foreach(_required IN ITEMS
    "Format: COFF-i386"
    "Name: KERNEL32.dll"
    "Symbol: ExitProcess"
    "Name: MSVCRT40.dll"
    "Symbol: __getmainargs"
    "Symbol: _iob"
    "Symbol: fflush"
    "Symbol: free"
    "Symbol: malloc"
    "Symbol: printf")
  string(FIND "${_readobj_output}" "${_required}" _found)
  if(_found EQUAL -1)
    message(FATAL_ERROR "PE smoke image is missing required inspection text: ${_required}")
  endif()
endforeach()
