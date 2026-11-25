#!/usr/bin/env ruby

require 'minitest/autorun'
require_relative 'startup_contract'

class IA16DOSStartupContractTest < Minitest::Test
  Contract = IA16DOSStartup

  def psp_tail(body)
    body = body.b
    [body.bytesize].pack('C') + body + "\r".b
  end

  def environment(entries, trailer: nil)
    block = entries.empty? ? "\0\0".b : entries.join("\0".b).b + "\0\0".b
    return block unless trailer

    path = trailer.b + "\0".b
    block + [1].pack('v') + path
  end

  def test_all_five_profiles_have_distinct_pointer_and_call_costs
    assert_equal %i[tiny small medium compact large], Contract::PROFILES.keys
    assert_equal 2, Contract::PROFILES.fetch(:tiny).fetch(:near_data_pointer_bytes)
    assert_equal 2, Contract::PROFILES.fetch(:small).fetch(:near_code_return_bytes)
    assert_equal 4, Contract::PROFILES.fetch(:medium).fetch(:near_code_return_bytes)
    assert_equal 4, Contract::PROFILES.fetch(:compact).fetch(:far_data_pointer_bytes)
    assert_equal 4, Contract::PROFILES.fetch(:large).fetch(:near_code_return_bytes)
  end

  def test_exec_parent_uses_generated_program_paths
    parent = File.read(File.join(__dir__, 'exec-parent.asm'))
    assert_match(/^%include ["']exec-paths\.inc["']$/, parent)
  end

  def test_exec_parent_checks_malformed_environment_before_copy
    parent = File.read(File.join(__dir__, 'exec-parent.asm'))
    assert_match(/call\s+build_malformed_environment[\s\S]*?call\s+execute_child[\s\S]*?cmp\s+ax,\s*0x00ff[\s\S]*?call\s+verify_sentinels/, parent)
    assert_match(/build_malformed_environment:[\s\S]*?mov\s+byte\s+\[es:di\],\s*0[\s\S]*?mov\s+byte\s+\[es:di\],\s*'X'/,
                 parent)
  end

  def test_exec_parent_checks_exact_and_one_past_path_with_sentinels
    parent = File.read(File.join(__dir__, 'exec-parent.asm'))
    assert_match(/%ifdef PATH_BOUNDARY_ONLY[\s\S]*?cmp\s+ax,\s*0x0032[\s\S]*?mov\s+ax,\s*\[0x80\][\s\S]*?call\s+verify_sentinels[\s\S]*?call\s+verify_path_guard[\s\S]*?cmp\s+ax,\s*0x00ff[\s\S]*?mov\s+ax,\s*\[0x80\][\s\S]*?call\s+verify_sentinels[\s\S]*?call\s+verify_path_guard[\s\S]*?%endif/, parent)
    entry = File.read(File.join(__dir__, 'path-boundary-entry.S'))
    assert_match(/movb\s+\$0x62,\s*%ah[\s\S]*?int\s+\$0x21[\s\S]*?movw\s+%es:0x2c,\s*%si/, entry)
    assert_match(/subw\s+\$0x200,\s*%cx[\s\S]*?movw\s+%cs:\.Lpsp_segment,\s*%ax[\s\S]*?movw\s+%ax,\s*%es[\s\S]*?movb\s+\$0x4a,\s*%ah/, entry)
    assert_match(/movw\s+\$0x120,\s*%bx[\s\S]*?movb\s+\$0x48,\s*%ah[\s\S]*?int\s+\$0x21/, entry)
    assert_match(/movb\s+\$0x48,\s*%ah[\s\S]*?int\s+\$0x21\s+jc\s+\.Lfixture_failure\s+movw\s+%ax,\s*%cs:\.Ltarget_environment_segment/, entry)
    assert_match(/movw\s+\$4096,\s*%cx[\s\S]*?rep\s+movsb[\s\S]*?movw\s+\$1,\s*%ax[\s\S]*?rep\s+stosb[\s\S]*?movb\s+\$0xa5,\s*%al[\s\S]*?jmp\s+_start/, entry)
    assert_match(/movw\s+%ss,\s*%ax[\s\S]*?movw\s+%ax,\s*%es[\s\S]*?movb\s+\$0xa5,\s*%es:ia16_startup_bss_probe[\s\S]*?movw\s+\$__ia16_startup_stack_floor,\s*%di[\s\S]*?movw\s+\$0x5aa5,\s*%ax[\s\S]*?movw\s+%ax,\s*%es:\(%di\)/, entry)
    assert_includes parent, "mov     al, 'P'"
    assert_includes entry, "movb\t$'E', %al"
    assert_includes entry, "movb\t$'T', %al"
    assert_includes entry, "movb\t$'J', %al"
    refute_match(/^\s*(?:pushw?|call)\b/i, entry)
  end

  def test_debug_exit_success_is_recorded_as_a_passed_guest
    runner = File.read(File.join(__dir__, 'run.rb'))
    assert_includes runner, "ownership['state'] = qemu_code == 33 ? 'passed' : 'exited'"
    assert_includes runner, "entry_flag = -e __ia16_startup_path_boundary_entry"
    assert_includes runner, "run_guest_lane(manifest, output, qemu, boundary_disk, model, 'path-boundary')"
    assert_includes runner, 'probe_flags = -DIA16_STARTUP_PATH_BOUNDARY_PROBE=1'
    assert_includes runner, "'default' => default_config"
    assert_includes runner, "'default' => default_assert"
    assert_includes runner, 'default_stack_floor_symbol'
  end

  def test_tiny_low_memory_emergency_stack_guest_is_wired_into_acceptance
    runner = File.read(File.join(__dir__, 'run.rb'))
    assert_includes runner, "low-memory-parent.asm"
    assert_includes runner, '--defsym=__ia16_startup_stack_floor=0xe000'
    assert_includes runner, 'LOW-MEMORY-PASS'
    assert_match(/run_guest_lane\(manifest, output, qemu, low_memory_disk, 'tiny', 'low-memory'/,
                 runner)
  end

  def test_all_profiles_accept_260_byte_path_and_reject_one_past
    exact_path = environment(['A=1'.b], trailer: 'P'.b * 259)
    one_past_path = environment(['A=1'.b], trailer: 'P'.b * 260)

    Contract::PROFILES.each_key do |model|
      measured = Contract.account(model: model, environment: exact_path, dos_major: 3,
                                  psp_command_tail: psp_tail(''.b))
      assert_equal 260, measured.program_path_bytes, "#{model} exact path limit"
      assert_contract_error(:program_path_bytes) do
        Contract.account(model: model, environment: one_past_path, dos_major: 3,
                         psp_command_tail: psp_tail(''.b))
      end
    end
  end

  def test_accepts_exact_environment_path_tail_and_combined_profile_maxima
    entries = Array.new(127) { 'A=1'.b }
    entries << ("X=".b + ("A".b * 3584))
    env = environment(entries, trailer: "P".b * 259)
    tail_body = ("x ".b * 62) + "xx".b
    assert_equal 4096, env.byteslice(0, 4096).bytesize
    assert_equal 126, tail_body.bytesize

    measured = Contract.account(model: :large, environment: env, dos_major: 3,
                                psp_command_tail: psp_tail(tail_body),
                                reserve_bytes: Contract::DEFAULT_STACK_RESERVE)
    assert_equal 128, measured.environment_entries
    assert_equal 4096, measured.environment_bytes
    assert_equal 260, measured.program_path_bytes
    assert_equal 64, measured.argc
    assert_equal 127, measured.argument_scratch_bytes
    assert_equal 4358, measured.copied_environment_bytes
    assert_equal 5536, measured.startup_stack_bytes
    assert_equal 1024, measured.reserve_bytes
    assert_equal 6560, measured.required_stack_bytes
  end

  def test_rejects_one_past_each_supported_input_limit
    too_long_environment = environment(["A=".b + ("x".b * 4094)])
    assert_contract_error(:environment_bytes) do
      Contract.account(model: :small, environment: too_long_environment, dos_major: 2,
                       psp_command_tail: psp_tail("".b))
    end

    too_many_entries = environment(Array.new(129) { 'A=1'.b })
    assert_contract_error(:environment_entries) do
      Contract.account(model: :small, environment: too_many_entries, dos_major: 2,
                       psp_command_tail: psp_tail("".b))
    end

    too_long_path = environment(['A=1'.b], trailer: 'P'.b * 260)
    assert_contract_error(:program_path_bytes) do
      Contract.account(model: :small, environment: too_long_path, dos_major: 3,
                       psp_command_tail: psp_tail("".b))
    end

    assert_contract_error(:command_tail_bytes) do
      Contract.account(model: :small, environment: nil, dos_major: 3,
                       psp_command_tail: psp_tail('x'.b * 127))
    end

  end

  def test_preserves_dos2_and_null_environment_semantics
    dos2 = Contract.parse_environment(environment(['A=1'.b]), dos_major: 2)
    assert_equal 1, dos2.entries.length
    assert_equal 0, dos2.program_path_bytes
    assert_equal :psp_empty, dos2.argv0_source

    null_environment = Contract.parse_environment(nil, dos_major: 3)
    assert_equal [], null_environment.entries
    assert_equal 0, null_environment.copied_bytes
    assert_equal :psp_empty, null_environment.argv0_source

    null_env_cost = Contract.account(model: :tiny, environment: nil, dos_major: 3,
                                    psp_command_tail: psp_tail(''), reserve_bytes: 0)
    assert_equal 4, null_env_cost.null_environment_padding_bytes
    assert_equal 18, null_env_cost.startup_stack_bytes
  end

  def test_rejects_unterminated_or_inconsistent_environment_trailers
    assert_contract_error(:environment_terminator) do
      Contract.parse_environment('A=1'.b + "\0".b, dos_major: 2)
    end

    bad_path_count = "A=1\0\0".b + [2].pack('v') + 'P'.b + "\0".b
    assert_contract_error(:program_path_count) do
      Contract.parse_environment(bad_path_count, dos_major: 3)
    end

    unterminated_path = "A=1\0\0".b + [1].pack('v') + 'PX'.b
    assert_contract_error(:program_path_trailer) do
      Contract.parse_environment(unterminated_path, dos_major: 3)
    end

    assert_contract_error(:program_path_trailer) do
      Contract.parse_environment("A=1\0\0".b, dos_major: 3)
    end

    assert_contract_error(:environment_terminator) do
      Contract.parse_environment("\0A=1\0\0".b, dos_major: 3)
    end
  end

  def test_parser_preserves_quote_backslash_and_empty_argument_rules
    parsed = Contract.parse_command_tail(psp_tail('alpha "two words" "" a\\"b c\\\\d'))
    assert_equal ['alpha', 'two words', '', 'a"b', 'c\\d'], parsed.arguments
    assert_equal 6, parsed.argc
    assert_equal parsed.arguments.sum { |argument| argument.bytesize + 1 },
      parsed.scratch_bytes
  end

  def test_parser_preserves_backslashes_before_separators_and_tail_cr
    outside_separator = Contract.parse_command_tail(psp_tail('alpha\\ beta'))
    assert_equal ['alpha\\', 'beta'], outside_separator.arguments

    outside_cr = Contract.parse_command_tail(psp_tail('alpha\\'))
    assert_equal ['alpha\\'], outside_cr.arguments

    inside_cr = Contract.parse_command_tail(psp_tail('"alpha\\'))
    assert_equal ['alpha\\'], inside_cr.arguments
  end

  def test_rejects_early_cr_and_mismatched_psp_length
    assert_contract_error(:command_tail_terminator) do
      Contract.parse_command_tail([3].pack('C') + "a\rb\r".b)
    end

    assert_contract_error(:command_tail_terminator) do
      Contract.parse_command_tail([2].pack('C') + "abc\r".b)
    end
  end

  def test_checks_offset_zero_as_a_65536_byte_stack_top
    env = environment(['A=1'.b], trailer: 'P'.b)
    tail = psp_tail('x'.b)
    measured = Contract.account(model: :small, environment: env, dos_major: 3,
                                psp_command_tail: tail)
    exact_floor = 65_536 - measured.required_stack_bytes
    exact = Contract.preflight(measured, stack_top: 0, stack_floor: exact_floor)
    short = Contract.preflight(measured, stack_top: 0, stack_floor: exact_floor + 1)
    assert exact.accepted
    refute short.accepted
    assert_equal :insufficient_stack, short.reason
  end

  def test_exact_fit_passes_and_one_byte_less_fails
    measured = Contract.account(model: :medium, environment: nil, dos_major: 3,
                                psp_command_tail: psp_tail(''))
    exact = Contract.preflight(measured, stack_top: measured.required_stack_bytes,
                               stack_floor: 0)
    short = Contract.preflight(measured, stack_top: measured.required_stack_bytes - 1,
                               stack_floor: 0)
    assert exact.accepted
    refute short.accepted
  end

  def test_exact_fit_and_one_byte_less_for_every_profile
    env = environment(['A=1'.b], trailer: 'P'.b)
    tail = psp_tail('one two'.b)

    Contract::PROFILES.each_key do |model|
      measured = Contract.account(model: model, environment: env, dos_major: 3,
                                  psp_command_tail: tail)
      top = model == :tiny ? 0xfffe : 0
      floor = (top.zero? ? Contract::SEGMENT_BYTES : top) -
        measured.required_stack_bytes
      exact = Contract.preflight(measured, stack_top: top, stack_floor: floor)
      short = Contract.preflight(measured, stack_top: top, stack_floor: floor + 1)
      assert exact.accepted, "#{model} should accept its exact combined fit"
      refute short.accepted, "#{model} should refuse one byte below its fit"
      assert_equal :insufficient_stack, short.reason
    end
  end

  def test_segment_ranges_reject_offset_wrap
    assert Contract.segment_range?(0xfffe, 2)
    refute Contract.segment_range?(0xfffe, 3)
    refute Contract.segment_range?(0xffff, 2)
  end

  def test_refuses_checked_stack_cost_overflow
    assert_contract_error(:stack_cost_overflow) do
      Contract.account(model: :large, environment: environment(['A=1'.b]), dos_major: 2,
                       psp_command_tail: psp_tail(''), reserve_bytes: 0xffff)
    end
  end

  private

  def assert_contract_error(reason)
    error = assert_raises(Contract::ContractError) { yield }
    assert_equal reason, error.reason
  end
end
