#!/usr/bin/env ruby
require 'digest'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

source, clang = ARGV
abort 'usage: spl-operand-fix-test.rb ORIGINAL_SPL_H CLANG' unless ARGV.size == 2
helper = File.join(__dir__, 'spl-operand-fix.rb')
original = File.binread(source)
digest = Digest::SHA256.hexdigest(original)
old = '"Jdm" ((x)*256+0x2000)'
fixed = '"Jdm" ((short)((x)*256+0x2000))'
def check(condition, message)
  raise message unless condition
end

Dir.mktmpdir('next-spl-operand-') do |root|
  output = File.join(root, 'spl.h')
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper, source, output)
  check(status.success?, "repair failed: #{stdout}#{stderr}")
  corrected = File.binread(output)
  check(corrected == original.sub(old, fixed) && corrected != original,
        'repair must change only the SPLU_MACRO input width')
  check(Digest::SHA256.file(source).hexdigest == digest, 'archive was modified')
  receipt = JSON.parse(File.read(output + '.receipt.json'))
  check(receipt.dig('original', 'sha256') == digest, 'wrong original receipt hash')
  check(receipt.dig('corrected', 'sha256') == Digest::SHA256.hexdigest(corrected),
        'wrong corrected receipt hash')

  # Use the actual macro and a runtime input, forcing the O0 memory alternative.
  macro = corrected[/^#define SPLU_MACRO\(x\).*?^\}\)/m]
  check(macro, 'missing corrected C macro')
  probe = File.join(root, 'probe.c')
  File.write(probe, macro + "\nvoid probe(int x) { SPLU_MACRO(x); }\n")
  ir, errors, status = Open3.capture3(clang, '--target=m68k-next-nextstep',
    '-mcpu=M68040', '-O0', '-S', '-emit-llvm', probe, '-o', '-')
  check(status.success?, "macro compilation failed: #{errors}")
  sr_write = ir.lines.find { |line| line.include?('movw') && line.include?('$1,sr') }
  check(sr_write && sr_write.match?(/, i16 [%\w]+\)/),
        "SR memory input must be a 16-bit operand: #{sr_write || ir}")

  changed = File.join(root, 'changed.h')
  File.binwrite(changed, original + "\n")
  _, _, status = Open3.capture3(RbConfig.ruby, helper, changed, output)
  check(!status.success?, 'repair accepted source drift')
  [source, File.join(root, 'alias.h')].each do |destination|
    File.symlink(source, destination) unless destination == source
    _, _, status = Open3.capture3(RbConfig.ruby, helper, source, destination)
    check(!status.success?, 'repair accepted archive alias')
  end
  check(Digest::SHA256.file(source).hexdigest == digest, 'archive changed after rejection')
end
puts 'SPL operand repair and target-width checks passed'
