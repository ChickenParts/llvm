//===-- X86InstrIA16.td - IA-16-specific DAG patterns -----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep IA-16 segmented control-flow patterns separate from the generic X86
// compiler patterns.  The ordinary X86farcall node uses iPTR, which is i16 in
// 16-bit mode.  Medium/large model program pointers and explicit far-code
// pointers are instead full i32 segment:offset values.
//
//===----------------------------------------------------------------------===//

// Match the same X86ISD::FARCALL opcode when its callee is a full 16:16 code
// pointer.  The remaining variadic operands are the normal call operands.
def SDT_X86FarCall32 : SDTypeProfile<0, -1, [SDTCisVT<0, i32>]>;
def X86farcall32 : SDNode<"X86ISD::FARCALL", SDT_X86FarCall32,
                          [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                           SDNPVariadic]>;

// Direct far calls carry a 16-bit offset relocation and a segment relocation.
// FARCALL16i models those two architectural fields even though the SelectionDAG
// callee value is a single i32 segment:offset pointer.
def : Pat<(X86farcall32 (i32 tglobaladdr:$dst)),
          (FARCALL16i tglobaladdr:$dst, 0)>, Requires<[In16BitMode]>;
def : Pat<(X86farcall32 (i32 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;
