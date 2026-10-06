require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require_relative '../lib/prepare-rom-asm'

class ROMAssemblyTest < Minitest::Test
  def test_sun_comments_preserve_quoted_data_and_instruction_operands
    assert_equal ".asciz \"a|b\"\nmovl d0,d1 \n", NextROMAssembly.strip_sun_comments(
      ".asciz \"a|b\"\nmovl d0,d1 | historical comment\n")
  end

  def test_pinned_original_rom_libc_compiles_without_missing_instructions
    root = ENV.fetch('NEXT_ROM_ROOT')
    mach = ENV.fetch('NEXT_MACH_ROOT')
    clang = ENV.fetch('NEXT_CLANG')
    tools = ENV.fetch('NEXT_TOOLCHAIN_ROOT')
    source = File.join(root, 'subr/libc.s')
    assert_equal NextROMAssembly::SOURCE_SHA256, Digest::SHA256.file(source).hexdigest
    temporary = ENV.fetch('NEXT_ROM_ASM_TEST_TMPDIR')
    FileUtils.mkdir_p(temporary)
    Dir.mktmpdir('rom-libc-', temporary) do |dir|
      preprocessed, diagnostic, status = Open3.capture3(clang, '--target=m68k-next-nextstep',
        '-mcpu=M68040', '-DMC68040', '-DASSEMBLER', "-I#{mach}",
        '-x', 'assembler-with-cpp', '-E', source)
      assert status.success?, diagnostic
      result = NextROMAssembly.translate(preprocessed)
      assert_equal 245, result.fetch(:instructions).values.sum
      assert_equal NextROMAssembly::GLOBALS, result.fetch(:globals)
      assert_raises(ArgumentError) { NextROMAssembly.translate(preprocessed.sub(/\bnegl\b/, 'clrl')) }
      assert_raises(NextStandaloneAssembly::UnsupportedSyntax) do
        NextROMAssembly.translate(preprocessed.sub(/\.globl\s+_abs/, '.globl _unexpected'))
      end
      assembly = File.join(dir, 'libc.s')
      object = File.join(dir, 'libc.o')
      File.write(assembly, result.fetch(:translated))
      diagnostic, status = Open3.capture2e(clang, '--target=m68k-next-nextstep',
        '-mcpu=M68040', '-x', 'assembler', '-c', assembly, '-o', object)
      assert status.success?, diagnostic
      symbols, status = Open3.capture2e(File.join(tools, 'bin/llvm-nm'),
        '--extern-only', '--defined-only', '--format=posix', object)
      assert status.success?, symbols
      assert_equal NextROMAssembly::GLOBALS, symbols.lines.map { |line| line.split.first }.sort
      undefined, status = Open3.capture2e(File.join(tools, 'bin/llvm-nm'), '--undefined-only', object)
      assert status.success?, undefined
      assert_empty undefined
    end
  end
end
