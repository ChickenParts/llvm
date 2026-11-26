#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

PINS = {
  boot_image: '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi: 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: run-rtti.rb --clangxx PATH --resource-dir DIR --boot-image IMG --cwsdpmi EXE --guest-runner RUBY --out NEW_DIR'
  parser.on('--clangxx PATH') { |value| options[:clangxx] = value }
  parser.on('--resource-dir DIR') { |value| options[:resource_dir] = value }
  parser.on('--boot-image IMG') { |value| options[:boot_image] = value }
  parser.on('--cwsdpmi EXE') { |value| options[:cwsdpmi] = value }
  parser.on('--guest-runner RUBY') { |value| options[:guest_runner] = value }
  parser.on('--out NEW_DIR') { |value| options[:out] = value }
end.parse!

required = %i[clangxx resource_dir boot_image cwsdpmi guest_runner out]
missing = required.reject { |key| options[key] && !options[key].empty? }
abort "missing arguments: #{missing.join(', ')}" unless missing.empty?
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

paths = %i[resource_dir boot_image cwsdpmi guest_runner].to_h do |key|
  [key, File.realpath(options.fetch(key))]
end
paths[:clangxx] = File.expand_path(options.fetch(:clangxx))
sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = paths.fetch(key)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

resource_files = %w[
  dos32.ld loader.o crt0.o libdos32_runtime.a libclang_rt.builtins-i386.a
  libc++.a libc++abi.a libunwind.a
].to_h do |name|
  path = File.join(paths.fetch(:resource_dir), 'lib/dos32', name)
  abort "missing LLVM DOS32 runtime input: #{path}" unless File.file?(path)
  [name, {path: path, sha256: sha256.call(path)}]
end

output = File.expand_path(options.fetch(:out))
abort "output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)
source_dir = File.expand_path(__dir__)
reporter_source = File.expand_path('../host/DOSMARK.asm', __dir__)
main_source = File.join(source_dir, 'rtti_main.cpp')
objects_source = File.join(source_dir, 'rtti_objects.cpp')
downcast_source = File.join(source_dir, 'rtti_secondary_downcast.cpp')
types_header = File.join(source_dir, 'rtti_types.h')
compiler_bin = File.dirname(File.realpath(paths.fetch(:clangxx)))
linker = File.join(compiler_bin, 'ld.lld')
llvm_nm = File.join(compiler_bin, 'llvm-nm')
[reporter_source, main_source, objects_source, downcast_source, types_header, linker, llvm_nm].each do |path|
  abort "missing acceptance input: #{path}" unless File.file?(path)
end

ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
clangxx = Shellwords.escape(paths.fetch(:clangxx))
resource = Shellwords.escape(paths.fetch(:resource_dir))
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10

  rule cxx
    command = #{clangxx} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -std=c++17 -O2 -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out with Clang

  rule link
    command = #{clangxx} --target=i386-pc-msdos -fuse-ld=lld -resource-dir #{resource} -v $in -o "$out"
    description = LINK $out with Clang and LLD

  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build RTTI-MAIN.O: cxx #{ninja_path.call(main_source)}
  build RTTI-OBJECTS.O: cxx #{ninja_path.call(objects_source)}
  build RTTI.EXE: link RTTI-MAIN.O RTTI-OBJECTS.O
  build DOSMARK.COM: reporter #{ninja_path.call(reporter_source)}
  build rtti: phony RTTI.EXE DOSMARK.COM
NINJA

def run_logged(log_path, *command)
  status = nil
  File.open(log_path, 'wb') do |log|
    status = system(*command, out: log, err: [:child, :out])
  end
  puts File.read(log_path)
  abort "command failed: #{command.join(' ')}" unless status
end

build_log = File.join(output, 'build.log')
run_logged(build_log, 'ninja', '-C', output, '-v', 'rtti')
build_output = File.read(build_log)
abort 'Clang did not invoke the matching LLD binary' unless build_output.include?(linker)
abort 'Clang selected a GNU C/C++ runtime' if build_output.match?(/libgcc|libstdc\+\+/)

nm_output, nm_status = Open3.capture2(llvm_nm, '-u', File.join(output, 'RTTI-MAIN.O'))
abort "llvm-nm failed: #{nm_output}" unless nm_status.success?
%w[__dynamic_cast __cxa_bad_cast].each do |symbol|
  abort "RTTI object does not reference #{symbol}" unless nm_output.include?(symbol)
end

batch = [
  'DOSMARK DOS32RTTI_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p',
  'RTTI.EXE > RTTI.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
  'IF NOT ERRORLEVEL 37 GOTO FAIL', 'DOSMARK DOS32RTTI_DONE', 'GOTO END',
  ':FAIL', 'DOSMARK DOS32RTTI_FAIL: unexpected exit status', ':END'
]
guest = File.join(output, 'guest')
guest_args = [
  'ruby', paths.fetch(:guest_runner), '--name', 'DOS32RTTI',
  '--boot-image', paths.fetch(:boot_image), '--program', File.join(output, 'RTTI.EXE'),
  '--out', guest, '--memory', '128', '--cpu', '486',
  '--stage', "#{paths.fetch(:cwsdpmi)}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  '--autoexec', batch.join('\\n'),
  '--source', main_source, '--source', objects_source, '--source', downcast_source,
  '--source', types_header,
  '--source', File.expand_path(__FILE__)
]
run_logged(File.join(output, 'guest.log'), *guest_args)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
  abort "incomplete guest acceptance: #{result_path}"
end

guest_image = File.join(guest, 'dos32rtti.img')
stdout_path = File.join(output, 'RTTI.OUT')
run_logged(File.join(output, 'mcopy.log'), 'mcopy', '-i', guest_image, '::RTTI.OUT', stdout_path)
expected_stdout = "DOS32 RTTI PASS\r\n"
abort 'guest RTTI output differs' unless File.binread(stdout_path) == expected_stdout

version, version_status = Open3.capture2(paths.fetch(:clangxx), '--version')
abort "clang++ --version failed: #{version}" unless version_status.success?
lld_version, lld_status = Open3.capture2(linker, '--version')
abort "ld.lld --version failed: #{lld_version}" unless lld_status.success?
revision, = Open3.capture2('git', '-C', File.expand_path('../../../..', __dir__), 'rev-parse', 'HEAD')

manifest = {
  llvm_revision: revision.strip,
  compiler: {path: paths.fetch(:clangxx), version: version.lines.first.chomp, sha256: sha256.call(paths.fetch(:clangxx))},
  linker: {path: linker, version: lld_version.lines.first.chomp, sha256: sha256.call(linker)},
  resource_dir: paths.fetch(:resource_dir),
  runtime_archives: resource_files,
  guest: {runner_sha256: PINS.fetch(:guest_runner), boot_image_sha256: PINS.fetch(:boot_image),
          cwsdpmi_sha256: PINS.fetch(:cwsdpmi), result_sha256: sha256.call(result_path),
          image_sha256: sha256.call(guest_image), output_sha256: sha256.call(stdout_path)},
  fixture_sha256: [reporter_source, main_source, objects_source, downcast_source,
                   types_header, __FILE__].to_h do |path|
    [File.basename(path), sha256.call(path)]
  end
}
File.write(File.join(output, 'rtti-acceptance.json'), JSON.pretty_generate(manifest) + "\n")
puts "PASS native DOS32 RTTI: typeid, cross-casts, bad_cast, exit status 37"
