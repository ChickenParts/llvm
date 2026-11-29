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
  doslfn: 'bbc8347e95bdf5df6a9d226bd66a009fbc9003cce86b786b7c738e406f223251',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}.freeze

options = {}
OptionParser.new do |parser|
  parser.on('--pthread') { options[:pthread] = true }
  parser.banner = 'Usage: run-coreapi.rb --clang PATH --resource-dir DIR --boot-image IMG --cwsdpmi EXE --doslfn COM --guest-runner RUBY --out NEW_DIR'
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--resource-dir DIR') { |value| options[:resource_dir] = value }
  parser.on('--boot-image IMG') { |value| options[:boot_image] = value }
  parser.on('--cwsdpmi EXE') { |value| options[:cwsdpmi] = value }
  parser.on('--doslfn COM') { |value| options[:doslfn] = value }
  parser.on('--guest-runner RUBY') { |value| options[:guest_runner] = value }
  parser.on('--out NEW_DIR') { |value| options[:out] = value }
end.parse!

required = %i[clang resource_dir boot_image cwsdpmi doslfn guest_runner out]
missing = required.reject { |key| options[key] && !options[key].empty? }
abort "missing arguments: #{missing.join(', ')}" unless missing.empty?
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

paths = %i[resource_dir boot_image cwsdpmi doslfn guest_runner].to_h do |key|
  [key, File.realpath(options.fetch(key))]
end
paths[:clang] = File.realpath(options.fetch(:clang))
paths[:lld] = File.expand_path(File.join(File.dirname(paths.fetch(:clang)), 'ld.lld'))
paths[:native_lib] = File.join(paths.fetch(:resource_dir), 'lib/dos32')
paths[:runtime] = File.join(paths.fetch(:native_lib), 'libdos32_runtime.a')
paths[:builtins] = File.join(paths.fetch(:native_lib), 'libclang_rt.builtins-i386.a')
paths[:script] = File.join(paths.fetch(:native_lib), 'dos32.ld')
paths[:loader] = File.join(paths.fetch(:native_lib), 'loader.o')
paths[:crt] = File.join(paths.fetch(:native_lib), 'crt0.o')

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = paths.fetch(key)
  abort "missing acceptance input: #{path}" unless File.file?(path)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end
%i[clang lld runtime builtins script loader crt].each do |key|
  abort "missing acceptance input: #{paths.fetch(key)}" unless File.file?(paths.fetch(key))
end

output = File.expand_path(options.fetch(:out))
repo = File.expand_path('../../../..', __dir__)
abort "output must be outside source tree: #{output}" if
  output == repo || output.start_with?(repo + File::SEPARATOR)
abort "output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(File.dirname(output))
Dir.mkdir(output)

source = File.join(__dir__, 'link_core_probe.c')
child_source = File.join(__dir__, 'stack_fail_probe.c')
reporter = File.expand_path('../host/DOSMARK.asm', __dir__)
tool_ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10

  rule native
    command = #{shell.call(paths.fetch(:clang))} --target=i386-pc-msdos -resource-dir #{shell.call(paths.fetch(:resource_dir))} -march=i386 #{options[:pthread] ? '-pthread -DTEST_PTHREAD' : ''} -fstack-protector-strong -fno-builtin -std=c11 -O2 -Wall -Wextra -Werror $in #{options[:pthread] ? '-lpthread' : ''} -o $out
    description = LINK $out with the Clang DOS32 driver

  rule reporter
    command = nasm -w+error -f bin $in -o $out
    description = AS $out

  build COREAPI.EXE: native #{tool_ninja_path.call(source)}
  build DOSMARK.COM: reporter #{tool_ninja_path.call(reporter)}
  build STKFAIL.EXE: native #{tool_ninja_path.call(child_source)}
  build coreapi: phony COREAPI.EXE STKFAIL.EXE DOSMARK.COM
NINJA

build_log = File.join(output, 'build.log')
status = nil
File.open(build_log, 'wb') do |log|
  status = system('ninja', '-C', output, '-v', 'coreapi', out: log, err: [:child, :out])
end
puts File.read(build_log)
abort 'could not build the Clang-driver DOS32 file API probe' unless status

drive_b = File.join(output, 'drive-b.img')
FileUtils.cp(paths.fetch(:boot_image), drive_b)

def expect_status(batch, command, expected)
  batch.concat([command, "IF ERRORLEVEL #{expected + 1} GOTO FAIL",
                "IF NOT ERRORLEVEL #{expected} GOTO FAIL"])
end

