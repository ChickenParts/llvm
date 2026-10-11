#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require_relative 'prepare-libc-csu-asm'

class LibcCsuAssemblyAdapterTest < Minitest::Test
  def test_translates_the_profiled_gcrt0_instruction_forms
    source = <<~'ASM'
      .text
      .globl start
      start:
      link a6,#0
      movl d0,sp@-
      pea eprol
      jbsr _monstartup
      addqw #8,sp
    ASM

    expected = <<~'ASM'
      .text
      .globl start
      start:
      link.w %a6, #0
      move.l %d0, -(%sp)
      pea eprol
      bsr.l _monstartup
      addq.w #8, %sp
    ASM
    assert_equal expected, NextCSUAssembly.translate_preprocessed(
      source, verify_inventory: false, profile: :gcrt0
    )
  end

  def test_translates_preprocessed_crt0_without_editing_the_source
    source = <<~'ASM'
      # 35 "/archive/libc/next/csu/crt0.s"
      .text
      .even
      .stabs "crt0.s",100,0,0,L_start
      .data
      .even
      .globl _environ
      _environ:
      .long 0
      .text
      .globl start
      start:
      movl sp,a0 | pointer to kernel frame
      subw #12,sp
      movl a0@+,d0
      movl a0,sp@(4)
      addql #1,d0
      asll #2,d0
      addl d0,a0
      jbsr __init_shlibs
      jsr a0@
      .fvmlib_init0
      .globl __fvmlib_init0
      __fvmlib_init0:
      .fvmlib_init1
      .globl __fvmlib_init1
      __fvmlib_init1:
    ASM

    assert_equal <<~'ASM', NextCSUAssembly.translate_preprocessed(source, verify_inventory: false)
      .text
      .balign 2
      .data
      .balign 4
      .globl _environ
      _environ:
      .long 0
      .text
      .globl start
      start:
      move.l %sp, %a0
      suba.w #12, %sp
      move.l (%a0)+, %d0
      move.l %a0, 4(%sp)
      addq.l #1, %d0
      asl.l #2, %d0
      adda.l %d0, %a0
      bsr.l __init_shlibs
      jsr (%a0)
      .section __TEXT,__fvmlib_init0
      .balign 4
      .globl __fvmlib_init0
      __fvmlib_init0:
      .section __TEXT,__fvmlib_init1
      .balign 4
      .globl __fvmlib_init1
      __fvmlib_init1:
    ASM
  end

  def test_rejects_an_unrecognized_active_instruction
    assert_raises(NextCSUAssembly::UnsupportedSyntax) do
      NextCSUAssembly.translate_preprocessed("madeup d0,a0\n")
    end
  end
end
