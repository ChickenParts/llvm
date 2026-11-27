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
  parser.banner = 'Usage: run.rb --clang PATH --resource-dir DIR --boot-image IMG --cwsdpmi EXE --guest-runner RUBY --out NEW_OR_EXISTING_DIR'
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--resource-dir DIR') { |value| options[:resource_dir] = value }
  parser.on('--boot-image IMG') { |value| options[:boot_image] = value }
  parser.on('--cwsdpmi EXE') { |value| options[:cwsdpmi] = value }
  parser.on('--guest-runner RUBY') { |value| options[:guest_runner] = value }
  parser.on('--out DIR') { |value| options[:out] = value }
end.parse!

required = %i[clang resource_dir boot_image cwsdpmi guest_runner out]
missing = required.reject { |key| options[key] && !options[key].empty? }
abort "missing arguments: #{missing.join(', ')}" unless missing.empty?
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

paths = %i[resource_dir boot_image cwsdpmi guest_runner].to_h do |key|
  [key, File.realpath(options.fetch(key))]
end
paths[:clang] = File.realpath(options.fetch(:clang))
paths[:tools_dir] = File.dirname(paths.fetch(:clang))
paths[:clangxx] = File.realpath(File.join(paths.fetch(:tools_dir), 'clang++'))
paths[:lld] = File.join(paths.fetch(:tools_dir), 'ld.lld')
paths[:llvm_ar] = File.realpath(File.join(paths.fetch(:tools_dir), 'llvm-ar'))
sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = paths.fetch(key)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

source_dir = File.expand_path(__dir__)
repo = File.expand_path('../../../../..', source_dir)
fixture = File.join(source_dir, 'fixture.c')
api_probe = File.join(source_dir, 'thread_api_probe.cpp')
runtime_source = File.join(source_dir, 'thread_runtime.c')
runtime_header = File.join(source_dir, 'include/dos32/thread_runtime.h')
context_source = File.join(source_dir, 'context_i386.S')
reporter_source = File.expand_path('../../host/DOSMARK.asm', source_dir)
[fixture, api_probe, runtime_source, runtime_header, context_source, reporter_source].each do |path|
  abort "missing acceptance input: #{path}" unless File.file?(path)
end

output = File.expand_path(options.fetch(:out))
if File.exist?(output) || File.symlink?(output)
  unless File.directory?(output) && File.file?(File.join(output, '.dos32-threads-347'))
    abort "output directory is not owned by this runner: #{output}"
  end
else
  FileUtils.mkdir_p(output)
  File.write(File.join(output, '.dos32-threads-347'), "DOS32 thread runtime acceptance\n")
end

ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
clang = Shellwords.escape(paths.fetch(:clang))
clangxx = Shellwords.escape(paths.fetch(:clangxx))
resource = Shellwords.escape(paths.fetch(:resource_dir))
thread_include = Shellwords.escape(File.join(source_dir, 'include'))
llvm_ar = Shellwords.escape(paths.fetch(:llvm_ar))
reporter = ninja_path.call(reporter_source)
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10

  rule c
    command = #{clang} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -I #{thread_include} -std=c11 -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CC $out with Clang

  rule runtime_c
    command = #{clang} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -I #{thread_include} -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CC $out with Clang

  rule cxx
    command = #{clangxx} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -I #{thread_include} -std=c++17 -O2 -Wall -Wextra -Werror -fno-exceptions -fno-rtti -fno-threadsafe-statics -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out with Clang

  rule asm
    command = #{clang} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -c "$in" -o "$out"
    description = AS $out with Clang

  rule archive
    command = #{llvm_ar} rcs "$out" $in
    description = AR $out with llvm-ar

  rule link
    command = #{clang} --target=i386-pc-msdos -fuse-ld=lld -resource-dir #{resource} -v $in -o "$out"
    description = LINK $out with Clang and LLD

  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build THREAD-RUNTIME.O: runtime_c #{ninja_path.call(runtime_source)} | #{ninja_path.call(runtime_header)}
  build THREAD-CONTEXT.O: asm #{ninja_path.call(context_source)}
  build DOS32THREADS.A: archive THREAD-RUNTIME.O THREAD-CONTEXT.O
  build THREAD-FIXTURE.O: c #{ninja_path.call(fixture)} | #{ninja_path.call(runtime_header)}
  build THREAD-API-PROBE.O: cxx #{ninja_path.call(api_probe)} | #{ninja_path.call(runtime_header)}
  build THREADS.EXE: link THREAD-FIXTURE.O THREAD-API-PROBE.O DOS32THREADS.A
  build DOSMARK.COM: reporter #{reporter}
  build dos32_threads_fixture: phony THREADS.EXE DOSMARK.COM
