#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'json'

source, output = ARGV
abort 'usage: spl-operand-fix.rb ORIGINAL_SPL_H OUTPUT' unless ARGV.size == 2
source = File.realpath(source)
output = File.expand_path(output)
receipt = output + '.receipt.json'
[output, receipt].each do |destination|
  abort 'output must not be a symlink' if File.symlink?(destination)
  abort 'output must not replace the archive' if destination == source ||
    (File.exist?(destination) && File.identical?(destination, source))
end
abort 'output and receipt must be distinct' if File.exist?(output) &&
  File.exist?(receipt) && File.identical?(output, receipt)
original = File.binread(source)
digest = Digest::SHA256.hexdigest(original)
abort 'unexpected original spl.h' unless digest ==
  'eb52e89cee5c7905af1c2eca8a45b9f2af57849b5386b5dc1ae6821cc0bdda28'
old = '"Jdm" ((x)*256+0x2000)'
fixed = '"Jdm" ((short)((x)*256+0x2000))'
abort 'expected one SPLU_MACRO input' unless original.scan(old).one?
corrected = original.sub(old, fixed)
FileUtils.mkdir_p(File.dirname(output))
File.binwrite(output, corrected)
File.write(receipt, JSON.pretty_generate({
  issue: 'https://github.com/ChickenParts/llvm/issues/272',
  change: 'Narrow SPLU_MACRO SR input to its word-sized instruction operand',
  original: {path: source, sha256: digest},
  corrected: {path: output, sha256: Digest::SHA256.hexdigest(corrected)}
}) + "\n")
