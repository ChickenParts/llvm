# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0

if(NOT DEFINED WIN95_READOBJ OR NOT DEFINED WIN95_IMAGE OR
   NOT DEFINED WIN95_IMAGE_KIND)
  message(FATAL_ERROR
    "WIN95_READOBJ, WIN95_IMAGE, and WIN95_IMAGE_KIND are required")
endif()

execute_process(
  COMMAND "${WIN95_READOBJ}" --file-headers --coff-imports --coff-exports
          "${WIN95_IMAGE}"
  RESULT_VARIABLE _readobj_result
  OUTPUT_VARIABLE _readobj_output
  ERROR_VARIABLE _readobj_error)
if(NOT _readobj_result EQUAL 0)
  message(FATAL_ERROR "llvm-readobj failed: ${_readobj_error}")
endif()

function(require_text _needle)
  string(FIND "${_readobj_output}" "${_needle}" _found)
  if(_found EQUAL -1)
    message(FATAL_ERROR
      "${WIN95_IMAGE_KIND} image is missing inspection text: ${_needle}")
  endif()
endfunction()

require_text("Format: COFF-i386")
require_text("MajorOperatingSystemVersion: 4")
require_text("MinorOperatingSystemVersion: 0")

if(WIN95_IMAGE_KIND STREQUAL "dll")
  require_text("IMAGE_FILE_DLL")
  require_text("Name: KERNEL32.dll")
  require_text("Name: MSVCRT40.dll")
  require_text("Symbol: SetEvent")
  require_text("sdk_probe")
elseif(WIN95_IMAGE_KIND STREQUAL "dll-fail")
  require_text("IMAGE_FILE_DLL")
  require_text("Name: KERNEL32.dll")
  require_text("Name: MSVCRT40.dll")
  require_text("Symbol: CreateEventA")
  require_text("Symbol: SetEvent")
elseif(WIN95_IMAGE_KIND STREQUAL "dll-default")
  require_text("IMAGE_FILE_DLL")
  require_text("Name: KERNEL32.dll")
  require_text("Name: MSVCRT40.dll")
  require_text("Symbol: SetEvent")
  require_text("Name: sdk_default_probe")
elseif(WIN95_IMAGE_KIND STREQUAL "gui")
  require_text("Subsystem: IMAGE_SUBSYSTEM_WINDOWS_GUI")
  require_text("Name: KERNEL32.dll")
  require_text("Name: MSVCRT40.dll")
  require_text("Name: USER32.dll")
  require_text("Symbol: RegisterClassA")
  require_text("Symbol: CreateWindowExA")
elseif(WIN95_IMAGE_KIND STREQUAL "console")
  require_text("Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI")
  require_text("Name: KERNEL32.dll")
  require_text("Name: MSVCRT40.dll")
  require_text("Symbol: CreateProcessA")
else()
  message(FATAL_ERROR "Unknown WIN95_IMAGE_KIND: ${WIN95_IMAGE_KIND}")
endif()

if(DEFINED WIN95_IMPORT_LIBRARY AND NOT EXISTS "${WIN95_IMPORT_LIBRARY}")
  message(FATAL_ERROR
    "The DLL import library was not generated: ${WIN95_IMPORT_LIBRARY}")
endif()
