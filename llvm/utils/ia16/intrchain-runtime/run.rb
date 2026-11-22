#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'optparse'
require 'open3'
require 'shellwords'

ROOT = File.expand_path(__dir__)
SOURCE = File.join(ROOT, 'flags-stack-probe.c')
LINKER_SCRIPT = File.join(ROOT, 'runtime.ld')

options = {}
OptionParser.new do |parser|
	parser.banner = 'Usage: run.rb --clang PATH --ld PATH --builtins PATH --out DIR [DOS guest options]'
	%i[clang ld builtins out boot_image msdos_runner guest_out].each do |key|
		parser.on("--#{key.to_s.tr('_', '-')} PATH") { |value| options[key] = value }
	end
	parser.on('--ninja PATH', 'Ninja executable (default: ninja)') { |value| options[:ninja] = value }
end.parse!

%i[clang ld builtins out].each do |key|
	abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
end
guest_options = %i[boot_image msdos_runner guest_out]
if guest_options.any? { |key| options[key] }
	guest_options.each do |key|
		abort "--boot-image, --msdos-runner, and --guest-out must be supplied together" unless options[key]
	end
end

out = File.expand_path(options.fetch(:out))
FileUtils.mkdir_p(out)

ninja_path = ->(path) { path.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell_path = ->(path) { Shellwords.escape(path.to_s) }
resolve_tool = lambda do |tool|
	candidates = if tool.include?(File::SEPARATOR)
		[File.expand_path(tool)]
	else
		ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).map { |directory| File.join(directory, tool) }
	end
	resolved = candidates.find { |candidate| File.file?(candidate) && File.executable?(candidate) }
	abort "executable not found: #{tool}" unless resolved
	File.expand_path(resolved)
end
dependency_paths = lambda do |*paths|
	paths.flat_map do |path|
		expanded = File.expand_path(path)
		[expanded, File.realpath(expanded)]
	end.uniq.map { |path| ninja_path.call(path) }.join(' ')
end

# Preserve each tool's requested basename when invoking it. In particular,
# ld.lld is a symlink whose name selects the ELF linker driver in LLD.
clang = resolve_tool.call(options.fetch(:clang))
linker = resolve_tool.call(options.fetch(:ld))
builtins = File.expand_path(options.fetch(:builtins))
source = ninja_path.call(SOURCE)
script_path = File.expand_path(LINKER_SCRIPT)
script = shell_path.call(script_path)
archive = shell_path.call(builtins)
clang_dep = dependency_paths.call(clang)
linker_dep = dependency_paths.call(linker)
builtins_dep = dependency_paths.call(builtins)
script_dep = dependency_paths.call(script_path)

build_file = File.join(out, 'build.ninja')
File.write(build_file, <<~NINJA)
	clang = #{shell_path.call(clang)}
	ld = #{shell_path.call(linker)}
	source = #{source}

	rule compile
	  command = $clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=small -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Wall -Wextra -Werror -c $in -o $out
	  description = COMPILE $out

	rule link
	  command = $ld -m elf_ia16 --gc-sections -T #{script} --oformat=binary -o $out $in #{archive}
	  description = LINK $out

	build flags-stack-probe.o: compile $source | #{clang_dep}
	build ICFLAGS.COM: link flags-stack-probe.o | #{linker_dep} #{script_dep} #{builtins_dep}
	default ICFLAGS.COM

NINJA

ninja = options.fetch(:ninja, 'ninja')
command = [ninja, '-C', out, '-f', build_file, 'ICFLAGS.COM']
puts "$ #{Shellwords.join(command)}"
output, status = Open3.capture2e(*command)
print output
abort "Ninja failed with status #{status.exitstatus}" unless status.success?

unless options[:boot_image]
	puts "Built #{File.join(out, 'ICFLAGS.COM')}"
	exit 0
end

guest_out = File.expand_path(options.fetch(:guest_out))
abort "guest output already exists: #{guest_out}" if File.exist?(guest_out) || File.symlink?(guest_out)
guest_command = [
	'ruby', File.expand_path(options.fetch(:msdos_runner)), '--name', 'ICFLAGS',
	'--boot-image', File.expand_path(options.fetch(:boot_image)),
	'--program', File.join(out, 'ICFLAGS.COM'), '--out', guest_out,
	'--autoexec', 'ICFLAGS', '--source', SOURCE
]
puts "$ #{Shellwords.join(guest_command)}"
abort 'MS-DOS guest runner failed' unless system(*guest_command)

serial_log = File.join(guest_out, 'serial.log')
abort "missing serial log: #{serial_log}" unless File.file?(serial_log)
transcript = File.read(serial_log)
abort 'ICFLAGS_BEGIN marker missing from guest output' unless transcript.include?('ICFLAGS_BEGIN')
abort 'ICFLAGS_DONE marker missing from guest output' unless transcript.include?('ICFLAGS_DONE')
records = transcript.lines.filter_map do |line|
	match = line.match(/^PAD ([0-9A-F]{4}) SP ([0-9A-F]{4}) FLAGS ([0-9A-F]{4})\r?$/)
	{pad_bytes: match[1].to_i(16), sp: match[2], flags: match[3]} if match
end
expected_pads = [2, 4, 8, 16, 32, 64, 128, 256]
abort "expected #{expected_pads.length} PAD records, found #{records.length}" unless records.length == expected_pads.length
abort "unexpected padding sequence: #{records.map { |record| record[:pad_bytes] }.inspect}" unless
	  records.map { |record| record[:pad_bytes] } == expected_pads
abort 'stack samples did not change with the padding size' unless records.map { |record| record[:sp] }.uniq.length > 1

puts JSON.pretty_generate(
	name: 'IA16 intrchain DOS FLAGS stack-layout diagnostic',
	flags_are_asserted: false,
	results: records,
	unique_returned_flags: records.map { |record| record[:flags] }.uniq
)
