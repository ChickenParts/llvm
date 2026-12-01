set(LLVM_TARGET_DEFINITIONS Options.td)
tablegen(LLVM Options.inc -gen-opt-parser-defs)
add_public_tablegen_target(COFFOptionsTableGen)

option(LLD_COFF_ENABLE_LTO "Build link-time optimization support for lld-link" ON)
if(LLD_COFF_ENABLE_LTO)
  set(coff_lto_sources LTO.cpp)
  set(coff_lto_components ${LLVM_TARGETS_TO_BUILD} BitWriter DTLTO LTO Passes)
endif()

option(LLD_CHICAGO_THREADLESS_ATOMICS
  "Provide the private threadless i386 Chicago 64-bit atomic ABI" OFF)
if(LLD_CHICAGO_THREADLESS_ATOMICS)
  if(LLVM_ENABLE_THREADS OR NOT LLD_COFF_ONLY OR NOT LLVM_ENABLE_LEGACY_WIN32
     OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
    message(FATAL_ERROR "Chicago atomics require the threadless legacy Win32 COFF-only linker")
  endif()
  set(coff_threadless_atomic_sources ChicagoThreadlessAtomics.cpp)
endif()

add_lld_library(lldCOFF
  CallGraphSort.cpp
  Chunks.cpp
  ${coff_threadless_atomic_sources}
  COFFLinkerContext.cpp
  DebugTypes.cpp
  DLL.cpp
  Driver.cpp
  DriverUtils.cpp
  Go32.cpp
  ICF.cpp
  InputFiles.cpp
  LLDMapFile.cpp
  ${coff_lto_sources}
  MapFile.cpp
  MarkLive.cpp
  MinGW.cpp
  PDB.cpp
  SymbolTable.cpp
  Symbols.cpp
  Writer.cpp
  VxDModuleDefinition.cpp
  VxDResources.cpp
  VxD.cpp
  LEWriter.cpp

  LINK_COMPONENTS
  ${coff_lto_components}
  BinaryFormat
  Core
  DebugInfoCodeView
  DebugInfoDWARF
  DebugInfoMSF
  DebugInfoPDB
  Demangle
  LibDriver
  MC
  Object
  Option
  Support
  TargetParser
  WindowsDriver
  WindowsManifest

  LINK_LIBS
  lldCommon
  ${LLVM_PTHREAD_LIB}
  ${LLVM_ATOMIC_LIB}

  DEPENDS
  COFFOptionsTableGen
  intrinsics_gen
  )

if(NOT LLD_COFF_ENABLE_LTO)
  target_compile_definitions(lldCOFF PRIVATE LLD_COFF_NO_LTO)
endif()
