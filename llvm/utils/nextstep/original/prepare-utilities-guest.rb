#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage a bounded utility fixture bundle without running target executables.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.on('--binary-dir DIR') { |value| options[:binary_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
end.parse!
abort 'Specify --binary-dir and --output-dir' unless options.keys.sort == %i[binary_dir output_dir]

binaries = File.realpath(options[:binary_dir])
output = File.expand_path(options[:output_dir])
abort 'Output must be under /mnt/build/llvm/' unless output.start_with?('/mnt/build/llvm/')
abort 'Output overlaps executable inputs' if output == binaries || output.start_with?(binaries + '/') || binaries.start_with?(output + '/')
cursor = '/'
output.split('/').reject(&:empty?).each do |part|
  cursor = File.join(cursor, part)
  abort "Symlink in output path: #{cursor}" if File.symlink?(cursor)
end
names = %w[echo wc diff diffh sort cat head tee uniq dc compress tbl].freeze
inputs = names.to_h do |name|
  path = File.join(binaries, name)
  abort "Missing regular target binary: #{path}" unless File.file?(path) && !File.symlink?(path)
  [name, path]
end
FileUtils.mkdir_p(output)
inputs.each do |name, path|
  destination = File.join(output, name)
  abort "Symlink destination: #{destination}" if File.symlink?(destination)
  FileUtils.cp(path, destination)
end
generated = {
  'payload' => (0..255).to_a.pack('C*') * 48,
  'table' => ".TS\nl.\nhello\n.TE\n",
  'accept.sh' => File.binread(File.join(__dir__, 'test-utilities-guest.sh'))
}
generated.each do |name, contents|
  path = File.join(output, name)
  abort "Symlink destination: #{path}" if File.symlink?(path)
  File.binwrite(path, contents)
end
receipt = {
  'scope' => 'Twelve bounded original-utility guest checks; no execution by staging',
  'guest_command' => '/bin/sh accept.sh /path/to/bundle',
  'expected_output' => 'LLVM-NEXTSTEP-UTILITIES-SMOKE pass=12 fail=0',
  'expected_exit_status' => 0,
  'files' => (names + generated.keys).to_h do |name|
    path = File.join(output, name)
    [name, { 'bytes' => File.size(path), 'sha256' => Digest::SHA256.file(path).hexdigest }]
  end
}
receipt_path = File.join(output, 'inputs.json')
abort "Symlink destination: #{receipt_path}" if File.symlink?(receipt_path)
File.binwrite(receipt_path, JSON.pretty_generate(receipt) + "\n")
puts "LLVM-NEXTSTEP-UTILITY-GUEST-BUNDLE-PASS units=#{names.length}"
