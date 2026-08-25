add_subdirectory(Headers)

# IA-16 keeps target-specific scalar-system and MMX implementations plus the
# preserved ordinary x86 MMX implementation behind the public dispatchers.
# Reuse the resource-header subdirectory's normal build-time copy helper so
# incremental, multi-config, component-install, and distribution targets all
# see the same generated outputs.
set(ia16_retro_resource_headers
  "${CMAKE_CURRENT_SOURCE_DIR}/Headers/__mmintrin_x86.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/Headers/ia16intrin.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/Headers/ia16mmintrin.h"
)

include(GetClangResourceDir)
get_clang_resource_dir(output_dir
  PREFIX ${LLVM_LIBRARY_OUTPUT_INTDIR}/..
  SUBDIR include)
set(out_files)
foreach(header IN LISTS ia16_retro_resource_headers)
  get_filename_component(header_name "${header}" NAME)
  copy_header_to_output_dir("${CMAKE_CURRENT_SOURCE_DIR}/Headers" "${header_name}")
endforeach()

target_sources(clang-resource-headers INTERFACE ${out_files})
target_sources(x86-resource-headers INTERFACE ${out_files})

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
