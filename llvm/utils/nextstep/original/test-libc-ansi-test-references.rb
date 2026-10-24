#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class OriginalAnsiTestReferencesTest < Minitest::Test
  CHECKER = File.join(__dir__, 'check-libc-ansi-test-references.rb')

  def setup
    @directory = Dir.mktmpdir('next-ansi-test-references-', '/mnt/build/llvm')
    @source = File.join(@directory, 'ANSI_TEST.c')
    @object = File.join(@directory, 'ANSI_TEST.o')
    @nm = File.join(@directory, 'llvm-nm')
    File.write(@nm, <<~'RUBY')
      #!/usr/bin/env ruby
      unless ARGV.length == 3 && ARGV[0] == '--undefined-only' &&
             ARGV[1] == '--format=posix'
        warn "unexpected llvm-nm arguments: #{ARGV.inspect}"
        exit 64
      end
      contents = File.binread(ARGV.fetch(2))
      if contents == "NM_TOOL_FAILURE\n"
        warn 'fixture llvm-nm failure'
        exit 23
      end
      print contents
    RUBY
    FileUtils.chmod(0o755, @nm)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.directory?(@directory)
  end

  def test_comments_are_ignored_when_scanning_parenthesized_references
    File.write(@source, <<~'C')
      /* (commented_block)(argument); */
      // (commented_line)(argument);
      void declarations(void) { (alpha)(0); }
    C
    File.write(@object, "_alpha U 0 0\n")

    stdout, stderr, status = run_checker

    assert status.success?, stderr
    assert_match(/references=1/, stdout)
  end

  def test_duplicate_source_and_nm_references_are_counted_once
    File.write(@source, <<~'C')
      void declarations(void) {
        (alpha)(1);
        (alpha)(2);
      }
    C
    File.write(@object, "_alpha U 0 0\n_alpha U 0 0\n")

    stdout, stderr, status = run_checker

    assert status.success?, stderr
    assert_match(/references=1/, stdout)
  end

  def test_missing_undefined_reference_fails_with_symbol_name
    File.write(@source, 'void declarations(void) { (alpha)(1); (beta)(2); }')
    File.write(@object, "_alpha U 0 0\n")

    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/missing.*_beta/, stdout + stderr)
  end

  def test_nm_tool_failure_is_reported
    File.write(@source, 'void declarations(void) { (alpha)(1); }')
    File.write(@object, "NM_TOOL_FAILURE\n")

    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/llvm-nm failed.*fixture llvm-nm failure/m, stdout + stderr)
  end

  private

  def run_checker
    Open3.capture3(RbConfig.ruby, CHECKER,
      '--source', @source, '--object', @object, '--nm', @nm)
  end
end
