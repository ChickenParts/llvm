#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'optparse'
require 'open3'
require 'shellwords'

ROOT = File.expand_path(__dir__)
SOURCE = File.join(ROOT, 'flags-layout-control.asm')

options = {nasm: 'nasm', ninja: 'ninja'}
OptionParser.new do |parser|
	parser.banner = 'Usage: run-raw.rb --out DIR [DOS guest options]'
	%i[out boot_image msdos_runner guest_out nasm ninja].each do |key|
		parser.on("--#{key.to_s.tr('_', '-')} PATH") { |value| options[key] = value }
	end
end.parse!
abort 'missing --out' unless options[:out]

guest_options = %i[boot_image msdos_runner guest_out]
if guest_options.any? { |key| options[key] }
	guest_options.each do |key|
		abort '--boot-image, --msdos-runner, and --guest-out must be supplied together' unless options[key]
	end
end

out = File.expand_path(options.fetch(:out))
FileUtils.mkdir_p(out)
escape_ninja = ->(path) { path.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
escape_shell = ->(path) { Shellwords.escape(path.to_s) }
nasm = options.fetch(:nasm)
source = escape_ninja.call(File.realpath(SOURCE))
nasm_binary = if nasm.include?(File::SEPARATOR)
	File.realpath(nasm)
else
	ENV.fetch('PATH', '').split(File::PATH_SEPARATOR)
	   .map { |directory| File.join(directory, nasm) }
	   .find { |path| File.file?(path) && File.executable?(path) }
end
abort "NASM executable not found: #{nasm}" unless nasm_binary
nasm_binary = File.realpath(nasm_binary)
nasm_dep = escape_ninja.call(nasm_binary)

build_file = File.join(out, 'build.ninja')
File.write(build_file, <<~NINJA)
	nasm = #{escape_shell.call(nasm_binary)}
	source = #{source}

	rule assemble
	  command = $nasm -f bin -o $out $in
	  description = NASM $out

	build ICRAW.COM: assemble $source | #{nasm_dep}
	default ICRAW.COM

NINJA

build_command = [options.fetch(:ninja), '-C', out, '-f', build_file, 'ICRAW.COM']
puts "$ #{Shellwords.join(build_command)}"
output, status = Open3.capture2e(*build_command)
print output
abort "Ninja failed with status #{status.exitstatus}" unless status.success?
exit 0 unless options[:boot_image]

guest_out = File.expand_path(options.fetch(:guest_out))
abort "guest output already exists: #{guest_out}" if File.exist?(guest_out) || File.symlink?(guest_out)
guest_command = [
	'ruby', File.expand_path(options.fetch(:msdos_runner)), '--name', 'ICRAW',
	'--boot-image', File.expand_path(options.fetch(:boot_image)),
	'--program', File.join(out, 'ICRAW.COM'), '--out', guest_out,
	'--autoexec', 'ICRAW', '--source', SOURCE
]
puts "$ #{Shellwords.join(guest_command)}"
abort 'MS-DOS guest runner failed' unless system(*guest_command)

serial_log = File.join(guest_out, 'serial.log')
abort "missing serial log: #{serial_log}" unless File.file?(serial_log)
transcript = File.read(serial_log)
abort 'ICRAW_BEGIN marker missing from guest output' unless transcript.include?('ICRAW_BEGIN')
abort 'ICRAW_DONE marker missing from guest output' unless transcript.include?('ICRAW_DONE')
results = transcript.lines.filter_map do |line|
	match = line.match(/^SP ([0-9A-F]{4}) FLAGS ([0-9A-F]{4})\r?$/)
	{handler_entry_sp: match[1], flags_mask_08d5: match[2]} if match
end
expected_sp = %w[FFD2 FFD4 FFD6 FFDA FFCE FFCC FFC8 FFC0 FFB0 FF90 FF50 FED0]
actual_sp = results.map { |result| result[:handler_entry_sp] }
abort "unexpected SP sequence: #{actual_sp.inspect}" unless actual_sp == expected_sp

puts JSON.pretty_generate(
	name: 'IA16 raw interrupt-chain FLAGS control',
	compiler_lowering_used: false,
	results: results,
	unique_returned_flags: results.map { |result| result[:flags_mask_08d5] }.uniq
)
