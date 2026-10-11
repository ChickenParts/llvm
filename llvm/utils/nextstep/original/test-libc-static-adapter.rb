#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'

EXPECTED_OUTPUTS = {
  'ANSI_TEST.c' => 'b593d7415d3eeceb11d9a5c46d3dccc74341e4515927ed7ba006a8759e46c50d',
  'compat-sys5/strtok.c' => '1baf7b6cba3e063159599bcfb1712ad870df768220ae685ef6c07f8e311057d1',
  'net/getnetent.c' => '5e279128b5256032ec1a399e9c438078c57a25d2158c707b08e0255b52c80883',
  'net/ruserpass.c' => '8dfb90dc08bbeb0d97b46e34b7631e306bb208f0e23bdffb2cc494d198c785d1',
  'rpc/get_myaddress.c' => 'a8dfb470f64ea0dc75d66dfe10d34a212dbc271c680ea10767de9e0d8acf05f4',
  'rpc/mcast_args.c' => '88e1d55b9f800b9ab6488f1c1f2335b1fd398f685996ba00fd4f8d1c3fbd8acf',
  'rpc/svc_simple.c' => '760077c7a57e3f420a0d37e9f014031f68f895d2ecf9665b8b596da1db1f0299',
  'yp/yp_bind.c' => 'dcde8b5c72c7974d3cebb97cd66c80a528fd9e5524033faa65e95d2814736532',
  'yp/yp_master.c' => '63b25bb835f5df46650482b425615cea4ed5402aa836873e57c0e1eb567b52d4',
  'gnu/fixdfsi.c' => '9e95a707b6f87d621b7980b8cdf75e770148e5dd317cdcdb56f9400b1b3e0d3c',
  'gnu/fixunsdfsi.c' => 'b360983efa8c7a92d5fa465222c4e71c73b923074c1d3ce1cc79d8ba1942603c',
  'next/gen/gmon.c' => '14ce4c19d16765c63885acc4394215ebfb785c0aa120e87ba9b2812a83a5d51a'
}.freeze

EXPECTED_NEXT_GEN_LIBC_HEADER_OUTPUT =
  '3446cf60696128961f67460ad5b39846d22f95dc131b9321f4b8f42b4e165715'

options = {}
OptionParser.new do |parser|
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
  parser.on('--public-include-dir PATH') { |value| options[:public_include_dir] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
end.parse!

abort 'usage: test-libc-static-adapter.rb --helper PATH --libc-root PATH --public-include-dir PATH --output-dir PATH' unless
  options.values_at(:helper, :libc_root, :public_include_dir, :output_dir).all?

stdout, stderr, status = Open3.capture3(RbConfig.ruby, options[:helper], '--self-test')
abort "adapter self-test failed: #{stdout}#{stderr}" unless status.success?

manifest_path = File.join(options[:output_dir], 'inputs.json')
abort "missing staged-input manifest: #{manifest_path}" unless File.file?(manifest_path)
manifest = JSON.parse(File.read(manifest_path))
sources = manifest.fetch('sources')
abort "expected twelve pinned source units, found #{sources.length}" unless sources.length == 12
abort 'independent output pins do not cover exactly the staged sources' unless
  EXPECTED_OUTPUTS.keys.sort == sources.keys.sort
sources.each do |relative, record|
  input_path = File.join(options[:libc_root], relative)
  output_path = File.join(options[:output_dir], relative)
  abort "missing staged source #{relative}" unless File.file?(input_path) && File.file?(output_path)
  input_sha = Digest::SHA256.file(input_path).hexdigest
  output_sha = Digest::SHA256.file(output_path).hexdigest
  abort "staged-source input hash mismatch for #{relative}" unless input_sha == record.fetch('input_sha256')
  abort "staged-source output hash mismatch for #{relative}" unless output_sha == record.fetch('output_sha256')
  abort "staged-source output differs from independent pinned adapter for #{relative}" unless
    output_sha == EXPECTED_OUTPUTS.fetch(relative)
  abort "adapter did not change #{relative}" if input_sha == output_sha
end

expected_aliases = {
  'sys/time_stamp.h' => 'mach/time_stamp.h',
  'machine/vm_types.h' => 'mach/machine/vm_types.h',
  'machine/boolean.h' => 'mach/machine/boolean.h',
  'machine/kern_return.h' => 'mach/machine/kern_return.h',
  'sys/machine.h' => 'mach/machine.h',
  'vm/vm_prot.h' => 'mach/vm_prot.h',
  'machine/thread_status.h' => 'mach/machine/thread_status.h',
  'nextdev/disk.h' => 'bsd/dev/disk.h',
  'kern/mach_types.h' => 'mach/mach_types.h',
  'kern/mach_interface.h' => 'mach/mach_interface.h'
}
aliases = manifest.fetch('shims')
abort "expected ten SDK header aliases, found #{aliases.length}" unless aliases.length == 10
expected_aliases.each do |relative, sdk_include|
  shim = File.join(options[:output_dir], relative)
  expected_content = "#include <#{sdk_include}>\n"
  abort "SDK header alias changed: #{relative}" unless File.binread(shim) == expected_content
end

original_header = File.join(options[:public_include_dir], 'libc.h')
header_path = File.join(options[:output_dir], 'next-gen-headers/libc.h')
header_record = manifest.fetch('headers').fetch('usr.include/libc.h')
abort 'next/gen libc.h input hash mismatch' unless
  Digest::SHA256.file(original_header).hexdigest == header_record.fetch('input_sha256')
abort 'next/gen libc.h output path changed' unless
  header_record.fetch('output_path') == 'next-gen-headers/libc.h'
abort 'next/gen libc.h output changed' unless
  Digest::SHA256.file(header_path).hexdigest == EXPECTED_NEXT_GEN_LIBC_HEADER_OUTPUT &&
  header_record.fetch('output_sha256') == EXPECTED_NEXT_GEN_LIBC_HEADER_OUTPUT
abort 'next/gen libc.h kept the conflicting volatile abort declaration' if
  File.read(header_path).include?('extern volatile void abort(void);')
puts 'libc static adapter checks passed: 12 pinned sources, 10 SDK header aliases, next/gen libc.h'
