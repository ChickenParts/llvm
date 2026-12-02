set(LLVM_LINK_COMPONENTS
  Support
  TargetParser
  )

if(LLVM_ON_DOS)
  set(dos32_layout "${LLVM_MAIN_SRC_DIR}/utils/dos32/native/host_layout.S")
endif()

add_lld_tool(lld
  lld.cpp
  ${dos32_layout}

  SUPPORT_PLUGINS
  GENERATE_DRIVER
  )
export_executable_symbols_for_plugins(lld)

function(lld_target_link_libraries target type)
  if (TARGET obj.${target})
    target_link_libraries(obj.${target} ${type} ${ARGN})
  endif()

  get_property(LLVM_DRIVER_TOOLS GLOBAL PROPERTY LLVM_DRIVER_TOOLS)
  if(LLVM_TOOL_LLVM_DRIVER_BUILD AND ${target} IN_LIST LLVM_DRIVER_TOOLS)
    set(target llvm-driver)
  endif()

  target_link_libraries(${target} ${type} ${ARGN})
endfunction()

if(LLVM_ON_DOS OR LLD_ELF_ONLY)
  if(LLD_COFF_ONLY)
    message(FATAL_ERROR "The ELF-only linker is incompatible with LLD_COFF_ONLY")
  endif()
  if(LLD_ELF_ONLY)
    target_compile_definitions(lld PRIVATE LLD_ELF_ONLY)
    if(TARGET obj.lld)
      target_compile_definitions(obj.lld PRIVATE LLD_ELF_ONLY)
    endif()
    if(NOT LLD_SYMLINKS_TO_CREATE)
      set(LLD_SYMLINKS_TO_CREATE ld.lld)
    endif()
  endif()
  lld_target_link_libraries(lld PRIVATE lldCommon lldELF)
elseif(LLD_COFF_ONLY)
  target_compile_definitions(lld PRIVATE LLD_COFF_ONLY)
  if(TARGET obj.lld)
    target_compile_definitions(obj.lld PRIVATE LLD_COFF_ONLY)
  endif()
  lld_target_link_libraries(lld PRIVATE lldCommon lldCOFF)
  if(NOT LLD_SYMLINKS_TO_CREATE)
    set(LLD_SYMLINKS_TO_CREATE lld-link)
  endif()
else()
  lld_target_link_libraries(lld
    PRIVATE
    lldCommon
    lldCOFF
    lldELF
    lldMachO
    lldMinGW
    lldWasm
    )

  if(NOT LLD_SYMLINKS_TO_CREATE)
    set(LLD_SYMLINKS_TO_CREATE
        lld-link ld.lld ld64.lld wasm-ld)
  endif()
endif()

foreach(link ${LLD_SYMLINKS_TO_CREATE})
  add_lld_symlink(${link} lld)
endforeach()

if(LLVM_TOOL_LLVM_DRIVER_BUILD)
  set_property(GLOBAL APPEND PROPERTY LLVM_DRIVER_HIDDEN_TOOL_ALIASES_lld ld)
endif()
