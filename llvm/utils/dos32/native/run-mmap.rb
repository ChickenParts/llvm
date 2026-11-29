#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'rbconfig'

abort 'Usage: run-mmap.rb MMAP_EXE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.size == 5
program, boot, dpmi, guest_runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
pins = {
  boot => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  dpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}
pins.each do |path, sha256|
  abort "Unexpected pinned input: #{path}" unless Digest::SHA256.file(path).hexdigest == sha256
end
abort 'Expected a DOS MZ executable' unless File.binread(program, 2) == 'MZ'
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)

reporter = File.expand_path('../host/DOSMARK.asm', __dir__)
ninja_path = reporter.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
  build DOSMARK.COM: reporter #{ninja_path}
NINJA
abort 'Building the DOS serial reporter failed' unless system('ninja', '-C', output, 'DOSMARK.COM')
marker = File.join(output, 'DOSMARK.COM')
fixture = File.expand_path('mmap_probe.c', __dir__)

[['positive', '', 0], ['guard-read', 'read', 4], ['guard-write', 'write', 6]].each do |lane, mode, fault|
  guest = File.join(output, lane)
  trace = File.join(output, "#{lane}.trace")
  batch = ['DOSMARK DOS32MMAP_BEGIN', 'CWSDPMI -p', "MMAP.EXE #{mode} > MMAP.OUT"]
  if mode.empty?
    batch.concat(['IF ERRORLEVEL 38 GOTO FAIL', 'IF NOT ERRORLEVEL 37 GOTO FAIL'])
  end
  batch.concat(['DOSMARK DOS32MMAP_DONE', 'GOTO END', ':FAIL',
                'DOSMARK DOS32MMAP_FAIL: mapping probe', ':END'])
  qemu = ['--extra-qemu=-name', "--extra-qemu=llvm-dos32-mmap-#{lane}"]
  qemu.concat(['--extra-qemu=-d', '--extra-qemu=int', '--extra-qemu=-D', "--extra-qemu=#{trace}"]) unless mode.empty?
  abort "DOS mapping guest failed: #{lane}" unless system(
    RbConfig.ruby, guest_runner, '--name', 'DOS32MMAP', '--cpu', '486',
    '--memory', '64', '--boot-image', boot, '--program', marker,
    '--stage', "#{program}=MMAP.EXE", '--stage', "#{dpmi}=CWSDPMI.EXE",
    '--source', fixture, '--out', guest, '--autoexec', batch.join('\\n'), *qemu
  )
  result = JSON.parse(File.read(File.join(guest, 'result.json')))
  unless result.values_at('finished', 'failure_lines', 'qemu_exit_status', 'boot_image_unchanged') == [true, [], 0, true]
    abort "DOS mapping guest did not finish: #{lane}"
  end
  screen_output = IO.popen(['mtype', '-i', File.join(guest, 'dos32mmap.img'), '::MMAP.OUT'], &:read)
  abort "Missing DOS mapping output: #{lane}" unless $?.success?
  File.write(File.join(guest, 'mmap.log'), screen_output)
  if mode.empty?
    abort 'Anonymous mapping checks failed' unless screen_output.include?("DOS32 MMAP PASS\r\n")
  else
    operation = mode.upcase
    address = screen_output[/DOS32 MMAP GUARD LINEAR ([0-9a-f]{8})/i, 1]
    unless address && screen_output.include?("DOS32 MMAP BEFORE GUARD #{operation}") &&
           !screen_output.include?("DOS32 MMAP GUARD #{operation} SUCCEEDED")
      abort "Guard #{mode} did not fault as expected"
    end
    code = format('%04x', fault)
    trap = File.foreach(trace).select { |line| line.match?(/\bv=0e\b.*\bcpl=3\b.*\bCR2=#{address}\s*$/i) }.last
    abort "No CPU page fault for guard #{mode} at #{address}" unless trap&.match?(/\be=#{code}\b/i)
    File.write(File.join(guest, 'guard-fault.log'), trap)
  end
  puts "PASS #{lane}"
end
