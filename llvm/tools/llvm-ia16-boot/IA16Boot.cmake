# Build a BIOS boot sector with the installed IA16 SDK and Ninja.
function(ia16_add_boot_sector target)
  cmake_parse_arguments(BOOT "" "SOURCE;LAYOUT;OUTPUT;TOOL" "" ${ARGN})
  if(NOT BOOT_SOURCE OR NOT BOOT_LAYOUT OR NOT BOOT_OUTPUT)
    message(FATAL_ERROR "ia16_add_boot_sector requires SOURCE, LAYOUT and OUTPUT")
  endif()
  if(NOT BOOT_TOOL)
    find_program(_IA16_BOOT_TOOL NAMES llvm-ia16-boot
      HINTS "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../../../bin" REQUIRED)
    set(BOOT_TOOL "${_IA16_BOOT_TOOL}")
  endif()
  add_custom_command(OUTPUT "${BOOT_OUTPUT}"
    BYPRODUCTS "${BOOT_OUTPUT}.json"
    COMMAND "${BOOT_TOOL}" mbr --layout "${BOOT_LAYOUT}" "${BOOT_SOURCE}"
            -o "${BOOT_OUTPUT}"
    DEPENDS "${BOOT_SOURCE}" "${BOOT_LAYOUT}" "${BOOT_TOOL}"
    VERBATIM)
  add_custom_target(${target} DEPENDS "${BOOT_OUTPUT}")
endfunction()
