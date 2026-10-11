#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

require_relative 'check-libc-prof-runtime'
require_relative 'prepare-libc-gmon-prof'

class LibcProfRuntimeTest < Minitest::Test
  def test_accepts_the_historical_mcount_a6_parent_frame_reads
    disassembly = <<~ASM
      mcount:
        link.w %a6, #0
        move.l (%a6), %a0
        move.l (4,%a6), %a1
        rts
    ASM

    assert NextLibcProfRuntimeCheck.validate_mcount_frame_contract!(disassembly)
  end

  def test_rejects_mcount_that_does_not_read_the_saved_frame_pointer
    disassembly = <<~ASM
      mcount:
        link.w %a6, #0
        move.l (4,%a6), %a1
        rts
    ASM

    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.validate_mcount_frame_contract!(disassembly)
    end
    assert_match(/A6 frame setup and caller-return-address reads/, error.message)
  end

  def test_driver_trace_uses_one_source_and_drops_compile_only_arguments
    source = '/tmp/probe.c'
    depfile = '/tmp/probe.d'
    object = '/tmp/probe.o'
    command = ['/tool/clang', '--target=m68k-next-nextstep', '-MD',
               '-MF', depfile, '-MT', object, '-c', source, '-o', object]

    trace = NextLibcProfRuntimeCheck.driver_trace_command(
      command, source: source, depfile: depfile, object: object,
      trace_output: '/tmp/trace.s'
    )

    assert_equal 1, trace.count(source)
    refute_includes trace, '-MD'
    refute_includes trace, '-MF'
    refute_includes trace, '-MT'
    refute_includes trace, '-c'
    assert_equal ['-###', '-S', source, '-o', '/tmp/trace.s'], trace.last(5)
  end

  def test_cc1_trace_detects_quoted_pg_driver_argument
    assert_respond_to NextLibcProfRuntimeCheck, :cc1_forwards_pg?
    assert NextLibcProfRuntimeCheck.cc1_forwards_pg?(
      '"/tool/clang" "-cc1" "-triple" "m68k-next-nextstep" "-pg" "-o" "probe.s"'
    )
    refute NextLibcProfRuntimeCheck.cc1_forwards_pg?(
      '"/tool/clang" "-cc1" "-triple" "m68k-next-nextstep" "-pg-extra" "probe.s"'
    )
  end

  def test_parses_big_endian_gmon_header_and_one_arc
    bytes = [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12) +
      [0x1010, 0x1040, 3].pack('N3')

    parsed = NextLibcProfRuntimeCheck.parse_gmon_output!(bytes)

    assert_equal({ 'low_pc' => 0x1000, 'high_pc' => 0x1100 },
                 parsed.fetch('text_range'))
    assert_equal 6, parsed.fetch('histogram_counter_count')
    assert_equal 1, parsed.fetch('rawarc_count')
    assert_equal({ 'from_pc' => 0x1010, 'self_pc' => 0x1040, 'count' => 3 },
                 parsed.fetch('rawarc_records').first)
  end

  def test_rejects_gmon_output_without_a_complete_call_arc
    bytes = [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12)

    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.parse_gmon_output!(bytes)
    end
    assert_match(/one or more complete 12-byte rawarc records/, error.message)
  end

  def test_rejects_gmon_arc_addresses_outside_the_profiled_text
    bytes = [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12) +
      [0x1010, 0x1100, 3].pack('N3')

    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.parse_gmon_output!(bytes)
    end
    assert_match(/selfpc .* outside text range/, error.message)
  end

  def test_guest_output_probe_reports_profile_range_and_nonzero_call_arc
    source = File.join(__dir__, 'libc-prof-gmon-output-probe.c')
    Dir.mktmpdir('next-gmon-output-probe-') do |directory|
      executable = File.join(directory, 'probe')
      gmon = File.join(directory, 'gmon.out')
      File.binwrite(gmon, [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12) +
        [0x1010, 0x1040, 3].pack('N3'))
      compiler = ENV.fetch('CC', RbConfig::CONFIG.fetch('CC', 'cc')).split
      compile_status = run_command(
        compiler + ['-std=c89', '-Wall', '-Wextra', '-Werror', source,
                    '-o', executable]
      )
      assert compile_status.success?, 'guest verifier must compile as portable C89'

      output, status = Open3.capture2e(executable, gmon)
      assert status.success?, output
      assert_equal "PROF-GMON-OUT-PASS low=0x00001000 high=0x00001100 arcs=1 count=3\n",
                   output

      File.binwrite(gmon, [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12))
      output, status = Open3.capture2e(executable, gmon)
      refute status.success?, 'guest verifier must reject output without a call arc'
      assert_match(/no complete nonzero call arc/, output)

      File.binwrite(gmon, [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12) +
        [0x1010, 0x1100, 3].pack('N3'))
      output, status = Open3.capture2e(executable, gmon)
      refute status.success?, 'guest verifier must reject out-of-range arc PCs'
      assert_match(/invalid rawarc/, output)

      File.binwrite(gmon, [0x1000, 0x1100, 24].pack('N3') + ("\0" * 12) +
        [0x1010].pack('N'))
      output, status = Open3.capture2e(executable, gmon)
      refute status.success?, 'guest verifier must reject a truncated rawarc'
      assert_match(/truncated rawarc/, output)
    end
  end

  def run_command(command)
    _output, status = Open3.capture2e(*command)
    status
  end

  def test_reads_pc_from_m68k_unixthread_state
    header = [0xfeedface, 6, 2, 2, 1, 88, 0].pack('N7')
    thread_state = [1, 18, *(Array.new(17, 0)), 0x12345678].pack('N*')
    command = [5, 88].pack('N2') + thread_state

    assert_equal 0x12345678,
                 NextLibcProfRuntimeCheck.executable_thread_pc(header + command)
  end

  def test_rejects_profile_executable_with_dynamic_library_load_command
    header = [0xfeedface, 6, 2, 2, 2, 96, 0].pack('N7')
    dynamic_load = [12, 8].pack('N2')
    thread_state = [1, 18, *(Array.new(17, 0)), 0x12345678].pack('N*')
    thread = [5, 88].pack('N2') + thread_state

    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.executable_thread_pc(header + dynamic_load + thread)
    end
    assert_match(/contains dynamic load command/, error.message)
  end

  def test_requires_the_profile_map_to_avoid_sdk_system_archives
    assert NextLibcProfRuntimeCheck.validate_profile_link_map!(
      "libc-34.1-prof/gmon/gmon.prof.o\nlibc_static.a(foo.o)\n"
    )
    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.validate_profile_link_map!(
        "gmon.prof.o\nlibsys_s.a(__write.o)\n"
      )
    end
    assert_match(/must not import/, error.message)
  end

  def test_gmon_output_verifier_must_not_be_instrumented
    assert_respond_to NextLibcProfRuntimeCheck,
                      :validate_gmon_output_probe_symbols!
    symbols = "_main T 0 32\nstart T 0 40\n"
    assert NextLibcProfRuntimeCheck.validate_gmon_output_probe_symbols!(symbols)

    error = assert_raises(NextLibcProfRuntimeCheck::CheckFailure) do
      NextLibcProfRuntimeCheck.validate_gmon_output_probe_symbols!(
        symbols + "mcount U 0 0\n"
      )
    end
    assert_match(/must not reference profiler mcount/, error.message)
  end

  def test_rewrites_only_the_original_gmon_ex_mcount_symbol_pair
    Dir.mktmpdir('next-gmon-rewrite-') do |directory|
      raw = File.join(directory, 'gmon.generated.s')
      translated = File.join(directory, 'gmon.prof.s')
      File.write(raw, ".globl _mcount\n_mcount:\n\tjsr _monitor\n")

      record = NextLibcGmonProf.rewrite_assembly!(raw, translated)

      assert_equal 2, record.fetch('gmon_ex_replacements')
      assert_equal ".globl mcount\nmcount:\n\tjsr _monitor\n", File.read(translated)
      assert_equal Digest::SHA256.file(translated).hexdigest,
                   record.fetch('translated_sha256')
    end
  end

  def test_rejects_an_unexpected_gmon_ex_mcount_occurrence_count
    Dir.mktmpdir('next-gmon-rewrite-') do |directory|
      raw = File.join(directory, 'gmon.generated.s')
      translated = File.join(directory, 'gmon.prof.s')
      File.write(raw, ".globl _mcount\n_mcount:\n\tjsr _mcount_helper\n")

      error = assert_raises(NextLibcGmonProf::Failure) do
        NextLibcGmonProf.rewrite_assembly!(raw, translated)
      end
      assert_match(/expected the gmon.ex symbol\/global pair/, error.message)
      refute File.exist?(translated)
    end
  end
end
