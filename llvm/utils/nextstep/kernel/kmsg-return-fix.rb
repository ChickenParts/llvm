#!/usr/bin/env ruby
# The single original-source correction authorized by Bryce for issue #212.
require 'digest'
require 'fileutils'
require 'json'

source, output = ARGV
abort 'usage: kmsg-return-fix.rb ORIGINAL_IPC_BASICS OUTPUT' unless output && ARGV.size == 2
source = File.realpath(source)
output = File.expand_path(output)
abort 'output must not replace the archive' if output == source ||
  (File.exist?(output) && File.identical?(output, source))
original = File.binread(source)
original_hash = Digest::SHA256.hexdigest(original)
abort 'unexpected original ipc_basics.c' unless original_hash ==
  'd8825fc0121f4e9b1fb275efb385e3e83645929a40da00db776ca08bb331606a'
before = "\tkmsg->kernel_message = FALSE;\n\tipc_event(current);\n}"
after = "\tkmsg->kernel_message = FALSE;\n\tipc_event(current);\n\treturn kmsg;\n}"
abort 'expected one allocator return site' unless original.scan(before).size == 1
corrected = original.sub(before, after)
FileUtils.mkdir_p(File.dirname(output))
File.binwrite(output, corrected)
File.write(output + '.receipt.json', JSON.pretty_generate({
  issue: 'https://github.com/ChickenParts/llvm/issues/212',
  authorization: 'Bryce explicitly approved this one-line source correction on 2026-10-20',
  change: 'Return the initialized kmsg from kern_msg_allocate; no other source changes',
  original: {path: source, sha256: original_hash},
  corrected: {path: output, sha256: Digest::SHA256.hexdigest(corrected)}
}) + "\n")
