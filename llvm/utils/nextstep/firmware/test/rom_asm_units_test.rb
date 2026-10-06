require 'minitest/autorun'
require_relative '../lib/prepare-rom-asm-units'

class ROMAssemblyUnitsTest < Minitest::Test
  def translate(source)
    NextROMAssemblyUnits.translate_with_stats(
      source, source_name: 'pot/MemoryTest.s', verify_inventory: false
    )
  end

  def test_predecrement_movem_mask_uses_reversed_register_order
    source = <<~ASM
      .globl _probe
    _probe:
      moveml #0x7ffe,sp@-
      moveml sp@+,#0x7ffe
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'movem.l %d1-%d7/%a0-%a6, -(%sp)'
    assert_includes translated, 'movem.l (%sp)+, %d1-%d7/%a0-%a6'
  end

  def test_sparse_movem_mask_does_not_expand_unset_registers
    source = <<~ASM
      .globl _probe
    _probe:
      moveml #0x0005,sp@-
      rts
    ASM

    assert_includes translate(source).fetch(:translated),
                    'movem.l %a5/%a7, -(%sp)'
  end

  def test_multiple_globals_and_word_data_keep_the_source_inventory
    source = <<~ASM
      .globl _first, _second
    _first:
      .word 0xf4f8
    _second:
      rts
    ASM

    report = translate(source)

    assert_equal ['_first', '_second'], report.fetch(:globals)
    assert_equal({ '.globl' => 1, '.word' => 1 }, report.fetch(:directives))
    assert_includes report.fetch(:translated), ".globl _first\n.globl _second"
    assert_includes report.fetch(:translated), '.short 62712'
  end

  def test_move_to_address_register_and_sun_size_suffix_keep_architecture_semantics
    source = <<~ASM
      .globl _probe
    _probe:
      movl #_external:l,a0
      lea a0@(0x20:l),a1
      movw #~1,d0
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'move.l #_external, %a0'
    assert_includes translated, 'lea 32(%a0), %a1'
    assert_includes translated, 'move.w #-2, %d0'
  end

  def test_immediate_logical_and_compare_spellings_match_mc_forms
    source = <<~ASM
      .globl _probe
    _probe:
      orl #1,d0
      andl #~1,d1
      cmpl #0x10,d2
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'or.l #1, %d0'
    assert_includes translated, 'and.l #-2, %d1'
    assert_includes translated, 'cmpi.l #16, %d2'
  end

  def test_short_subroutine_branch_spelling_is_explicit
    source = <<~ASM
      .globl _probe
    _probe:
      bsrs 0f
      rts
    0: rts
    ASM

    assert_includes translate(source).fetch(:translated), 'bsr.b 0f'
  end

  def test_absolute_constant_ea_is_unparenthesized
    source = <<~ASM
      BASE = 0x020c0000
      .globl _probe
    _probe:
      movl d0,BASE+0x34
      rts
    ASM

    assert_includes translate(source).fetch(:translated), 'move.l %d0, 34340916'
  end

  def test_move_control_register_usp_uses_supported_move_form
    source = <<~ASM
      .globl _probe
    _probe:
      movc usp,a0
      movc a0,usp
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'move.l %usp, %a0'
    assert_includes translated, 'move.l %a0, %usp'
  end

  def test_unary_sun_fsqrt_spelling_explicitly_targets_the_same_register
    source = <<~ASM
      .globl _probe
    _probe:
      fsqrtx fp2
      rts
    ASM

    assert_includes translate(source).fetch(:translated), 'fsqrt.x %fp2, %fp2'
  end

  def test_subq_displacement_form_is_preserved_for_backend_support
    source = <<~ASM
      .globl _probe
    _probe:
      subql #3,sp@(4)
      rts
    ASM

    assert_includes translate(source).fetch(:translated), 'subq.l #3, 4(%sp)'
  end

  def test_sun_or_immediate_and_arithmetic_shift_spellings_use_mc_names
    source = <<~ASM
      .globl _probe
    _probe:
      oril #1,d0
      asll #2,d1
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'or.l #1, %d0'
    assert_includes translated, 'asl.l #2, %d1'
    refute_includes translated, 'lsl.l #2, %d1'
  end

  def test_backward_numeric_branch_can_target_a_label_on_the_same_instruction
    source = <<~ASM
      .globl _probe
    _probe:
    0: dbra d0,0b
      rts
    ASM

    assert_includes translate(source).fetch(:translated), 'dbra %d0, 0b'
  end

  def test_sun_single_precision_add_and_sub_keep_format_suffix
    source = <<~ASM
      .globl _probe
    _probe:
      fadds fp0,fp1
      fsubs fp2,fp3
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'fadd.s %fp0, %fp1'
    assert_includes translated, 'fsub.s %fp2, %fp3'
    refute_includes translated, 'fsadd'
    refute_includes translated, 'fssub'
  end

  def test_address_register_bitfield_denotes_memory_indirection
    source = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{0:8},d0
      bfextu d1@{d2:8},d0
      bfextu sp@{31:0},d0
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'bfextu (%a0){0:8}, %d0'
    assert_includes translated, 'bfextu %d1{%d2:8}, %d0'
    assert_includes translated, 'bfextu (%sp){31:0}, %d0'
  end

  def test_bitfield_immediate_offset_uses_its_five_bit_range
    valid = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{31:8},d0
      rts
    ASM

    assert_includes translate(valid).fetch(:translated), 'bfextu (%a0){31:8}, %d0'

    invalid = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{32:8},d0
      rts
    ASM

    assert_raises(NextStandaloneAssembly::UnsupportedSyntax) { translate(invalid) }
  end

  def test_bitfield_dynamic_offset_and_width_require_data_registers
    valid = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{d2:d3},d0
      rts
    ASM

    assert_includes translate(valid).fetch(:translated), 'bfextu (%a0){%d2:%d3}, %d0'

    ["bfextu a0@{a2:8},d0", "bfextu a0@{d2:a3},d0"].each do |instruction|
      invalid = ".globl _probe\n_probe:\n  #{instruction}\n  rts\n"
      assert_raises(NextStandaloneAssembly::UnsupportedSyntax) { translate(invalid) }
    end
  end

  def test_bitfield_width_boundary_is_enforced
    valid = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{0:32},d0
      rts
    ASM

    assert_includes translate(valid).fetch(:translated), 'bfextu (%a0){0:32}, %d0'

    invalid = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{0:33},d0
      rts
    ASM

    assert_raises(NextStandaloneAssembly::UnsupportedSyntax) { translate(invalid) }

    malformed = <<~ASM
      .globl _probe
    _probe:
      bfextu a0@{0},d0
      rts
    ASM

    assert_raises(NextStandaloneAssembly::UnsupportedSyntax) { translate(malformed) }
  end

  def test_quick_arithmetic_to_address_register_is_preserved
    source = <<~ASM
      .globl _probe
    _probe:
      addql #1,a0
      subql #8,a1
      addl d0,a2
      subl d1,a3
      addql #1,d0
      rts
    ASM

    translated = translate(source).fetch(:translated)

    assert_includes translated, 'addq.l #1, %a0'
    assert_includes translated, 'subq.l #8, %a1'
    assert_includes translated, 'adda.l %d0, %a2'
    assert_includes translated, 'suba.l %d1, %a3'
    assert_includes translated, 'addq.l #1, %d0'
    refute_includes translated, 'adda.l #1, %a0'
    refute_includes translated, 'suba.l #8, %a1'
  end
end
