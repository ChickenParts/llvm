//===- VAXSubtarget.cpp - VAX Subtarget Information -----------*- C++ -*-=//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the VAX specific subclass of TargetSubtarget.
//
//===----------------------------------------------------------------------===//

#include "VAXSubtarget.h"
#include "llvm/Analysis/LibcallLoweringInfo.h"
#include "llvm/Option/LibraryOptions.h"

#define DEBUG_TYPE "vax-subtarget"

#define GET_SUBTARGETINFO_TARGET_DESC
#define GET_SUBTARGETINFO_CTOR
#include "VAXGenSubtargetInfo.inc"

using namespace llvm;

#define OPTIONS_STRUCT_DEFS
#include "VAXOptions.inc"

void VAXSubtarget::initLibcallLoweringInfo(LibcallLoweringInfo &Info) const {
  Info.setLibcallImpl(RTLIB::MUL_I64, RTLIB::impl___muldi3);
  Info.setLibcallImpl(RTLIB::SDIV_I64, RTLIB::impl___divdi3);
  Info.setLibcallImpl(RTLIB::UDIV_I64, RTLIB::impl___udivdi3);
  Info.setLibcallImpl(RTLIB::SREM_I64, RTLIB::impl___moddi3);
  Info.setLibcallImpl(RTLIB::UREM_I64, RTLIB::impl___umoddi3);
  Info.setLibcallImpl(RTLIB::MEMCPY, RTLIB::impl_memcpy);
  Info.setLibcallImpl(RTLIB::MEMMOVE, RTLIB::impl_memmove);
  Info.setLibcallImpl(RTLIB::MEMSET, RTLIB::impl_memset);

  Info.setLibcallImpl(RTLIB::SYNC_SYNCHRONIZE, RTLIB::impl___sync_synchronize);

  // Delegate atomicity and memory ordering to the platform's atomic runtime.
  // Keep every width on the same ABI so accesses to one object cannot mix
  // inline instructions with a provider's locking scheme.
#define VAX_SIZED_ATOMIC(Name)                                                  \
  RTLIB::impl___atomic_##Name##_1, RTLIB::impl___atomic_##Name##_2,             \
      RTLIB::impl___atomic_##Name##_4, RTLIB::impl___atomic_##Name##_8
  for (RTLIB::LibcallImpl Impl :
       {RTLIB::impl___atomic_load, RTLIB::impl___atomic_store,
        RTLIB::impl___atomic_exchange, RTLIB::impl___atomic_compare_exchange,
        VAX_SIZED_ATOMIC(load), VAX_SIZED_ATOMIC(store),
        VAX_SIZED_ATOMIC(exchange), VAX_SIZED_ATOMIC(compare_exchange),
        VAX_SIZED_ATOMIC(fetch_add), VAX_SIZED_ATOMIC(fetch_sub),
        VAX_SIZED_ATOMIC(fetch_and), VAX_SIZED_ATOMIC(fetch_or),
        VAX_SIZED_ATOMIC(fetch_xor), VAX_SIZED_ATOMIC(fetch_nand)})
    Info.setLibcallImpl(Info.getRuntimeLibcallsInfo().getLibcallFromImpl(Impl),
                        Impl);
#undef VAX_SIZED_ATOMIC
}

void VAXSubtarget::initSubtargetFeatures(StringRef CPU, StringRef FS) {
  std::string CPUName = std::string(CPU);
  if (CPUName.empty())
    CPUName = "generic";

  ParseSubtargetFeatures(CPUName, /*TuneCPU*/ CPUName, FS);
}

VAXSubtarget &VAXSubtarget::initializeSubtargetDependencies(StringRef CPU,
                                                                StringRef FS) {
  initSubtargetFeatures(CPU, FS);
  return *this;
}

VAXSubtarget::VAXSubtarget(const Triple &TargetTriple, StringRef Cpu,
                               StringRef FeatureString, const TargetMachine &TM,
                               const TargetOptions & /*Options*/,
                               CodeModel::Model /*CodeModel*/,
                               CodeGenOptLevel /*OptLevel*/)
    : VAXGenSubtargetInfo(TargetTriple, Cpu, /*TuneCPU*/ Cpu, FeatureString),
      InstrInfo(initializeSubtargetDependencies(Cpu, FeatureString)),
      FrameLowering(*this), TLInfo(TM, *this) {}
