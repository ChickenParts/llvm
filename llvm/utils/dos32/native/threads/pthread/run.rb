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
paths[:clangxx] = File.realpath(File.join(File.dirname(paths.fetch(:clang)), 'clang++'))
paths[:lld] = File.realpath(File.join(File.dirname(paths.fetch(:clang)), 'ld.lld'))
sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  actual = sha256.call(paths.fetch(key))
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

source_dir = File.expand_path(__dir__)
repo = File.expand_path('../../../../../..', source_dir)
fixture = File.join(source_dir, 'fixture.c')
thread_source = File.join(repo, 'llvm/utils/dos32/native/threads/thread_runtime.c')
thread_header = File.join(repo, 'llvm/utils/dos32/native/threads/include/dos32/thread_runtime.h')
pthread_source = File.join(source_dir, 'pthread.cpp')
pthread_yaml = File.join(repo, 'libc/include/dos/pthread.yaml')
pthread_types = Dir.glob(File.join(repo, 'libc/include/dos/llvm-libc-types/{pthread*.h,__pthread_cleanup_buffer.h,sigset_t.h}')).sort
pthread_macros = File.join(repo, 'libc/include/dos/llvm-libc-macros/pthread-macros.h')
error_macros = File.join(repo, 'libc/include/llvm-libc-macros/generic-error-number-macros.h')
errno_source = File.join(repo, 'libc/src/errno/libc_errno.cpp')
signal_source = File.join(repo, 'libc/src/signal/dos/signal.cpp')
sdk_cmake = File.join(repo, 'llvm/utils/dos32/native/CMakeLists.txt')
reporter_source = File.expand_path('../../../host/DOSMARK.asm', source_dir)
evidence_sources = [fixture, thread_source, thread_header, pthread_source,
                    pthread_yaml, *pthread_types, pthread_macros, error_macros,
                    errno_source, signal_source, sdk_cmake, File.expand_path(__FILE__)]
[evidence_sources, reporter_source].flatten.each do |path|
  abort "missing acceptance input: #{path}" unless File.file?(path)
end

output = File.expand_path(options.fetch(:out))
if File.exist?(output) || File.symlink?(output)
  unless File.directory?(output) && File.file?(File.join(output, '.dos32-pthread-347'))
    abort "output directory is not owned by this runner: #{output}"
  end
else
  FileUtils.mkdir_p(output)
  File.write(File.join(output, '.dos32-pthread-347'), "DOS32 pthread acceptance\n")
end

ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
clang = Shellwords.escape(paths.fetch(:clang))
resource = Shellwords.escape(paths.fetch(:resource_dir))
fixture_ninja = ninja_path.call(fixture)
reporter_ninja = ninja_path.call(reporter_source)
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10

  rule compile_link
    command = #{clang} --target=i386-pc-msdos -fuse-ld=lld -resource-dir #{resource} -march=i386 -std=c11 -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" "$in" -lpthread -Wl,-Map,"$out.map" -o "$out"
    depfile = $out.d
    deps = gcc
    description = LINK $out with public pthread.h and -lpthread

  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build PTHREAD.EXE: compile_link #{fixture_ninja} | #{ninja_path.call(File.join(paths.fetch(:resource_dir), 'lib/dos32/include/pthread.h'))} #{ninja_path.call(File.join(paths.fetch(:resource_dir), 'lib/dos32/libpthread.a'))} #{ninja_path.call(File.join(paths.fetch(:resource_dir), 'lib/dos32/libdos32_runtime.a'))}
  build DOSMARK.COM: reporter #{reporter_ninja}
  build dos32_pthread_fixture: phony PTHREAD.EXE DOSMARK.COM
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
           'dos32_pthread_fixture')
commands, commands_status = Open3.capture2('ninja', '-C', output, '-t', 'commands',
                                           'PTHREAD.EXE')
abort "ninja command inspection failed: #{commands}" unless commands_status.success?
abort 'fixture does not link the conventional pthread archive' unless commands.include?('-lpthread')
abort 'Clang selected a GNU C runtime' if commands.match?(/libgcc|libstdc\+\+/)

batch = [
  'DOSMARK DOS32PTHREAD_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p',
  'PTHREAD > PTHREAD.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
  'IF NOT ERRORLEVEL 37 GOTO FAIL', 'DOSMARK DOS32PTHREAD_DONE', 'GOTO END',
  ':FAIL', 'DOSMARK DOS32PTHREAD_FAIL: unexpected exit status', ':END'
]
guest_number = 1
guest = File.join(output, format('guest-%03d', guest_number))
while File.exist?(guest) || File.symlink?(guest)
  guest_number += 1
  guest = File.join(output, format('guest-%03d', guest_number))
end
guest_args = [
  'ruby', paths.fetch(:guest_runner), '--name', 'DOS32PTHREAD',
  '--boot-image', paths.fetch(:boot_image), '--program', File.join(output, 'PTHREAD.EXE'),
  '--out', guest, '--memory', '128', '--cpu', '486',
  '--stage', "#{paths.fetch(:cwsdpmi)}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  '--autoexec', batch.join('\\n'),
  *evidence_sources.flat_map { |path| ['--source', path] }
]
run_logged(File.join(output, 'guest.log'), *guest_args)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
  abort "incomplete guest acceptance: #{result_path}"
end

image = File.join(guest, 'dos32pthread.img')
stdout_path = File.join(output, format('PTHREAD-%03d.OUT', guest_number))
run_logged(File.join(output, 'mcopy.log'), 'mcopy', '-i', image, '::PTHREAD.OUT', stdout_path)
abort 'guest pthread output differs' unless File.binread(stdout_path) == "DOS32 PTHREAD PASS\r\n"

puts "DOS32 pthread acceptance passed: #{result_path}"
