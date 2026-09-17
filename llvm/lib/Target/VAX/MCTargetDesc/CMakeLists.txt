add_llvm_component_library(LLVMVAXDesc
  VAXAsmBackend.cpp
  VAXELFObjectWriter.cpp
  VAXInstPrinter.cpp
  VAXMCAsmInfo.cpp
  VAXMCCodeEmitter.cpp
  VAXMCTargetDesc.cpp

  LINK_COMPONENTS
  VAXInfo
  MC
  MCDisassembler
  Support
  TargetParser

  ADD_TO_COMPONENT
  VAX
)
