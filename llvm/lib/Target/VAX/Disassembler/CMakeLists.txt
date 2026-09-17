add_llvm_component_library(LLVMVAXDisassembler
  VAXDisassembler.cpp

  LINK_COMPONENTS
  CodeGenTypes
  VAXDesc
  VAXInfo
  MC
  MCDisassembler
  Support

  ADD_TO_COMPONENT
  VAX
  )
