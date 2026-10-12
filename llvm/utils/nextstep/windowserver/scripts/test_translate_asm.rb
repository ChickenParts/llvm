#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require_relative 'translate_asm'

class NextstepAssemblyTranslationTest < Minitest::Test
  def setup
    assert_respond_to NextstepAssemblyTranslation, :translate_text
  end

  def translate(source, allow_drop_stabs: false)
    NextstepAssemblyTranslation.translate_text(
      source,
      allow_drop_stabs: allow_drop_stabs
    )
  end

  def test_translates_sun_operands_mnemonics_and_register_masks
    source = <<~ASM
      entry:
      \tmovel d0,a1@(JB_D2*4) | original comment
      \tcmpw #1,d6
      \tbeqs done
      \tmoveml #0x7cfc,a0@(JB_D2*4)
      done: jra entry
    ASM

    result = translate(source)

    assert_equal <<~ASM, result.output
      entry:
      \tmove.l %d0, JB_D2*4(%a1)
      \tcmpi.w #1, %d6
      \tbeq.s done
      \tmovem.l %d2-%d7/%a2-%a6, JB_D2*4(%a0)
      done: bra entry
    ASM
    assert_equal 5, result.adapter_counts.fetch('mnemonic_aliases')
    assert_operator result.adapter_counts.fetch('motorola_addressing'), :>=, 2
    assert_equal 1, result.adapter_counts.fetch('pipe_comments_removed')
  end

  def test_preserves_cpp_and_macro_lines_while_normalizing_ignored_trailers
    source = <<~ASM
      #include "defs.h"
      #define ENTRY(name) .globl CAT(_,name); CAT(_,name):
      #if ISP==isp_mc68020
      ENTRY(sample)
      #else ISP==isp_mc68020
      RET
      #endif ISP==isp_mc68020
    ASM

    result = begin
      translate(source)
    rescue NextstepAssemblyTranslation::UnsupportedSyntax => error
      flunk "expected supported syntax, but translator rejected it: #{error.message}"
    end

    assert_equal <<~ASM, result.output
      #include "defs.h"
      #define ENTRY(name) .globl CAT(_,name); CAT(_,name):
      #if ISP==isp_mc68020
      ENTRY(sample)
      #else
      RET
      #endif
    ASM
    assert_equal 2, result.adapter_counts.fetch('preprocessor_trailers_removed')
  end

  def test_rejects_stabs_unless_debug_loss_is_explicit
    source = ".stabs \"source.c\",100,0,0,Ltext\n"

    error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
      translate(source)
    end
    assert_match(/\.stabs/, error.message)

    result = translate(source, allow_drop_stabs: true)
    assert_equal "\n", result.output
    assert_equal 1, result.adapter_counts.fetch('stabs_dropped')
    assert_equal [{ 'line' => 1, 'record' => '.stabs "source.c",100,0,0,Ltext' }],
                 result.dropped_debug_records
  end

  def test_stabs_opt_in_is_restricted_to_two_pinned_trap_units_and_exact_count
    result = translate(<<~ASM, allow_drop_stabs: true)
      .stabs "source.c",100,0,0,Ltext
      .stabs "source.c",100,0,0,Ltext
    ASM
    error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
      NextstepAssemblyTranslation.validate_stabs_policy!(
        'bintree/piece.030.s', result, allow_drop_stabs: true
      )
    end
    assert_match(/restricted/, error.message)

    error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
      NextstepAssemblyTranslation.validate_stabs_policy!(
        'device/blacktrap.030.s', translate(".stabs \"source.c\",100,0,0,Ltext\n", allow_drop_stabs: true),
        allow_drop_stabs: true
      )
    end
    assert_match(/exactly two/, error.message)
  end

  def test_rejects_unknown_directives_and_instructions
    ['.org 4', 'movec %vbr,%d0'].each do |source|
      error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
        translate("#{source}\n")
      end
      assert_match(/unsupported/, error.message)
    end

    error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
      translate("\n.org 4\n")
    end
    assert_match(/line 2/, error.message)
  end

  def test_translates_omitted_index_displacement_and_word_address_add
    source = <<~ASM
      \tmoveb a0@(d0:l:4),d1
      \taddw a6@(-32),a0
    ASM

    result = begin
      translate(source)
    rescue NextstepAssemblyTranslation::UnsupportedSyntax => error
      flunk "expected supported syntax, but translator rejected it: #{error.message}"
    end

    assert_equal <<~ASM, result.output
      \tmove.b 0(%a0, %d0.l*4), %d1
      \tadda.w -32(%a6), %a0
    ASM
  end

  def test_translates_address_register_subtraction
    result = translate("\tsubw #12,sp\n")
    assert_equal "\tsuba.w #12, %sp\n", result.output
  end

  def test_translates_multiple_globals_link_and_stack_movem_masks
    source = <<~ASM
      .globl _first,_second
      \tlink a6,#0
      \tmoveml sp@+,#0x3
      \tmoveml #0x3000,sp@-
    ASM

    result = begin
      translate(source)
    rescue NextstepAssemblyTranslation::UnsupportedSyntax => error
      flunk "expected supported syntax, but translator rejected it: #{error.message}"
    end

    assert_equal <<~ASM, result.output
      .globl _first, _second
      \tlink.w %a6, #0
      \tmovem.l (%sp)+, %d0-%d1
      \tmovem.l %d2-%d3, -(%sp)
    ASM
    assert_equal 2, result.adapter_counts.fetch('movem_masks_expanded')
  end

  def test_normalizes_common_symbol_directive
    result = translate(".comm _mach_init_routine,4\n")
    assert_equal ".comm _mach_init_routine, 4\n", result.output
  end

  def test_normalizes_fvmlib_startup_section_directives
    result = translate(".fvmlib_init0\n__fvmlib_init0:\n.fvmlib_init1\n__fvmlib_init1:\n")
    assert_equal <<~ASM, result.output
      .section __TEXT,__fvmlib_init0
      __fvmlib_init0:
      .section __TEXT,__fvmlib_init1
      __fvmlib_init1:
    ASM
    assert_equal 2, result.adapter_counts.fetch('fvmlib_init_sections_normalized')
  end

  def test_preserves_nop_instruction
    result = translate("\tnop\n")
    assert_equal "\tnop\n", result.output
  end

  def test_translates_even_and_numeric_macro_movem_masks
    source = <<~ASM
      #define STACK_MASK 0x3000
      .even
      \tmoveml #STACK_MASK,sp@-
    ASM

    result = begin
      translate(source)
    rescue NextstepAssemblyTranslation::UnsupportedSyntax => error
      flunk "expected supported syntax, but translator rejected it: #{error.message}"
    end

    assert_equal <<~ASM, result.output
      #define STACK_MASK 0x3000
      .p2align 1
      \tmovem.l %d2-%d3, -(%sp)
    ASM
    assert_equal 1, result.adapter_counts.fetch('even_alignment_normalized')
    assert_equal 1, result.adapter_counts.fetch('movem_masks_expanded')

    assignment = translate("STACK_MASK = 0x3000\n\tmoveml #STACK_MASK,sp@-\n")
    assert_equal "STACK_MASK = 0x3000\n\tmovem.l %d2-%d3, -(%sp)\n", assignment.output

    conditional = <<~ASM
      #define STACK_MASK 0x3000
      #if PROFILE
      #define STACK_MASK 0x3c00
      #endif
      \tmoveml #STACK_MASK,sp@-
    ASM
    error = assert_raises(NextstepAssemblyTranslation::UnsupportedSyntax) do
      translate(conditional)
    end
    assert_match(/symbolic MOVEM mask/, error.message)
  end

  def test_normalizes_legacy_fmovem_size_from_register_class
    result = translate(<<~ASM)
      \tfmovem fpc/fps/fpi,a0@(12)
      \tfmovem fp2/fp3,a0@+
    ASM

    assert_equal <<~ASM, result.output
      \tfmovem.l %fpcr/%fpsr/%fpiar, 12(%a0)
      \tfmovem.x %fp2/%fp3, (%a0)+
    ASM
    assert_equal 2, result.adapter_counts.fetch('fmovem_sizes_inferred')
  end

  def test_redefines_legacy_header_operand_macros_in_native_syntax
    result = translate(<<~ASM)
      #include "DEFSmach.h"
      \tmove.l PARAMX(4),d0
    ASM

    assert_equal <<~ASM, result.output
      #include "DEFSmach.h"
      #undef PARAMX
      #ifdef PROF
      #define PARAMX(n) 8+n(%a6)
      #else
      #define PARAMX(n) 4+n(%sp)
      #endif
      \tmove.l PARAMX(4), %d0
    ASM
    assert_equal 1, result.adapter_counts.fetch('legacy_parameter_macro_adaptations')

    cframe = translate(<<~ASM)
      #include "cframe.h"
      \tmove.l a_p0,a0
      \tlea a_p1,a1
      \tmove.l a_ra,d0
    ASM
    assert_equal <<~ASM, cframe.output
      #include "cframe.h"
      #undef a_ra
      #undef a_p0
      #undef a_p1
      #define a_ra (%sp)
      #define a_p0 4(%sp)
      #define a_p1 8(%sp)
      \tmove.l a_p0, %a0
      \tlea a_p1, %a1
      \tmove.l a_ra, %d0
    ASM
    assert_equal 1, cframe.adapter_counts.fetch('legacy_cframe_macro_adaptations')
  end

  def test_translates_immediate_eor_to_eori_and_condition_code_register
    result = translate("\teorb #16,cc\n")

    assert_equal "\teori.b #16, %ccr\n", result.output
    assert_equal 1, result.adapter_counts.fetch('immediate_eor_opcodes')
  end
end
