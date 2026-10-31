#!/usr/bin/env ruby
# Check emitted return/call conventions, not just memory-model build flags.
require 'open3'
require 'tmpdir'
require 'pathname'
CLANG, OBJDUMP = ARGV.shift(2)
abort 'usage: test-ia16-assembly-models.rb CLANG LLVM_OBJDUMP' unless CLANG && OBJDUMP
require 'minitest/autorun'

class IA16AssemblyModelsTest < Minitest::Test
  ROOT = Pathname(__dir__).parent / 'lib/builtins/ia16'

  def test_every_assembly_provider_uses_the_selected_code_abi
    Dir.mktmpdir('ia16-asm-models-', '/mnt/build/llvm') do |directory|
      %w[tiny small medium compact large].each do |model|
        far = %w[medium large].include?(model)
        ROOT.glob('*.S').each do |source|
          object = File.join(directory, "#{model}-#{source.basename}.o")
          output, error, status = Open3.capture3(CLANG, '--target=ia16-none-elf', '-march=8086',
                                                "-mmemory-model=#{model}", '-c', source.to_s, '-o', object)
          assert status.success?, "#{source}: #{output}#{error}"
          assembly, error, status = Open3.capture3(OBJDUMP, '--triple=ia16-none-elf', '-dr', object)
          assert status.success?, error
          if far
            assert_match(/\blretw\b/, assembly, "#{model} #{source.basename} must pop CS:IP")
            refute_match(/\bretw\b/, assembly, "#{model} #{source.basename} has a near return")
            if source.read.match?(/callw\s+__u(?:div|mod)/) || source.basename.to_s.match?(/\A(?:div|mod)(?:si|di)3\.S\z/)
              assert_match(/\blcallw\b/, assembly, "#{model} #{source.basename} needs a far helper call")
              assert_includes assembly, 'R_386_SEG16'
            end
          else
            assert_match(/\bretw\b/, assembly, "#{model} #{source.basename} must preserve its near return")
            refute_match(/\blretw\b/, assembly)
          end
          assert_match(/\bcld\b/, assembly, 'far memcpy must tolerate DF=1 at entry') if source.basename.to_s == 'far_memcpy.S'
          if source.basename.to_s == 'ashlsi3.S'
            assert_includes assembly, far ? '0x6(%bp), %ax' : '0x4(%bp), %ax'
            assert_includes assembly, far ? '0xa(%bp), %cx' : '0x8(%bp), %cx'
          end
        end
      end
    end
  end
end