NINJA

def run_logged(log_path, *command)
  status = nil
  File.open(log_path, 'wb') do |log|
    status = system(*command, out: log, err: [:child, :out])
  end
  puts File.read(log_path)
  abort "command failed: #{command.join(' ')}" unless status
end

run_logged(File.join(output, 'build.log'), 'ninja', '-C', output, '-v',
           'dos32_threads_fixture')
commands, commands_status = Open3.capture2('ninja', '-C', output, '-t', 'commands',
                                           'THREADS.EXE')
abort "ninja command inspection failed: #{commands}" unless commands_status.success?
abort 'Clang link command does not select LLD' unless commands.include?('-fuse-ld=lld')
abort 'Clang selected a GNU C runtime' if commands.match?(/libgcc|libstdc\+\+/)

batch = [
  'DOSMARK DOS32THREADS_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p',
  'THREADS > THREADS.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
  'IF NOT ERRORLEVEL 37 GOTO FAIL', 'DOSMARK DOS32THREADS_DONE', 'GOTO END',
  ':FAIL', 'DOSMARK DOS32THREADS_FAIL: unexpected exit status', ':END'
]
guest_number = 1
guest = File.join(output, format('guest-%03d', guest_number))
while File.exist?(guest) || File.symlink?(guest)
  guest_number += 1
  guest = File.join(output, format('guest-%03d', guest_number))
end
guest_args = [
  'ruby', paths.fetch(:guest_runner), '--name', 'DOS32THREADS',
  '--boot-image', paths.fetch(:boot_image), '--program', File.join(output, 'THREADS.EXE'),
  '--out', guest, '--memory', '128', '--cpu', '486',
  '--stage', "#{paths.fetch(:cwsdpmi)}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  '--autoexec', batch.join('\\n'),
  '--source', fixture, '--source', api_probe, '--source', runtime_source, '--source', runtime_header,
  '--source', context_source, '--source', File.expand_path(__FILE__)
]
run_logged(File.join(output, 'guest.log'), *guest_args)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
  abort "incomplete guest acceptance: #{result_path}"
end

image = File.join(guest, 'dos32threads.img')
stdout_path = File.join(output, format('THREADS-%03d.OUT', guest_number))
run_logged(File.join(output, 'mcopy.log'), 'mcopy', '-i', image, '::THREADS.OUT', stdout_path)
abort 'guest thread output differs' unless File.binread(stdout_path) == "DOS32 THREADS PASS\r\n"

version, version_status = Open3.capture2(paths.fetch(:clang), '--version')
abort "clang --version failed: #{version}" unless version_status.success?
lld_version, lld_status = Open3.capture2(paths.fetch(:lld), '--version')
abort "ld.lld --version failed: #{lld_version}" unless lld_status.success?
revision, = Open3.capture2('git', '-C', repo, 'rev-parse', 'HEAD')

manifest = {
  llvm_revision: revision.strip,
  compiler: {path: paths.fetch(:clang), version: version.lines.first.chomp, sha256: sha256.call(paths.fetch(:clang))},
  linker: {path: paths.fetch(:lld), version: lld_version.lines.first.chomp, sha256: sha256.call(paths.fetch(:lld))},
  resource_dir: paths.fetch(:resource_dir),
  guest: {runner_sha256: PINS.fetch(:guest_runner), boot_image_sha256: PINS.fetch(:boot_image),
          cwsdpmi_sha256: PINS.fetch(:cwsdpmi), result_sha256: sha256.call(result_path),
          image_sha256: sha256.call(image), output_sha256: sha256.call(stdout_path)},
  fixture_sha256: [fixture, api_probe, runtime_source, runtime_header, context_source, __FILE__].to_h do |path|
    [File.basename(path), sha256.call(path)]
  end
}
File.write(File.join(output, 'threads-acceptance.json'), JSON.pretty_generate(manifest) + "\n")
puts 'PASS native DOS32 cooperative thread fixture'
