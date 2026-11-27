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
  parser.banner = 'Usage: run.rb --clang PATH --resource-dir DIR --libcxx-build DIR --boot-image IMG --cwsdpmi EXE --guest-runner RUBY --out NEW_OR_EXISTING_DIR'
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--resource-dir DIR') { |value| options[:resource_dir] = value }
  parser.on('--libcxx-build DIR') { |value| options[:libcxx_build] = value }
  parser.on('--boot-image IMG') { |value| options[:boot_image] = value }
  parser.on('--cwsdpmi EXE') { |value| options[:cwsdpmi] = value }
  parser.on('--guest-runner RUBY') { |value| options[:guest_runner] = value }
  parser.on('--out DIR') { |value| options[:out] = value }
end.parse!

required = %i[clang resource_dir libcxx_build boot_image cwsdpmi guest_runner out]
missing = required.reject { |key| options[key] && !options[key].empty? }
abort "missing arguments: #{missing.join(', ')}" unless missing.empty?
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

paths = %i[resource_dir libcxx_build boot_image cwsdpmi guest_runner].to_h do |key|
  [key, File.realpath(options.fetch(key))]
end
paths[:clang] = File.realpath(options.fetch(:clang))
paths[:tools_dir] = File.dirname(paths.fetch(:clang))
paths[:clangxx] = File.realpath(File.join(paths.fetch(:tools_dir), 'clang++'))
paths[:lld] = File.join(paths.fetch(:tools_dir), 'ld.lld')
paths[:llvm_ar] = File.realpath(File.join(paths.fetch(:tools_dir), 'llvm-ar'))
paths[:libcxx] = File.realpath(File.join(paths.fetch(:libcxx_build), 'lib/libc++.a'))
paths[:dos32_lib] = File.join(paths.fetch(:resource_dir), 'lib/dos32')
paths[:libcxxabi] = File.join(paths.fetch(:dos32_lib), 'libc++abi.a')
paths[:libunwind] = File.join(paths.fetch(:dos32_lib), 'libunwind.a')
sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  actual = sha256.call(paths.fetch(key))
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

source_dir = File.expand_path('..', __dir__)
repo = File.expand_path('../../../../..', source_dir)
fixture = File.join(source_dir, 'libcxx_fixture.cpp')
runtime_source = File.join(source_dir, 'thread_runtime.c')
runtime_header = File.join(source_dir, 'include/dos32/thread_runtime.h')
context_source = File.join(source_dir, 'context_i386.S')
reporter_source = File.expand_path('../../host/DOSMARK.asm', source_dir)
config_cache = File.join(paths.fetch(:libcxx_build), 'CMakeCache.txt')
[fixture, runtime_source, runtime_header, context_source, reporter_source,
 config_cache, paths.fetch(:libcxx), paths.fetch(:libcxxabi), paths.fetch(:libunwind)].each do |path|
  abort "missing acceptance input: #{path}" unless File.file?(path)
end
cache = File.read(config_cache)
{
  'LIBCXX_ENABLE_THREADS:BOOL=ON' => 'thread support',
  'LIBCXX_HAS_DOS32_THREAD_API:BOOL=ON' => 'DOS32 platform API',
  'LIBCXX_CXX_ABI:STRING=system-libcxxabi' => 'system libc++abi integration'
}.each do |entry, description|
  abort "libc++ build is not configured for #{description}" unless cache.include?(entry)
end

output = File.expand_path(options.fetch(:out))
if File.exist?(output) || File.symlink?(output)
  unless File.directory?(output) && File.file?(File.join(output, '.dos32-libcxx-threads'))
    abort "output directory is not owned by this runner: #{output}"
  end
else
  FileUtils.mkdir_p(output)
  File.write(File.join(output, '.dos32-libcxx-threads'), "DOS32 libc++ thread acceptance\n")
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def shell_path(path)
  Shellwords.escape(path)
end

def run_logged(log_path, *command)
  status = nil
  File.open(log_path, 'wb') do |log|
    status = system(*command, out: log, err: [:child, :out])
  end
  puts File.read(log_path)
  abort "command failed: #{command.join(' ')}" unless status
end

run_logged(File.join(output, 'libcxx-build.log'), 'ninja', '-C', paths.fetch(:libcxx_build), 'cxx_static')

clang = shell_path(paths.fetch(:clang))
clangxx = shell_path(paths.fetch(:clangxx))
resource = shell_path(paths.fetch(:resource_dir))
thread_include = shell_path(File.join(source_dir, 'include'))
libcxx_include = shell_path(File.join(paths.fetch(:libcxx_build), 'include/c++/v1'))
sdk_include = shell_path(File.join(paths.fetch(:resource_dir), 'lib/dos32/include'))
llvm_ar = shell_path(paths.fetch(:llvm_ar))
link_libcxx = shell_path(paths.fetch(:libcxx))
link_abi = shell_path(paths.fetch(:libcxxabi))
link_unwind = shell_path(paths.fetch(:libunwind))
reporter = ninja_path(reporter_source)

