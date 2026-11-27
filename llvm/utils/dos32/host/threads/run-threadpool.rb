#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'digest'
require_relative '../guest-disk'

PINS = {
  boot_image: '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi: 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}.freeze

abort 'Usage: run-threadpool.rb TPPOOL.EXE BOOT_IMAGE CWSDPMI.EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5
program, boot, cwsdpmi, guest_runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
abort "Missing DOS guest: #{program}" unless File.file?(program)

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = { boot_image: boot, cwsdpmi: cwsdpmi, guest_runner: guest_runner }.fetch(key)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

FileUtils.mkdir_p(output)
File.write(File.join(output, '.dos32-host-threadpool'), "LLVM DOS32 ThreadPool guest\n")
disk = File.join(output, 'threadpool.img')
cylinders = 130
media = DOS32GuestDisk.format(disk, cylinders)

def run!(*command)
  abort "Command failed: #{command.join(' ')}" unless system(*command)
end

run!('mcopy', '-i', media, program, '::TPPOOL.EXE')
reporter_source = File.expand_path('../DOSMARK.asm', __dir__)
ninja_path = reporter_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build DOSMARK.COM: nasm #{ninja_path}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')

batch = [
  'DOSMARK DOS32LLVMTHREADPOOL_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p',
  'C:', 'TPPOOL > THREADS.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
  'IF NOT ERRORLEVEL 37 GOTO FAIL', 'A:\DOSMARK DOS32LLVMTHREADPOOL_DONE', 'GOTO END',
  ':FAIL', 'A:\DOSMARK DOS32LLVMTHREADPOOL_FAIL: unexpected exit status', ':END'
]
guest = File.join(output, 'guest')
command = [
  'ruby', guest_runner, '--name', 'DOS32LLVMTHREADPOOL', '--boot-image', boot,
  '--program', File.join(output, 'DOSMARK.COM'), '--out', guest, '--memory', '128',
  '--cpu', '486', '--stage', "#{cwsdpmi}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  *DOS32GuestDisk.qemu_args(disk, cylinders), '--autoexec', batch.join('\\n'),
  '--source', program, '--source', reporter_source, '--source', File.expand_path(__FILE__)
]
run!(*command)

result = JSON.parse(File.read(File.join(guest, 'result.json')))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status').zero? && result.fetch('boot_image_unchanged')
  abort "incomplete DOS guest acceptance: #{File.join(guest, 'result.json')}"
end

output_path = File.join(output, 'THREADS.OUT')
run!('mcopy', '-i', media, '::THREADS.OUT', output_path)
unless File.binread(output_path) == "DOS32 LLVM THREADPOOL PASS\r\n"
  abort "DOS ThreadPool workload output differs: #{output_path}"
end

puts 'PASS DOS32 LLVM ThreadPool two-worker guest'
