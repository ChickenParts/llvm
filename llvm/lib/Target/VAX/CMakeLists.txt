add_llvm_component_group(VAX)

set(LLVM_TARGET_DEFINITIONS VAX.td)

llvm_tablegen(VAXGenAsmMatcher.inc -gen-asm-matcher)
llvm_tablegen(VAXGenAsmWriter.inc -gen-asm-writer)
llvm_tablegen(VAXGenCallingConv.inc -gen-callingconv)
llvm_tablegen(VAXGenDAGISel.inc -gen-dag-isel)
llvm_tablegen(VAXGenInstrInfo.inc -gen-instr-info)
llvm_tablegen(VAXGenRegisterInfo.inc -gen-register-info)
llvm_tablegen(VAXGenSDNodeInfo.inc -gen-sd-node-info)
llvm_tablegen(VAXGenSubtargetInfo.inc -gen-subtarget)

set(LLVM_TARGET_DEFINITIONS VAXOptions.td)
llvm_tablegen(VAXOptions.inc -gen-opt-parser-defs)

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
  Option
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
