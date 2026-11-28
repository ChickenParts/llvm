//===- VxDModuleDefinition.h -----------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLD_COFF_VXDMODULEDEFINITION_H
#define LLD_COFF_VXDMODULEDEFINITION_H

#include "Config.h"
#include "llvm/Object/COFFImportFile.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/MemoryBuffer.h"

namespace lld::coff {
struct VxDModuleDefinition {
  std::vector<llvm::object::COFFShortExport> exports;
  std::string name;
  std::string description;
  bool dynamic = false;
  llvm::StringMap<VxDSectionFlags> sections;
  llvm::StringMap<VxDImport> imports;
};

llvm::Expected<VxDModuleDefinition>
parseVxDModuleDefinition(llvm::MemoryBufferRef mb,
                         llvm::COFF::MachineTypes machine, bool mingw);
} // namespace lld::coff

#endif
