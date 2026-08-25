add_subdirectory(Headers)

# IA-16 keeps target-specific scalar-system and MMX implementations plus the
# preserved ordinary x86 MMX implementation behind the public dispatchers.
# These private implementation headers are not part of Clang's ordinary x86
# header list, so attach them to the already-created resource-header targets
# here. Keep the copy rule local instead of depending on a function scoped to
# the Headers subdirectory.
set(ia16_retro_resource_headers
  __mmintrin_x86.h
  ia16intrin.h
  ia16mmintrin.h
)

include(GetClangResourceDir)
get_clang_resource_dir(ia16_retro_resource_output_dir
  PREFIX ${LLVM_LIBRARY_OUTPUT_INTDIR}/..
  SUBDIR include)
set(ia16_retro_resource_outputs)
set(ia16_retro_resource_sources)

function(copy_ia16_retro_header_to_output_dir file)
  set(src "${CMAKE_CURRENT_SOURCE_DIR}/Headers/${file}")
  list(APPEND ia16_retro_resource_sources "${src}")

  if("${CMAKE_CFG_INTDIR}" STREQUAL ".")
    set(dst "${ia16_retro_resource_output_dir}/${file}")
    add_custom_command(OUTPUT "${dst}"
      DEPENDS "${src}"
      COMMAND ${CMAKE_COMMAND} -E copy_if_different "${src}" "${dst}"
      COMMENT "Copying clang's ${file}...")
    list(APPEND ia16_retro_resource_outputs "${dst}")
  else()
    foreach(build_mode ${CMAKE_CONFIGURATION_TYPES})
      string(REPLACE ${CMAKE_CFG_INTDIR} ${build_mode}
        per_conf_resource_output_dir "${ia16_retro_resource_output_dir}")
      set(dst "${per_conf_resource_output_dir}/${file}")
      add_custom_command(OUTPUT "${dst}"
        DEPENDS "${src}"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${src}" "${dst}"
        COMMENT "Copying clang's ${file} for ${build_mode}...")
      list(APPEND ia16_retro_resource_outputs "${dst}")
    endforeach()
  endif()

  set(ia16_retro_resource_outputs
      ${ia16_retro_resource_outputs} PARENT_SCOPE)
  set(ia16_retro_resource_sources
      ${ia16_retro_resource_sources} PARENT_SCOPE)
endfunction()

foreach(header IN LISTS ia16_retro_resource_headers)
  copy_ia16_retro_header_to_output_dir("${header}")
endforeach()

target_sources(clang-resource-headers INTERFACE
  ${ia16_retro_resource_outputs})
target_sources(x86-resource-headers INTERFACE
  ${ia16_retro_resource_outputs})

get_clang_resource_dir(ia16_retro_header_install_dir SUBDIR include)
install(
  FILES ${ia16_retro_resource_sources}
  DESTINATION ${ia16_retro_header_install_dir}
  COMPONENT clang-resource-headers)
install(
  FILES ${ia16_retro_resource_sources}
  DESTINATION ${ia16_retro_header_install_dir}
  EXCLUDE_FROM_ALL
  COMPONENT x86-resource-headers)

add_subdirectory(Basic)
add_subdirectory(APINotes)
add_subdirectory(Lex)
add_subdirectory(Parse)
add_subdirectory(AST)
add_subdirectory(ASTMatchers)
add_subdirectory(CrossTU)
add_subdirectory(Sema)
add_subdirectory(CodeGenUtils)
add_subdirectory(CodeGen)
add_subdirectory(Analysis)
add_subdirectory(Edit)
add_subdirectory(ExtractAPI)
add_subdirectory(Rewrite)
add_subdirectory(Driver)
add_subdirectory(Options)
add_subdirectory(Serialization)
add_subdirectory(Frontend)
add_subdirectory(FrontendTool)
add_subdirectory(Tooling)
add_subdirectory(DependencyScanning)
add_subdirectory(DirectoryWatcher)
add_subdirectory(Index)
add_subdirectory(IndexSerialization)
add_subdirectory(InstallAPI)
add_subdirectory(ScalableStaticAnalysis)
add_subdirectory(StaticAnalyzer)
add_subdirectory(Format)
if(CLANG_INCLUDE_TESTS)
  add_subdirectory(Testing)
endif()
add_subdirectory(Interpreter)
add_subdirectory(Support)
add_subdirectory(UnifiedSymbolResolution)

if(CLANG_ENABLE_CIR)
  add_subdirectory(CIR)
endif()
