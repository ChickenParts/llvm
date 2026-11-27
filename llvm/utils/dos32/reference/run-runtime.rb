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
  parser.banner = 'Usage: run-runtime.rb --clangxx PATH --lld PATH --gcc-toolchain DIR --go32-stub PATH --boot-image PATH --cwsdpmi PATH --guest-runner PATH --out DIR'
  parser.on('--clangxx PATH', 'Clang C++ driver') { |path| options[:clangxx] = path }
  parser.on('--lld PATH', 'LLD executable selected by the Clang driver') { |path| options[:lld] = path }
  parser.on('--gcc-toolchain DIR', 'Pinned DJGPP SDK prefix (files only; no GCC invocation)') { |path| options[:sdk] = path }
  parser.on('--go32-stub PATH', 'Pinned licensee-provided GO32 MZ stub') { |path| options[:stub] = path }
  parser.on('--boot-image PATH', 'Pinned MS-DOS 6.22 boot image') { |path| options[:boot] = path }
  parser.on('--cwsdpmi PATH', 'Pinned CWSDPMI r5 executable') { |path| options[:dpmi] = path }
  parser.on('--guest-runner PATH', 'Pinned ChickenDOS headless guest runner') { |path| options[:runner] = path }
  parser.on('--out DIR', 'Private Ninja and guest output directory') { |path| options[:out] = path }
end.parse!
abort OptionParser.new { |parser| parser.banner = 'Usage: run-runtime.rb --clangxx PATH --lld PATH --gcc-toolchain DIR --go32-stub PATH --boot-image PATH --cwsdpmi PATH --guest-runner PATH --out DIR' }.to_s unless options.keys.sort == %i[boot clangxx dpmi lld out runner sdk stub]

