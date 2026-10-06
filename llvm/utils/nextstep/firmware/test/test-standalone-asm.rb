#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/prepare-standalone-asm'

class StandaloneAssemblyTranslatorTest < Minitest::Test
  ASM = NextStandaloneAssembly

  def test_translates_original_preprocessor_assembly_forms_without_losing_labels
    source = <<~ASM_SOURCE
      STKSIZE=8*1024
      PCB_REGS=4
      .data
      .globl _entry; _entry:
      movl sp@((15*4)+8),d0
      moveml #0xffff,sp@-
      moveml sp@+,#0xffff
      moveml _client_pcb+PCB_REGS,#0xffff
      moveml a0@,#0xffff
      movec vbr,d0
      movec d0,vbr
      jra 1f
      jra a0@
      1: rts
      __halt: .asciz "-h"
    ASM_SOURCE

    translated = ASM.translate_preprocessed(source, source_name: 'stand/sacrt0.s',
                                           verify_inventory: false)

    assert_equal [
      '.set STKSIZE, 8192',
      '.set PCB_REGS, 4',
      '.data',
      '.globl _entry',
      '_entry:',
      'move.l 68(%sp), %d0',
      'movem.l %d0-%d7/%a0-%a7, -(%sp)',
      'movem.l (%sp)+, %d0-%d7/%a0-%a7',
      'movem.l _client_pcb+4, %d0-%d7/%a0-%a7',
      'movem.l (%a0), %d0-%d7/%a0-%a7',
      'movec %vbr, %d0',
      'movec %d0, %vbr',
      'bra 1f',
      'jmp (%a0)',
      '1:',
      'rts',
      '__halt:',
      '.asciz "-h"'
    ], translated.lines.map(&:strip)
  end

  def test_address_register_arithmetic_uses_equivalent_m68k_operations
    source = <<~ASM_SOURCE
      addl d0,a0
      subw #1,a0
      cmpl a0,a1
      addql #4,sp
    ASM_SOURCE

    translated = ASM.translate_preprocessed(source, source_name: 'stand/misc.s',
                                           verify_inventory: false)

    assert_equal [
      'adda.l %d0, %a0',
      'suba.w #1, %a0',
      'cmpa.l %a0, %a1',
      'adda.l #4, %sp'
    ], translated.lines.map(&:strip)
  end

  def test_translates_bit_test_instruction
    translated = ASM.translate_preprocessed("btst #1,d0\n", source_name: 'next/libc.s',
                                           verify_inventory: false)

    assert_equal "btst #1, %d0\n", translated
  end

  def test_translates_immediate_compare_to_the_mc_mnemonic
    translated = ASM.translate_preprocessed("cmpl #64,d2\n", source_name: 'next/libc.s',
                                           verify_inventory: false)

    assert_equal "cmpi.l #64, %d2\n", translated
  end

  def test_address_register_quick_word_uses_full_width_address_arithmetic
    translated = ASM.translate_preprocessed("subqw #1,a0\n", source_name: 'next/libc.s',
                                           verify_inventory: false)

    assert_equal "suba.l #1, %a0\n", translated
  end

  def test_jra_label_remains_a_relative_branch
    translated = ASM.translate_preprocessed("jra 2f\n2: rts\n", source_name: 'next/libc.s',
                                           verify_inventory: false)

    assert_equal ['bra 2f', '2:', 'rts'], translated.lines.map(&:strip)
  end

  def test_normalizes_pc_indexed_jump_and_keeps_data_bytes
    source = <<~ASM_SOURCE
      jmp pc@(0,d1)
      .byte 0x00,0x01,0xff
    ASM_SOURCE

    translated = ASM.translate_preprocessed(source, source_name: 'next/libc.s',
                                           verify_inventory: false)

    assert_equal ['jmp (0, %pc, %d1)', '.byte 0x00, 0x01, 0xff'],
                 translated.lines.map(&:strip)
  end

  def test_rejects_unknown_instruction_directive_and_operand_forms
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed("fmovem fp0/fp1,sp@-\n", source_name: 'stand/misc.s')
    end
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed(".macro hidden\n", source_name: 'stand/misc.s')
    end
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed("movl sp@(4,d0.w),d1\n", source_name: 'stand/misc.s')
    end
  end

  def test_rejects_unsupported_movem_mask_and_numeric_expressions
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed("moveml #0x000f,sp@-\n", source_name: 'stand/sacrt0.s')
    end
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed("movl #(1<<8),d0\n", source_name: 'stand/sacrt0.s')
    end
  end

  def test_only_historical_standalone_units_are_translatable
    assert_equal %w[stand/sacrt0.s stand/misc.s next/libc.s],
                 ASM::SUPPORTED_UNITS
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.translate_preprocessed("rts\n", source_name: 'stand/boot.s')
    end
  end

  def test_historical_preprocessing_keeps_unit_specific_assembler_define_and_no_optimization
    ASM::SUPPORTED_UNITS.each do |unit|
      command = ASM.preprocessor_command('/tool/clang', '/sdk', unit, '/source',
                                         '/output.s', '/output.d')
      refute_includes command, '-O'
      assert_includes command, '-E'
      assert_equal unit != 'stand/sacrt0.s', command.include?('-DASSEMBLER')
    end
  end

  def test_rejects_output_under_read_only_input_before_creating_it
    temporary_root = Dir.mktmpdir('standalone-asm-path-guard-', ASM::OUTPUT_ROOT)
    read_only_input = File.join(temporary_root, 'readonly')
    requested = File.join(read_only_input, 'generated')
    FileUtils.mkdir_p(read_only_input)

    assert_raises(ASM::UnsupportedSyntax) do
      ASM.check_output_path!(requested, [File.realpath(read_only_input)])
    end
    refute File.exist?(requested)
  ensure
    FileUtils.remove_entry(temporary_root) if temporary_root && File.exist?(temporary_root)
  end

  def test_stage_only_rejects_units_outside_the_historical_allowlist
    assert_raises(ASM::UnsupportedSyntax) do
      ASM.stage_unit!(mach_root: '/missing', sysroot: '/missing', clang: '/missing',
                      source_name: 'stand/boot.s', output_dir: '/mnt/build/llvm/rejected')
    end
  end
end
