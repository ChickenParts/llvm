add_llvm_component_group(VAX)

set(LLVM_TARGET_DEFINITIONS VAX.td)

tablegen(LLVM VAXGenAsmMatcher.inc -gen-asm-matcher)
tablegen(LLVM VAXGenAsmWriter.inc -gen-asm-writer)
tablegen(LLVM VAXGenCallingConv.inc -gen-callingconv)
tablegen(LLVM VAXGenDAGISel.inc -gen-dag-isel)
tablegen(LLVM VAXGenInstrInfo.inc -gen-instr-info)
tablegen(LLVM VAXGenRegisterInfo.inc -gen-register-info)
tablegen(LLVM VAXGenSDNodeInfo.inc -gen-sd-node-info)
tablegen(LLVM VAXGenSubtargetInfo.inc -gen-subtarget)

add_public_tablegen_target(VAXCommonTableGen)

add_llvm_target(VAXCodeGen
  VAXAsmPrinter.cpp
  VAXCodeGenPassBuilder.cpp
  VAXFrameLowering.cpp
  VAXInstrInfo.cpp
  VAXISelDAGToDAG.cpp
  VAXISelLowering.cpp
  VAXMachineFunctionInfo.cpp
  VAXMCInstLower.cpp
  VAXRegisterInfo.cpp
  VAXSelectionDAGInfo.cpp
  VAXSubtarget.cpp
  VAXTargetMachine.cpp
  VAXTargetObjectFile.cpp

  LINK_COMPONENTS
  Analysis
  AsmPrinter
  CodeGen
  CodeGenTypes
  Core
  VAXAsmParser
  VAXDesc
  VAXInfo
  MC
  Passes
  SelectionDAG
  Support
  Target
  TargetParser
  TransformUtils

  ADD_TO_COMPONENT
  VAX
  )

add_subdirectory(AsmParser)
add_subdirectory(Disassembler)
add_subdirectory(MCTargetDesc)
add_subdirectory(TargetInfo)
