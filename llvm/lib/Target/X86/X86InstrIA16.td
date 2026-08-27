//===-- X86InstrIA16.td - IA-16-specific DAG patterns -----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===-------------------------------------------------------------------===//
//
// Keep IA-16 segmented control-flow patterns separate from the generic X86
// compiler patterns. Direct far symbols are retyped to their architectural
// 16-bit offset operand before legalization; the segment is carried by the
// paired relocation. Indirect far calls consume the near address of an m16:16
// object because the 8086 has no register-indirect far-call encoding.
//
//===-------------------------------------------------------------------===//

// FARCALL_MEM receives the ordinary near-pointer address of a four-byte 16:16
// code pointer. The call chain depends on the store that materializes that
// object, preserving both halves through legalization and DAG combining.
def SDT_X86FarCallMem : SDTypeProfile<0, -1, [SDTCisVT<0, iPTR>]>;
def X86farcallmem : SDNode<"X86ISD::FARCALL_MEM", SDT_X86FarCallMem,
                           [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                            SDNPVariadic]>;

def : Pat<(X86farcallmem addr:$dst),
          (FARCALL16m addr:$dst)>, Requires<[In16BitMode]>;