PINNED = {
  'boot_image' => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  'cwsdpmi' => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  'go32_stub' => 'b46dbc559e37fdb5f6d6e8584bbda12e5318d9070d990454fe417a261f0fffe3',
  'guest_runner' => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6',
  'crt0.o' => 'ee1b0b2cf7b2645708ce35bff4c4c18322aa7e29f89eed5769c4a138cf4acfae',
  'libc.a' => 'f59d5106cc668a67c3334c33be2c273df7c69dce93e4e53ef8a52c07a9fbda78',
  'libm.a' => '6e6cc2de5ec68ad9b45c8f4c10caa3d80605d71ec9be337a51f86b3b97a02ca8',
  'libgcc.a' => '5f1dda1ff9d5864d3c1586ce887d03ac45ef3e7f65e239b906814eb215dc0478',
  'libstdc++.a' => '94a2e6e26800cd7ea8e84ff8f7a699dfd7d6915d61ac4d23bc0eb53ebf996a9e'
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
%i[clangxx lld].each do |key|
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
sdk_gcc = File.join(sdk_root, 'lib/gcc/i586-pc-msdosdjgpp/12.2.0')
sdk_target = File.join(sdk_root, 'i586-pc-msdosdjgpp/lib')
archive_sources = {
  'crt0.o' => File.join(sdk_target, 'crt0.o'),
  'libgcc.a' => File.join(sdk_gcc, 'libgcc.a'),
  'libc.a' => File.join(sdk_target, 'libc.a'),
  'libm.a' => File.join(sdk_target, 'libm.a'),
  'libstdc++.a' => File.join(sdk_gcc, 'libstdc++.a')
}
archive_sources.each do |name, path|
  actual = sha256(path)
  abort "Unexpected #{name} SHA-256: #{actual}" unless PINNED.fetch(name) == actual
end

repo_root = File.expand_path('../../../../', __dir__)
output = paths.fetch(:out)
abort "Output must be outside the source tree: #{output}" if
  output == repo_root || output.start_with?(repo_root + File::SEPARATOR)
if File.exist?(output)
  abort "Output is not a directory: #{output}" unless File.directory?(output)
  manifest_path = File.join(output, 'runtime-inputs.json')
  if File.file?(manifest_path)
    previous = JSON.parse(File.read(manifest_path))
  else
    abort "Output directory is not empty and has no runtime manifest: #{output}" unless Dir.empty?(output)
    previous = nil
  end
else
  FileUtils.mkdir_p(output)
  previous = nil
end

fixed_inputs = inputs.transform_values { |path| {'path' => path, 'sha256' => sha256(path)} }
fixed_inputs['sdk_archives'] = archive_sources.to_h do |name, path|
  [name, {'path' => path, 'sha256' => sha256(path)}]
end
if previous
  abort "Output directory belongs to different pinned inputs: #{output}" unless
    previous.fetch('fixed_inputs') == fixed_inputs
else
  manifest_path = File.join(output, 'runtime-inputs.json')
  File.write(manifest_path, JSON.pretty_generate(fixed_inputs: fixed_inputs) + "\n")
end

archive_dir = File.join(output, 'sdk-runtime')
FileUtils.mkdir_p(archive_dir)
staged_archives = archive_sources.to_h do |name, source|
  destination = File.join(archive_dir, name)
  if File.file?(destination)
    abort "Staged #{name} has changed: #{destination}" unless sha256(destination) == PINNED.fetch(name)
  else
    FileUtils.cp(source, destination)
  end
  [name, destination]
end

clangxx = paths.fetch(:clangxx)
lld = paths.fetch(:lld)
sdk_include = File.join(sdk_root, 'i586-pc-msdosdjgpp/sys-include')
main_source = File.expand_path('runtime/main.cpp', __dir__)
ctors_source = File.expand_path('runtime/ctors.cpp', __dir__)
thrower_source = File.expand_path('runtime/thrower.cpp', __dir__)
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell_path = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
substitutions = {
  'CLANGXX' => shell_path.call(clangxx),
  'CLANGXX_DEP' => ninja_path.call(clangxx),
  'LLD' => shell_path.call(lld),
  'LLD_DEP' => ninja_path.call(lld),
  'SDK_ROOT' => shell_path.call(sdk_root),
  'SDK_INCLUDE_DEP' => ninja_path.call(sdk_include),
  'GO32_STUB' => shell_path.call(paths.fetch(:stub)),
  'GO32_STUB_DEP' => ninja_path.call(paths.fetch(:stub)),
  'MAIN_SOURCE' => ninja_path.call(main_source),
  'CTORS_SOURCE' => ninja_path.call(ctors_source),
  'THROWER_SOURCE' => ninja_path.call(thrower_source),
  'CRT0' => shell_path.call(staged_archives.fetch('crt0.o')),
  'CRT0_DEP' => ninja_path.call(staged_archives.fetch('crt0.o')),
  'LIBSTDCXX' => shell_path.call(staged_archives.fetch('libstdc++.a')),
  'LIBSTDCXX_DEP' => ninja_path.call(staged_archives.fetch('libstdc++.a')),
  'LIBM' => shell_path.call(staged_archives.fetch('libm.a')),
  'LIBM_DEP' => ninja_path.call(staged_archives.fetch('libm.a')),
  'LIBGCC' => shell_path.call(staged_archives.fetch('libgcc.a')),
  'LIBGCC_DEP' => ninja_path.call(staged_archives.fetch('libgcc.a')),
  'LIBC' => shell_path.call(staged_archives.fetch('libc.a')),
  'LIBC_DEP' => ninja_path.call(staged_archives.fetch('libc.a'))
}
template = File.read(File.join(__dir__, 'runtime.ninja.in'))
graph = template.gsub(/@([A-Z0-9_]+)@/) { substitutions.fetch(Regexp.last_match(1)) }
File.write(File.join(output, 'build.ninja'), graph)

version, status = Open3.capture2e(clangxx, '--version')
abort version unless status.success?
abort 'Ninja build failed: RUNTIME.EXE' unless system('ninja', '-C', output, 'RUNTIME.EXE')

link_map = File.join(output, 'RUNTIME.MAP')
abort "Missing LLD link map: #{link_map}" unless File.file?(link_map)
map_text = File.read(link_map)
[/runtime-ctors\.o/, /eh_alloc\.o:\(\.ctors\)/].each do |pattern|
  abort "LLD map does not extract #{pattern}" unless pattern.match?(map_text)
end
%w[_udivdi3.o _umoddi3.o dyncast.o].each do |member|
  abort "LLD map does not extract #{member}" unless map_text.include?("#{member}:(.text")
end
ctor_inputs = map_text.lines.grep(/\.ctors/i)
unless ctor_inputs.length == 2 &&
       ctor_inputs.any? { |line| line.include?('runtime-ctors.o') } &&
       ctor_inputs.any? { |line| line.include?('eh_alloc.o') }
  abort "LLD map does not show both constructor inputs: #{ctor_inputs.inspect}"
end

guest_index = 1
guest = lambda do |index|
  File.join(output, 'guest-runs', 'msdos-6.22-cwsdpmi-r5-go32-runtime',
            'pinned-reference-image-and-provider', "attempt-#{index}")
end
guest_index += 1 while File.exist?(guest.call(guest_index))
guest = guest.call(guest_index)
autoexec = 'SET TMP=A:\\nSET TEMP=A:\\nRUNTIME parent'
source_args = ['--source', main_source]
source_args.concat(['--source', ctors_source, '--source', thrower_source])
abort 'DOS guest failed' unless system(
  'ruby', paths.fetch(:runner), '--name', 'DOS32REF', '--boot-image', paths.fetch(:boot),
  '--program', File.join(output, 'RUNTIME.EXE'), '--config', 'FILES=64',
  '--memory', '128', '--stage', "#{paths.fetch(:dpmi)}=CWSDPMI.EXE", *source_args,
  '--out', guest, '--autoexec', autoexec
)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
expected_autoexec = "@ECHO OFF\r\nSET TMP=A:\r\nSET TEMP=A:\r\nRUNTIME parent\r\n"
abort "Incomplete DOS guest result: #{result_path}" unless result.fetch('finished') &&
                                                         result.fetch('failure_lines').empty? &&
                                                         result.fetch('qemu_exit_status') == 0 &&
                                                         result.fetch('boot_image_unchanged') &&
                                                         result.fetch('memory_mb') == 128 &&
                                                         result.fetch('cpu') == '486' &&
                                                         result.fetch('autoexec_bat') == expected_autoexec
serial = File.binread(File.join(guest, 'serial.log'))
markers = serial.gsub("\r\n", "\n").lines.map(&:chomp).grep(/\ADOS32REF_/)
expected = %w[
  DOS32REF_BEGIN DOS32REF_THROW_OK DOS32REF_CPP_OK DOS32REF_BUILTINS_OK
  DOS32REF_CHILD_DTOR_2 DOS32REF_CHILD_DTOR
  DOS32REF_MAIN_DONE DOS32REF_ATEXIT DOS32REF_PARENT_DTOR_2
  DOS32REF_PARENT_DTOR_1 DOS32REF_DONE
]
abort "Unexpected runtime event order: #{markers.inspect}" unless markers == expected

tool_inputs = %i[clangxx lld].to_h do |key|
  path = paths.fetch(key)
  [key, {path: path, sha256: sha256(path)}]
end
provenance = {
  source_revision: Open3.capture2('git', '-C', repo_root, 'rev-parse', 'HEAD').first.strip,
  clangxx_version: version,
  tools: tool_inputs,
  fixed_inputs: fixed_inputs,
  fixture_sources: [main_source, ctors_source, thrower_source].to_h do |source|
    [source, sha256(source)]
  end,
  link_map: link_map,
  link_map_sha256: sha256(link_map),
  constructor_input_lines: ctor_inputs,
  staged_archives: staged_archives.to_h { |name, path| [name, {path: path, sha256: sha256(path)}] },
  guest_result: result_path,
  guest_result_sha256: sha256(result_path),
  serial_markers: markers
}
File.write(File.join(guest, 'runtime-provenance.json'), JSON.pretty_generate(provenance) + "\n")
puts "PASS GO32 C++ runtime: #{guest}"
