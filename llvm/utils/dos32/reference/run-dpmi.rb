#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: run-dpmi.rb --clang PATH --lld PATH --sdk-root DIR --go32-stub PATH --boot-image PATH --cwsdpmi PATH --guest-runner PATH --out DIR'
  parser.on('--clang PATH', 'Clang C driver') { |path| options[:clang] = path }
  parser.on('--lld PATH', 'LLD executable selected by the Clang driver') { |path| options[:lld] = path }
  parser.on('--sdk-root DIR', 'Pinned DJGPP SDK prefix (files only; no GCC invocation)') { |path| options[:sdk] = path }
  parser.on('--go32-stub PATH', 'Pinned licensee-provided GO32 MZ stub') { |path| options[:stub] = path }
  parser.on('--boot-image PATH', 'Pinned MS-DOS 6.22 boot image') { |path| options[:boot] = path }
  parser.on('--cwsdpmi PATH', 'Pinned CWSDPMI r5 executable') { |path| options[:dpmi] = path }
  parser.on('--guest-runner PATH', 'Pinned ChickenDOS headless guest runner') { |path| options[:runner] = path }
  parser.on('--out DIR', 'New private Ninja and guest output directory') { |path| options[:out] = path }
end.parse!
required = %i[boot clang dpmi lld out runner sdk stub]
unless options.keys.sort == required
  abort OptionParser.new { |parser| parser.banner = 'Usage: run-dpmi.rb --clang PATH --lld PATH --sdk-root DIR --go32-stub PATH --boot-image PATH --cwsdpmi PATH --guest-runner PATH --out DIR' }.to_s
end

PINNED = {
  'boot_image' => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  'cwsdpmi' => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  'go32_stub' => 'b46dbc559e37fdb5f6d6e8584bbda12e5318d9070d990454fe417a261f0fffe3',
  'guest_runner' => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6',
  'crt0.o' => 'ee1b0b2cf7b2645708ce35bff4c4c18322aa7e29f89eed5769c4a138cf4acfae',
  'libc.a' => 'f59d5106cc668a67c3334c33be2c273df7c69dce93e4e53ef8a52c07a9fbda78',
  'libgcc.a' => '5f1dda1ff9d5864d3c1586ce887d03ac45ef3e7f65e239b906814eb215dc0478'
}.freeze

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

paths = options.to_h do |key, path|
  canonical = %i[lld out].include?(key) ? File.expand_path(path) : File.realpath(path)
  [key, canonical]
end
paths.each do |key, path|
  next if key == :out

  abort "Missing #{key}: #{path}" unless File.file?(path) || key == :sdk && File.directory?(path)
end
%i[clang lld].each do |key|
  abort "Not executable: #{paths.fetch(key)}" unless File.executable?(paths.fetch(key))
end
abort "Missing guest runner: #{paths.fetch(:runner)}" unless File.file?(paths.fetch(:runner))

inputs = {
  'boot_image' => paths.fetch(:boot),
  'cwsdpmi' => paths.fetch(:dpmi),
  'go32_stub' => paths.fetch(:stub),
  'guest_runner' => paths.fetch(:runner)
}
inputs.each do |name, path|
  actual = sha256(path)
  abort "Unexpected #{name} SHA-256: #{actual}" unless PINNED.fetch(name) == actual
end

sdk_root = paths.fetch(:sdk)
sdk_target = File.join(sdk_root, 'i586-pc-msdosdjgpp/lib')
sdk_gcc = File.join(sdk_root, 'lib/gcc/i586-pc-msdosdjgpp/12.2.0')
archive_sources = {
  'crt0.o' => File.join(sdk_target, 'crt0.o'),
  'libc.a' => File.join(sdk_target, 'libc.a'),
  'libgcc.a' => File.join(sdk_gcc, 'libgcc.a')
}
archive_sources.each do |name, path|
  actual = sha256(path)
  abort "Unexpected #{name} SHA-256: #{actual}" unless PINNED.fetch(name) == actual
end

