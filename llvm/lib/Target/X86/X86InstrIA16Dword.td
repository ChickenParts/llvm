//===-- X86InstrIA16Dword.td - IA-16 386 segmented dwords -*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// Keep the IA-16 segmented dword pseudos in one target-specific file. Adding
// them changes generated opcode IDs, so all X86 generated tables and archives
// must be rebuilt together.
let isPseudo = 1, Defs = [ES], mayLoad = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_FAR_LOAD32 : PseudoI<(outs GR32:$dst),
    (ins GR16:$seg, GR16_ADDR:$off),
    [(set GR32:$dst,
      (int_x86_zz_ia16_far_load_i32 GR16:$seg, GR16_ADDR:$off))]>,
    Requires<[In16BitMode, Has386]>;
}

let isPseudo = 1, Defs = [ES], mayStore = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_FAR_STORE32 : PseudoI<(outs),
    (ins GR16:$seg, GR16_ADDR:$off, GR32:$val),
    [(int_x86_zz_ia16_far_store_i32 GR16:$seg, GR16_ADDR:$off, GR32:$val)]>,
    Requires<[In16BitMode, Has386]>;
}

// A small/medium-model data pointer is a 16-bit DS offset. Unlike a packed
// far pointer it does not need to load a selector into ES before the access.
let isPseudo = 1, mayLoad = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_NEAR_LOAD32 : PseudoI<(outs GR32:$dst),
    (ins GR16_ADDR:$off),
    [(set GR32:$dst, (int_x86_zz_ia16_near_load_i32 GR16_ADDR:$off))]>,
    Requires<[In16BitMode, Has386]>;
}

let isPseudo = 1, mayStore = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_NEAR_STORE32 : PseudoI<(outs),
    (ins GR16_ADDR:$off, GR32:$val),
    [(int_x86_zz_ia16_near_store_i32 GR16_ADDR:$off, GR32:$val)]>,
    Requires<[In16BitMode, Has386]>;
}

let isPseudo = 1, mayLoad = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_SS_LOAD32 : PseudoI<(outs GR32:$dst), (ins GR16_ADDR:$off),
    [(set GR32:$dst, (int_x86_zz_ia16_ss_load_i32 GR16_ADDR:$off))]>,
    Requires<[In16BitMode, Has386]>;
def ZZZ_IA16_CS_LOAD32 : PseudoI<(outs GR32:$dst), (ins GR16_ADDR:$off),
    [(set GR32:$dst, (int_x86_zz_ia16_cs_load_i32 GR16_ADDR:$off))]>,
    Requires<[In16BitMode, Has386]>;
}

let isPseudo = 1, mayStore = 1, hasSideEffects = 0,
    hasNoSchedulingInfo = 1 in {
def ZZZ_IA16_SS_STORE32 : PseudoI<(outs),
    (ins GR16_ADDR:$off, GR32:$val),
    [(int_x86_zz_ia16_ss_store_i32 GR16_ADDR:$off, GR32:$val)]>,
    Requires<[In16BitMode, Has386]>;
def ZZZ_IA16_CS_STORE32 : PseudoI<(outs),
    (ins GR16_ADDR:$off, GR32:$val),
    [(int_x86_zz_ia16_cs_store_i32 GR16_ADDR:$off, GR32:$val)]>,
    Requires<[In16BitMode, Has386]>;
}
