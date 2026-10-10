#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'

options = {}
OptionParser.new do |parser|
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
end.parse!

abort 'usage: test-libc-static-adapter.rb --helper PATH --libc-root PATH --output-dir PATH' unless
  options.values_at(:helper, :libc_root, :output_dir).all?

stdout, stderr, status = Open3.capture3(RbConfig.ruby, options[:helper], '--self-test')
abort "adapter self-test failed: #{stdout}#{stderr}" unless status.success?

manifest_path = File.join(options[:output_dir], 'inputs.json')
abort "missing staged-input manifest: #{manifest_path}" unless File.file?(manifest_path)
manifest = JSON.parse(File.read(manifest_path))
sources = manifest.fetch('sources')
abort "expected ten pinned source units, found #{sources.length}" unless sources.length == 10
sources.each do |relative, record|
  input_path = File.join(options[:libc_root], relative)
  output_path = File.join(options[:output_dir], relative)
  abort "missing staged source #{relative}" unless File.file?(input_path) && File.file?(output_path)
  input_sha = Digest::SHA256.file(input_path).hexdigest
  output_sha = Digest::SHA256.file(output_path).hexdigest
  abort "staged-source input hash mismatch for #{relative}" unless input_sha == record.fetch('input_sha256')
  abort "staged-source output hash mismatch for #{relative}" unless output_sha == record.fetch('output_sha256')
  abort "adapter did not change #{relative}" if input_sha == output_sha
end

expected_aliases = {
  'sys/time_stamp.h' => 'mach/time_stamp.h',
  'machine/vm_types.h' => 'mach/machine/vm_types.h',
  'machine/boolean.h' => 'mach/machine/boolean.h',
  'machine/kern_return.h' => 'mach/machine/kern_return.h'
}
aliases = manifest.fetch('shims')
abort "expected four SDK header aliases, found #{aliases.length}" unless aliases.length == 4
expected_aliases.each do |relative, sdk_include|
  shim = File.join(options[:output_dir], relative)
  expected_content = "#include <#{sdk_include}>\n"
  abort "SDK header alias changed: #{relative}" unless File.binread(shim) == expected_content
end
puts 'libc static adapter checks passed: 10 pinned sources, 4 SDK header aliases'