repo_root = File.expand_path('../../../../', __dir__)
output = paths.fetch(:out)
abort "Output must be outside the source tree: #{output}" if
  output == repo_root || output.start_with?(repo_root + File::SEPARATOR)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)

source = File.expand_path('dpmi.c', __dir__)
trigger_source = File.expand_path('dpmi-trigger.S', __dir__)
transfer_data = [0x00, 0x44, 0x50, 0x4d, 0x49, 0x1a, 0x80, 0xff, 0x0d, 0x0a, 0x7f].pack('C*')
transfer_path = File.join(output, 'DPMI.DAT')
File.binwrite(transfer_path, transfer_data)
sdk_include = File.join(sdk_root, 'i586-pc-msdosdjgpp/sys-include')
staged_archives = archive_sources.to_h do |name, source_path|
  destination = File.join(output, name)
  FileUtils.cp(source_path, destination)
  [name, destination]
end
clang = paths.fetch(:clang)
lld = paths.fetch(:lld)
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell_path = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
substitutions = {
  'CLANG' => shell_path.call(clang),
  'CLANG_DEP' => ninja_path.call(clang),
  'LLD' => shell_path.call(lld),
  'LLD_DEP' => ninja_path.call(lld),
  'SDK_ROOT' => shell_path.call(sdk_root),
  'SDK_INCLUDE' => shell_path.call(sdk_include),
  'SDK_INCLUDE_DEP' => ninja_path.call(sdk_include),
  'GO32_STUB' => shell_path.call(paths.fetch(:stub)),
  'GO32_STUB_DEP' => ninja_path.call(paths.fetch(:stub)),
  'SOURCE' => ninja_path.call(source),
  'TRIGGER_SOURCE' => ninja_path.call(trigger_source),
  'CRT0' => shell_path.call(staged_archives.fetch('crt0.o')),
  'CRT0_DEP' => ninja_path.call(staged_archives.fetch('crt0.o')),
  'LIBC' => shell_path.call(staged_archives.fetch('libc.a')),
  'LIBC_DEP' => ninja_path.call(staged_archives.fetch('libc.a')),
  'LIBGCC' => shell_path.call(staged_archives.fetch('libgcc.a')),
  'LIBGCC_DEP' => ninja_path.call(staged_archives.fetch('libgcc.a'))
}
template = File.read(File.join(__dir__, 'dpmi.ninja.in'))
graph = template.gsub(/@([A-Z0-9_]+)@/) { substitutions.fetch(Regexp.last_match(1)) }
File.write(File.join(output, 'build.ninja'), graph)

version, status = Open3.capture2e(clang, '--version')
abort version unless status.success?
lld_version, status = Open3.capture2e(lld, '--version')
abort lld_version unless status.success?
abort 'Ninja build failed: DPMI.EXE' unless system('ninja', '-C', output, 'DPMI.EXE')

guest = File.join(output, 'guest')
autoexec = 'SET TMP=A:\nSET TEMP=A:\nDPMI'
abort 'DOS guest failed' unless system(
  'ruby', paths.fetch(:runner), '--name', 'DOS32DPMI', '--boot-image', paths.fetch(:boot),
  '--program', File.join(output, 'DPMI.EXE'), '--memory', '128', '--cpu', '486',
  '--stage', "#{paths.fetch(:dpmi)}=CWSDPMI.EXE", '--stage', "#{transfer_path}=DPMI.DAT",
  '--source', source, '--source', trigger_source, '--out', guest, '--autoexec', autoexec
)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
expected_autoexec = "@ECHO OFF\r\nSET TMP=A:\r\nSET TEMP=A:\r\nDPMI\r\n"
abort "Incomplete DOS guest result: #{result_path}" unless result.fetch('finished') &&
                                                         result.fetch('failure_lines').empty? &&
                                                         result.fetch('qemu_exit_status') == 0 &&
                                                         result.fetch('boot_image_unchanged') &&
                                                         result.fetch('memory_mb') == 128 &&
                                                         result.fetch('cpu') == '486' &&
                                                         result.fetch('autoexec_bat') == expected_autoexec

