include_directories( ${CMAKE_CURRENT_BINARY_DIR}/.. ${CMAKE_CURRENT_SOURCE_DIR}/.. )

add_llvm_component_library(LLVMVAXAsmParser
  VAXAsmParser.cpp

  LINK_COMPONENTS
  CodeGenTypes
  VAXDesc
  VAXInfo
  MC
  MCParser
  Support

  ADD_TO_COMPONENT
  VAX
  )

add_dependencies( LLVMVAXAsmParser VAXCommonTableGen )
