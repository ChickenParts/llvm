#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'fileutils'
def reject_symlink_components(path)
  cursor = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    cursor = File.join(cursor, part)
    abort "refusing symlink: #{cursor}" if File.symlink?(cursor)
  end
end
output, source, lex, yacc, tar, extraction_receipt, *recipe_inputs = ARGV
abort 'expected output, source, lex, yacc, guest tar, receipt, and recipe inputs' if recipe_inputs.empty?
reject_symlink_components(output)
[output, output + '.provenance.json', output + '.provenance.json.sha256'].each do |path|
  reject_symlink_components(path)
  abort "unsafe generated stage entry: #{path}" if File.exist?(path) && !File.file?(path)
end
expected = {
  'lexer.c' => '05bd6c710d45f3f356df6ceb5cca999dcc7e41d33034250a379bf21100f31bed',
  'pswparser.c' => '6ce6b7ccbe06513de2af25253c161a8608d400c5b992d25e585fd8b679123cd7',
  'pswparser.h' => 'ddf353a61916e134c699ef389b13fad8ffaeee33c9dccc002ce298dc922d4772'
}
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
abort 'unexpected guest output' unless expected[File.basename(source)] == hash.call(source)
abort 'lex differs from guest executable' unless hash.call(lex) == 'b0186fe260cfc5e8a494475e79f9d823ab36a35c81d064761bcaf448bf602d34'
abort 'yacc differs from guest executable' unless hash.call(yacc) == '0262847ed64929aeb0b73a8c5f971840ffa43bde6830e26dccc75f98299a7cd0'
abort 'guest results tar changed' unless hash.call(tar) == '2f1f80a6c64ef7d986fea61549786c954c07330ce3a3f2f8879544d3fb5153ac'
abort 'guest extraction receipt changed' unless hash.call(extraction_receipt) == '76eb5d04d43794d20d8f80ffb04a9c767fc72751b260075786b7243b130975ee'
paths = [source, lex, yacc, tar, extraction_receipt, *recipe_inputs].map { |p| File.realpath(p) }
inputs = paths.to_h { |p| [p, hash.call(p)] }
dir = File.dirname(output)
FileUtils.mkdir_p(dir)
FileUtils.cp(source, output)
abort 'input changed while staging' unless inputs.all? { |path, h| hash.call(path) == h }
File.write(output + '.provenance.json', JSON.pretty_generate('inputs' => inputs, 'output_sha256' => hash.call(output)) + "\n")
abort 'stage receipt failed' unless system('ruby', File.join(__dir__, 'check-appkit-receipts.rb'), '--seal', output)