serial = File.binread(File.join(guest, 'serial.log'))
markers = serial.gsub("\r\n", "\n").lines.map(&:chomp).grep(/\ADOS32DPMI_/)
version_marker = 'DOS32DPMI_VERSION 0.90'
reject_error_marker = markers[4]
expected = ['DOS32DPMI_BEGIN', version_marker, 'DOS32DPMI_DESCRIPTOR_ALLOC_OK',
            'DOS32DPMI_DESCRIPTOR_FREE_OK', reject_error_marker, *%w[
  DOS32DPMI_DESCRIPTOR_REJECT_OK DOS32DPMI_DESCRIPTOR_OK
  DOS32DPMI_MEMORY_API_0501
  DOS32DPMI_MEMORY_ALLOC_OK DOS32DPMI_MEMORY_LOCK_OK
  DOS32DPMI_MEMORY_MAP_ALLOC_OK DOS32DPMI_MEMORY_MAP_OK DOS32DPMI_MEMORY_USE_OK
  DOS32DPMI_MEMORY_UNLOCK_OK DOS32DPMI_MEMORY_MAP_FREE_OK DOS32DPMI_MEMORY_FREE_OK
  DOS32DPMI_MEMORY_OK DOS32DPMI_TRANSFER_OK
  DOS32DPMI_PM_INTERRUPT_SAVE_OK DOS32DPMI_PM_INTERRUPT_INSTALL_OK
  DOS32DPMI_PM_INTERRUPT_DELIVER_OK DOS32DPMI_PM_INTERRUPT_RESTORE_OK
  DOS32DPMI_PM_INTERRUPT_OK
  DOS32DPMI_PROCESSOR_EXCEPTION_SAVE_OK DOS32DPMI_PROCESSOR_EXCEPTION_INSTALL_OK
  DOS32DPMI_PROCESSOR_EXCEPTION_DELIVER_OK DOS32DPMI_PROCESSOR_EXCEPTION_RESTORE_OK
  DOS32DPMI_PROCESSOR_EXCEPTION_OK DOS32DPMI_CALLBACK_OK DOS32DPMI_DONE
]]
unless reject_error_marker&.match?(/\ADOS32DPMI_DESCRIPTOR_REJECT_ERROR 0x[0-9a-f]{4}\z/) &&
       markers == expected
  abort "Unexpected DPMI event order: #{markers.inspect}"
end

reject_error = reject_error_marker.split.last.delete_prefix('0x').to_i(16)

tool_inputs = %i[clang lld].to_h do |key|
  path = paths.fetch(key)
  [key, {path: path, sha256: sha256(path)}]
end
fixed_inputs = inputs.transform_values { |path| {path: path, sha256: sha256(path)} }
fixed_inputs['sdk_archives'] = archive_sources.to_h do |name, path|
  [name, {path: path, sha256: sha256(path)}]
end
provenance = {
  source_revision: Open3.capture2('git', '-C', repo_root, 'rev-parse', 'HEAD').first.strip,
  clang_version: version,
  lld_version: lld_version,
  tools: tool_inputs,
  fixed_inputs: fixed_inputs,
  fixture_sources: [source, trigger_source].map do |path|
    {path: path, sha256: sha256(path)}
  end,
  transfer_file: {path: transfer_path, sha256: sha256(transfer_path), bytes: File.size(transfer_path)},
  dpmi_version: version_marker.delete_prefix('DOS32DPMI_VERSION '),
  linear_memory_service: 'INT 31h AX=0501h',
  invalid_selector_error: format('0x%04x', reject_error),
  staged_archives: staged_archives.to_h { |name, path| [name, {path: path, sha256: sha256(path)}] },
  guest_result: result_path,
  guest_result_sha256: sha256(result_path),
  serial_markers: markers
}
File.write(File.join(guest, 'dpmi-provenance.json'), JSON.pretty_generate(provenance) + "\n")
puts "PASS DPMI qualification: #{guest}"
