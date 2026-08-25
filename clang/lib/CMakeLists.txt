add_subdirectory(Headers)

# IA-16 uses a target-specific MMX implementation while preserving the
# existing i386/x86-64 mmintrin.h byte-for-byte behind a small dispatcher.
# These two private resource headers are intentionally kept out of the generic
# x86 header list so upstream-style header organization remains unchanged.
set(ia16_retro_resource_headers
  Headers/__mmintrin_x86.h
  Headers/ia16mmintrin.h
)

include(GetClangResourceDir)
get_clang_resource_dir(ia16_retro_resource_output_dir
  PREFIX ${LLVM_LIBRARY_OUTPUT_INTDIR}/..
  SUBDIR include)

if("${CMAKE_CFG_INTDIR}" STREQUAL ".")
  file(MAKE_DIRECTORY "${ia16_retro_resource_output_dir}")
  foreach(header ${ia16_retro_resource_headers})
    get_filename_component(header_name "${header}" NAME)
    configure_file("${CMAKE_CURRENT_SOURCE_DIR}/${header}"
                   "${ia16_retro_resource_output_dir}/${header_name}"
                   COPYONLY)
  endforeach()
else()
  foreach(build_mode ${CMAKE_CONFIGURATION_TYPES})
    string(REPLACE ${CMAKE_CFG_INTDIR} ${build_mode}
      per_conf_resource_output_dir "${ia16_retro_resource_output_dir}")
    file(MAKE_DIRECTORY "${per_conf_resource_output_dir}")
    foreach(header ${ia16_retro_resource_headers})
      get_filename_component(header_name "${header}" NAME)
      configure_file("${CMAKE_CURRENT_SOURCE_DIR}/${header}"
                     "${per_conf_resource_output_dir}/${header_name}"
                     COPYONLY)
    endforeach()
  endforeach()
endif()

target_sources(clang-resource-headers INTERFACE ${ia16_retro_resource_headers})
target_sources(x86-resource-headers INTERFACE ${ia16_retro_resource_headers})

get_clang_resource_dir(ia16_retro_header_install_dir SUBDIR include)
install(
  FILES ${ia16_retro_resource_headers}
  DESTINATION ${ia16_retro_header_install_dir}
  COMPONENT clang-resource-headers)
install(
  FILES ${ia16_retro_resource_headers}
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
