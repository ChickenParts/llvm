#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require_relative 'check-libc-csu-startup'

class LibcCsuStartupGateTest < Minitest::Test
  ASM_HEADERS = <<~HEADERS
    Mach header
         magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags
      MH_MAGIC       6          2  0x00      OBJECT     3        432 0x00000000
    Section
      sectname __text
       segname __TEXT
          size 0x00000074
      offset 460
       align 2^1 (2)
    Section
      sectname __data
       segname __DATA
          size 0x0000000c
      offset 576
       align 2^2 (4)
    Section
      sectname __fvmlib_init0
       segname __TEXT
          size 0x00000000
      offset 588
       align 2^2 (4)
    Section
      sectname __fvmlib_init1
       segname __TEXT
          size 0x00000000
      offset 588
       align 2^2 (4)
  HEADERS

  ASM_SYMBOLS = <<~SYMBOLS
    _NXArgc D 78 0
    _NXArgv D 7c 0
    __cthread_init_routine C 4 0
    __fvmlib_init0 S 80 0
    __fvmlib_init1 S 80 0
    __init_shlibs U 0 0
    __objcInit C 4 0
    _environ D 74 0
    _errno C 4 0
    _exit U 0 0
    _mach_init_routine C 4 0
    _main U 0 0
    start T 0 0
  SYMBOLS

  ASL_DISASSEMBLY = <<~DISASSEMBLY
       0: e5 80 asl.l #2, %d0
  DISASSEMBLY

  INIT_HEADERS = <<~HEADERS
    Mach header
         magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags
      MH_MAGIC       6          2  0x00      OBJECT     3        228 0x00000000
    Section
      sectname __text
       segname __TEXT
          size 0x00000042
      offset 256
       align 2^1 (2)
  HEADERS

  INIT_SYMBOLS = <<~SYMBOLS
    __fvmlib_init0 U 0 0
    __fvmlib_init1 U 0 0
    __init_shlibs T 0 0
  SYMBOLS

  COMBINED_SYMBOLS = ASM_SYMBOLS.sub('__init_shlibs U 0 0',
                                     '__init_shlibs T 0 0')

  def test_accepts_the_crt0_macho_sections_and_symbol_contract
    receipt = { 'adapter' => {
      'stabs_removed' => 7, 'loadable_instruction_count' => 29
    } }

    assert NextCSUStartupCheck.validate_assembly_object!(
      ASM_HEADERS, ASM_SYMBOLS, receipt, ASL_DISASSEMBLY
    )
  end

  def test_rejects_logical_shift_in_place_of_original_arithmetic_shift
    error = assert_raises(NextCSUStartupCheck::CheckFailure) do
      NextCSUStartupCheck.validate_assembly_object!(
        ASM_HEADERS, ASM_SYMBOLS,
        { 'adapter' => { 'stabs_removed' => 7,
                         'loadable_instruction_count' => 29 } },
        "       0: e5 88 lsl.l #2, %d0\n"
      )
    end
    assert_match(/asl\.l #2/, error.message)
  end

  def test_rejects_executable_output_as_a_relocatable_object
    executable_headers = ASM_HEADERS.sub('OBJECT', 'EXECUTE')

    error = assert_raises(NextCSUStartupCheck::CheckFailure) do
      NextCSUStartupCheck.validate_assembly_object!(
        executable_headers, ASM_SYMBOLS,
        { 'adapter' => { 'stabs_removed' => 7,
                         'loadable_instruction_count' => 29 } },
        ASL_DISASSEMBLY
      )
    end
    assert_match(/MH_OBJECT/, error.message)
  end

  def test_accepts_init_shlibs_symbols_and_mach_o_object
    assert NextCSUStartupCheck.validate_init_object!(INIT_HEADERS, INIT_SYMBOLS)
  end

  def test_accepts_combined_object_with_unresolved_entrypoints_and_common_storage
    assert NextCSUStartupCheck.validate_combined_object!(
      ASM_HEADERS, COMBINED_SYMBOLS
    )
  end

  def test_rejects_combined_object_that_allocated_common_storage_early
    error = assert_raises(NextCSUStartupCheck::CheckFailure) do
      NextCSUStartupCheck.validate_combined_object!(
        ASM_HEADERS, COMBINED_SYMBOLS.sub('_errno C 4 0', '_errno C 0 0')
      )
    end
    assert_match(/retain size 4 in n_value/, error.message)
  end
end
