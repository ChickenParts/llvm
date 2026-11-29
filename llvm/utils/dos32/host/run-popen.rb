#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require_relative 'guest-disk'

abort 'Usage: run-popen.rb POPNTEST.EXE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5
probe, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
memory = Integer(ENV.fetch('DOS32_SDK_MEMORY_MB', '128'), 10)
abort 'DOS32_SDK_MEMORY_MB must be positive' unless memory.positive?

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
{
  boot => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  dpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  runner => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}.each do |path, expected|
  abort "Unexpected SHA-256 for #{path}" unless sha256.call(path) == expected
end

abort "Expected a DOS MZ executable: #{probe}" unless File.binread(probe, 2) == 'MZ'

def run!(*args)
  abort "Command failed: #{args.join(' ')}" unless system(*args)
end

FileUtils.mkdir_p(File.dirname(output))
Dir.mkdir(output)
disk = File.join(output, 'popen.img')
cylinders = 760
media = DOS32GuestDisk.format(disk, cylinders, sectors_per_cluster: 16)
run!('mcopy', '-i', media, probe, '::/POPNTEST.EXE')

repo_root = File.expand_path('../../../..', __dir__)
probe_source = File.expand_path('../native/popen_probe.c', __dir__)
reporter_source = File.expand_path('DOSMARK.asm', __dir__)
source_paths = [
  probe_source, reporter_source, File.expand_path(__FILE__),
  File.join(repo_root, 'libc/src/stdio/dos/popen.cpp'),
  File.join(repo_root, 'libc/src/stdio/popen.h'),
  File.join(repo_root, 'libc/include/stdio.yaml'),
  File.join(repo_root, 'llvm/utils/dos32/native/CMakeLists.txt'),
  File.join(repo_root, 'llvm/docs/DOS32Parity.md')
]

escaped_reporter = reporter_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: nasm #{escaped_reporter}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')
run!('mcopy', '-i', media, File.join(output, 'DOSMARK.COM'), '::/DOSMARK.COM')

batch = [
  'SET COMSPEC=A:\COMMAND.COM', 'SET TMP=C:\MISSING_TMP',
  'SET TEMP=C:\MISSING_TEMP', 'SET LFN=Y',
  'DOSMARK DOS32POPEN_PRE_DPMI', 'CWSDPMI -p',
  'DOSMARK DOS32POPEN_POST_DPMI', 'C:',
  'DOSMARK DOS32POPEN_BEGIN',
  'DOSMARK DOS32POPEN_RUN',
  'IF NOT EXIST POPNTEST.EXE GOTO RFAIL',
  'DOSMARK DOS32POPEN_NORMAL',
  'POPNTEST.EXE > PARENT.OUT',
  'IF ERRORLEVEL 38 GOTO RFAIL', 'IF NOT ERRORLEVEL 37 GOTO RFAIL',
  'DOSMARK DOS32POPEN_ERROR',
  'SET COMSPEC=C:\MISSING.COM',
  'POPNTEST.EXE --exec-fail > ERROR.OUT',
  'IF ERRORLEVEL 38 GOTO EFAIL', 'IF NOT ERRORLEVEL 37 GOTO EFAIL',
  'DOSMARK DOS32POPEN_DONE', 'GOTO END',
  ':RFAIL', 'DOSMARK DOS32POPEN_FAIL: normal run', 'GOTO END',
  ':EFAIL', 'DOSMARK DOS32POPEN_FAIL: launch cleanup', ':END'
]

guest = File.join(output, 'guest')
run!('ruby', runner, '--name', 'DOS32POPEN', '--cpu', '486', '--memory', memory.to_s,
     '--config', 'FILES=64', '--boot-image', boot,
     '--program', File.join(output, 'DOSMARK.COM'), '--out', guest,
     '--stage', "#{dpmi}=CWSDPMI.EXE",
     *source_paths.flat_map { |path| ['--source', path] },
     *DOS32GuestDisk.qemu_args(disk, cylinders),
     '--extra-qemu=-name', '--extra-qemu=llvm-dos32-popen-acceptance',
     '--autoexec', batch.join('\n'))

result = JSON.parse(File.read(File.join(guest, 'result.json')))
markers = %w[PRE_DPMI POST_DPMI BEGIN RUN NORMAL ERROR DONE].map do |suffix|
  "DOS32POPEN_#{suffix}"
end
serial_lines = File.binread(File.join(guest, 'serial.log')).lines.map(&:chomp)
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status').zero? && result.fetch('boot_image_unchanged') &&
       result.fetch('cpu') == '486' && result.fetch('memory_mb') == memory &&
       serial_lines == markers
  abort 'DOS32 popen guest did not complete its acceptance sequence'
end

%w[POPNTEST.EXE PARENT.OUT ERROR.OUT].each do |name|
  run!('mcopy', '-i', media, "::/#{name}", File.join(output, name))
end
abort 'Guest program differs from the Linux-hosted Clang build' unless
  File.binread(File.join(output, 'POPNTEST.EXE'), 2) == 'MZ' &&
  sha256.call(File.join(output, 'POPNTEST.EXE')) == sha256.call(probe)

parent_output = File.binread(File.join(output, 'PARENT.OUT'))
['DOS32 POPEN PARENT BEFORE', 'DOS32 POPEN STDIN PASS',
 'DOS32 POPEN PARENT AFTER'].each do |text|
  abort "Missing parent output marker: #{text}" unless parent_output.include?(text)
end
abort 'Read-mode shell output escaped its spool file' if parent_output.include?('DOS32 POPEN READ PASS')
status_match = parent_output.match(/DOS32 POPEN STATUS ([0-9A-F]{4})\r\n/)
abort 'Missing normalized pclose status' unless status_match

error_output = File.binread(File.join(output, 'ERROR.OUT'))
unless error_output == "DOS32 POPEN ERROR STDOUT RESTORED\r\nDOS32 POPEN ERROR CLEANUP PASS\r\n"
  abort 'Unexpected stdout or cleanup result after a failed shell launch'
end

revision, revision_status = Open3.capture2('git', '-C', repo_root, 'rev-parse', 'HEAD')
abort 'Could not identify the LLVM source revision' unless revision_status.success?
acceptance = {
  llvm_source_revision: revision.strip,
  linux_clang_program: probe,
  linux_clang_program_sha256: sha256.call(probe),
  boot_image_sha256: sha256.call(boot),
  cwsdpmi_sha256: sha256.call(dpmi),
  guest_runner_sha256: sha256.call(runner),
  source_hashes: result.fetch('source_hashes'),
  pclose_wait_status_hex: status_match[1],
  output_sha256: {
    parent: sha256.call(File.join(output, 'PARENT.OUT')),
    failed_launch: sha256.call(File.join(output, 'ERROR.OUT'))
  }
}
File.write(File.join(output, 'acceptance.json'), JSON.pretty_generate(acceptance) + "\n")
puts "PASS Linux-hosted Clang DOS image, synchronous popen/pclose, shell status #{status_match[1]}, descriptor restore, and spool cleanup"