guest_runner = paths.fetch(:guest_runner)
%w[legacy doslfn].each do |lane|
  has_lfn = lane == 'doslfn'
  guest = File.join(output, lane)
  batch = ['SET TMP=A:', 'SET TEMP=A:', 'SET COMSPEC=A:\COMMAND.COM', 'SET TZ=EST5EDT']
  batch << 'DOSLFN' if has_lfn
  batch.concat(['SET LFN=Y', 'CWSDPMI -p', 'DOSMARK DOS32COREAPI_BEGIN'])
  expect_status(batch, has_lfn ? 'COREAPI LFN > COREAPI.OUT' : 'COREAPI > COREAPI.OUT', 37)
  expect_status(batch, 'STKFAIL > STACK.OUT', 134)
  batch.concat(['DOSMARK DOS32COREAPI_DONE', 'GOTO END', ':FAIL',
                'DOSMARK DOS32COREAPI_FAIL: unexpected status', ':END'])
  stages = {paths.fetch(:cwsdpmi) => 'CWSDPMI.EXE',
            File.join(output, 'DOSMARK.COM') => 'DOSMARK.COM',
            File.join(output, 'COREAPI.EXE') => 'COREAPI.EXE', File.join(output, 'STKFAIL.EXE') => 'STKFAIL.EXE'}
  stages[paths.fetch(:doslfn)] = 'DOSLFN.COM' if has_lfn
  qemu_name = "llvm-dos32-coreapi-#{lane}"
  guest_args = [
    'ruby', guest_runner, '--name', 'DOS32COREAPI', '--boot-image', paths.fetch(:boot_image),
    '--program', File.join(output, 'DOSMARK.COM'), '--out', guest, '--source', source,
    '--source', child_source, '--source', File.expand_path(__FILE__), '--source', reporter,
    '--cpu', '486', '--memory', '128', '--autoexec', batch.join('\\n'),
    '--extra-qemu=-name', "--extra-qemu=#{qemu_name}", '--extra-qemu=-drive',
    "--extra-qemu=format=raw,if=floppy,index=1,file=#{drive_b}",
    *stages.flat_map { |path, name| ['--stage', "#{path}=#{name}"] }
  ]
  guest_log = File.join(output, "guest-#{lane}.log")
  File.open(guest_log, 'wb') do |log|
    status = system(*guest_args, out: log, err: [:child, :out])
  end
  puts File.read(guest_log)
  abort "DOS guest failed: #{lane}" unless status

  result_path = File.join(guest, 'result.json')
  result = JSON.parse(File.read(result_path))
  serial = File.binread(File.join(guest, 'serial.log')).lines.map(&:chomp)
  expected_serial = %w[DOS32COREAPI_BEGIN DOS32COREAPI_DONE]
  unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
         result.fetch('qemu_exit_status').zero? && result.fetch('boot_image_unchanged') &&
         result.fetch('cpu') == '486' && result.fetch('memory_mb') == 128 &&
         serial == expected_serial
    abort "unexpected guest result for #{lane}: #{result.inspect}, serial=#{serial.inspect}"
  end

  image = File.join(guest, 'dos32coreapi.img')
  stdout = File.join(output, "stdout-#{lane}.txt")
  stdout_text, mcopy_status = Open3.capture2e('mcopy', '-i', image, '::COREAPI.OUT', stdout)
  abort "mcopy failed: #{stdout_text}" unless mcopy_status.success?
  expected_stdout = "DOS32 LINK CORE PASS\r\n"
  abort "unexpected program output for #{lane}: #{File.binread(stdout).inspect}" unless
    File.binread(stdout) == expected_stdout

  ps, ps_status = Open3.capture2e('ps', '-eo', 'args')
  abort "ps failed: #{ps}" unless ps_status.success?
  abort "owned QEMU process remains after #{lane}" if ps.lines.any? do |line|
    line.include?(qemu_name)
  end
  puts "PASS #{lane}: stack protection, math, wide strings, wall clock, drive cwd, clearerr, chmod and realpath"
end

clang_version, clang_status = Open3.capture2(paths.fetch(:clang), '--version')
abort "clang --version failed: #{clang_version}" unless clang_status.success?
manifest = {
  clang: {path: paths.fetch(:clang), version: clang_version.lines.first.chomp,
          sha256: sha256.call(paths.fetch(:clang))},
  resource_dir: paths.fetch(:resource_dir),
  sdk_inputs: %i[runtime builtins script loader crt].to_h do |key|
    [key, {path: paths.fetch(key), sha256: sha256.call(paths.fetch(key))}]
  end,
  pinned_inputs: PINS.to_h { |key, digest| [key, {path: paths.fetch(key), sha256: digest}] },
  fixture_sha256: {source: sha256.call(source), child: sha256.call(child_source), runner: sha256.call(__FILE__),
                   reporter: sha256.call(reporter)},
  lanes: %w[legacy doslfn].to_h do |lane|
    guest = File.join(output, lane)
    image = File.join(guest, 'dos32coreapi.img')
    [lane, {result_sha256: sha256.call(File.join(guest, 'result.json')),
            guest_image_sha256: sha256.call(image),
            stdout_sha256: sha256.call(File.join(output, "stdout-#{lane}.txt"))}]
  end
}
File.write(File.join(output, 'acceptance.json'), JSON.pretty_generate(manifest) + "\n")
puts "PASS DOS32 link core acceptance: legacy DTA and DOSLFN lanes"