File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10

  rule runtime_c
    command = #{clang} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -I #{thread_include} -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CC $out with Clang

  rule cxx
    command = #{clangxx} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -nostdinc++ -nostdlibinc -isystem #{libcxx_include} -isystem #{sdk_include} -I #{thread_include} -std=c++17 -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out with Clang

  rule cxx_noexceptions
    command = #{clangxx} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -nostdinc++ -nostdlibinc -isystem #{libcxx_include} -isystem #{sdk_include} -I #{thread_include} -std=c++17 -fno-exceptions -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out without exceptions

  rule asm
    command = #{clang} --target=i386-pc-msdos -resource-dir #{resource} -march=i386 -c "$in" -o "$out"
    description = AS $out with Clang

  rule archive
    command = #{llvm_ar} rcs "$out" $in
    description = AR $out with llvm-ar

  rule link
    command = #{clangxx} --target=i386-pc-msdos -fuse-ld=lld -resource-dir #{resource} -march=i386 -nostdlib++ -Wl,--start-group $in #{link_libcxx} #{link_abi} #{link_unwind} -Wl,--end-group -o "$out"
    description = LINK $out with Clang and LLD

  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build THREAD-RUNTIME.O: runtime_c #{ninja_path(runtime_source)} | #{ninja_path(runtime_header)}
  build THREAD-CONTEXT.O: asm #{ninja_path(context_source)}
  build DOS32THREADS.A: archive THREAD-RUNTIME.O THREAD-CONTEXT.O
  build LIBCXX-THREADS.O: cxx #{ninja_path(fixture)} | #{ninja_path(runtime_header)}
  build LIBCXX-THREADS-NOEXCEPTIONS.O: cxx_noexceptions #{ninja_path(fixture)} | #{ninja_path(runtime_header)}
  build CXXTHRD.EXE: link LIBCXX-THREADS.O DOS32THREADS.A | #{ninja_path(paths.fetch(:libcxx))} #{ninja_path(paths.fetch(:libcxxabi))} #{ninja_path(paths.fetch(:libunwind))}
  build DOSMARK.COM: reporter #{reporter}
  build dos32_libcxx_threads: phony CXXTHRD.EXE DOSMARK.COM LIBCXX-THREADS-NOEXCEPTIONS.O
NINJA

run_logged(File.join(output, 'build.log'), 'ninja', '-C', output, '-v', 'dos32_libcxx_threads')

staged_header = File.join(output, 'staged-sdk/lib/dos32/include/dos32/thread_runtime.h')
staged_archive = File.join(output, 'staged-sdk/lib/dos32/threaded/DOS32THREADS.A')
FileUtils.mkdir_p(File.dirname(staged_header))
FileUtils.mkdir_p(File.dirname(staged_archive))
FileUtils.cp(runtime_header, staged_header)
FileUtils.cp(File.join(output, 'DOS32THREADS.A'), staged_archive)
commands, commands_status = Open3.capture2('ninja', '-C', output, '-t', 'commands', 'CXXTHRD.EXE')
abort "ninja command inspection failed: #{commands}" unless commands_status.success?
abort 'Clang link command does not select LLD' unless commands.include?('-fuse-ld=lld')
abort 'Clang selected a GNU C++ runtime' if commands.match?(/libgcc|libstdc\+\+/)

batch = [
  'DOSMARK DOS32LIBCXX_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p',
  'CXXTHRD > THREADS.OUT', 'IF ERRORLEVEL 1 GOTO FAIL',
  'DOSMARK DOS32LIBCXX_DONE', 'GOTO END',
  ':FAIL', 'DOSMARK DOS32LIBCXX_FAIL: unexpected exit status', ':END'
]
guest_number = 1
guest = File.join(output, format('guest-%03d', guest_number))
while File.exist?(guest) || File.symlink?(guest)
  guest_number += 1
  guest = File.join(output, format('guest-%03d', guest_number))
end
guest_args = [
  'ruby', paths.fetch(:guest_runner), '--name', 'DOS32LIBCXX',
  '--boot-image', paths.fetch(:boot_image), '--program', File.join(output, 'CXXTHRD.EXE'),
  '--out', guest, '--memory', '128', '--cpu', '486',
  '--stage', "#{paths.fetch(:cwsdpmi)}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  '--autoexec', batch.join('\\n'),
  '--source', fixture, '--source', runtime_source, '--source', runtime_header,
  '--source', context_source, '--source', File.expand_path(__FILE__)
]
run_logged(File.join(output, 'guest.log'), *guest_args)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
  abort "incomplete guest acceptance: #{result_path}"
end

image = File.join(guest, 'dos32libcxx.img')
stdout_path = File.join(output, format('THREADS-%03d.OUT', guest_number))
run_logged(File.join(output, 'mcopy.log'), 'mcopy', '-i', image, '::THREADS.OUT', stdout_path)
abort 'guest thread output differs' unless File.binread(stdout_path) == "DOS32 LIBCXX THREADS PASS\r\n"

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
  libcxx: {archive_sha256: sha256.call(paths.fetch(:libcxx)),
           abi: 'system-libcxxabi', threads: true, dos32_thread_api: true},
  staged_sdk: {include_dir: File.dirname(File.dirname(staged_header)),
               runtime_archive: staged_archive,
               header_sha256: sha256.call(staged_header),
               runtime_archive_sha256: sha256.call(staged_archive)},
  runtime_archive_sha256: sha256.call(File.join(output, 'DOS32THREADS.A')),
  guest: {runner_sha256: PINS.fetch(:guest_runner), boot_image_sha256: PINS.fetch(:boot_image),
          cwsdpmi_sha256: PINS.fetch(:cwsdpmi), result_sha256: sha256.call(result_path),
          image_sha256: sha256.call(image), output_sha256: sha256.call(stdout_path)},
  fixture_sha256: [fixture, runtime_source, runtime_header, context_source, __FILE__].to_h do |path|
    [File.basename(path), sha256.call(path)]
  end
}
File.write(File.join(output, 'libcxx-threads-acceptance.json'), JSON.pretty_generate(manifest) + "\n")
puts 'PASS libc++ DOS32 thread fixture'
