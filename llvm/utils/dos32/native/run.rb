#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'

abort 'Usage: run.rb NATIVE_EXE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5
program, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
child = File.realpath('CHILD.EXE', File.dirname(program))
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)

# Read the DOS-declared resident image length and confirm that this fixture
# exercises an overlay larger than conventional memory.
bytes = File.size(program)
magic, last_page, pages = File.binread(program, 6).unpack('v3')
resident_bytes = (pages - 1) * 512 + (last_page.zero? ? 512 : last_page)
unless magic == 0x5a4d && resident_bytes.positive? && resident_bytes < 65_536 &&
       bytes - resident_bytes > 1_048_576
  abort 'Expected a small MZ loader and an overlay larger than 1 MB'
end

# Keep the reporter independent of the runtime under test, including the
# no-provider case. Rename the EXE to test discovery through the DOS pathname.
exe = File.join(output, 'DOSRUN.EXE')
truncated = File.join(output, 'SHORT.EXE')
FileUtils.cp(program, exe)
FileUtils.cp(program, truncated)
File.truncate(truncated, bytes - 1)
marker_source = File.expand_path('../host/DOSMARK.asm', __dir__)
ninja_source = marker_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule reporter
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: reporter #{ninja_source}
NINJA
abort 'Building the DOS serial reporter failed' unless system('ninja', '-C', output, 'DOSMARK.COM')
reporter = File.join(output, 'DOSMARK.COM')

alphabet = ('A'..'Z').to_a.join
line = ''.ljust(4096 + 97, alphabet)
stdout = ("A\r\n\x1a\x00B".b * 2) + "Hello from LLVM libc on DOS32\r\n#{line}\r\n"
data = Array.new(8192 + 37) { |index| (index * 29 + index / 257) & 0xff }.pack('C*')
lanes = [
  ['no-provider', exe, false, '', 125, ''],
  ['cwsdpmi', exe, true, '', 37, stdout],
  ['cwsdpmi-arguments', exe, true, ' alpha "two words" "" C:\DATA\FILE', 37, stdout],
  ['truncated', truncated, true, '', 126, '']
]
lanes.each do |lane, guest_exe, provider, arguments, status, expected|
  guest = File.join(output, lane)
  batch = ['DOSMARK DOS32NATIVE_BEGIN']
  stages = ['--stage', "#{reporter}=DOSMARK.COM"]
  if provider
    batch.concat(['SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p'])
    stages.concat(['--stage', "#{dpmi}=CWSDPMI.EXE"])
  end
  if status == 37
    batch << 'SET LLVM_DOS_CHILD=INHERITED'
    stages.concat(['--stage', "#{child}=CHILD.EXE"])
  end
  batch.concat([
    "SET LLVM_DOS_TEST=#{arguments.empty? ? 'EMPTY' : 'QUOTED'}",
    "#{File.basename(guest_exe, '.EXE')}#{arguments} > OUTPUT.TXT",
    "IF ERRORLEVEL #{status + 1} GOTO FAIL",
    "IF NOT ERRORLEVEL #{status} GOTO FAIL",
    'DOSMARK DOS32NATIVE_DONE', 'GOTO END',
    ':FAIL', "DOSMARK DOS32NATIVE_FAIL: expected status #{status}",
    ':END'
  ])
  abort "Guest run failed: #{lane}" unless system(
    'ruby', runner, '--name', 'DOS32NATIVE', '--send-keys', '--boot-image', boot,
    '--program', guest_exe, *stages, '--source', File.join(__dir__, 'probe.c'),
    '--out', guest, '--autoexec', batch.join('\n')
  )
  result = JSON.parse(File.read(File.join(guest, 'result.json')))
  unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
         result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
    abort "Incomplete guest acceptance: #{lane}"
  end

  output_file = File.join(guest, 'OUTPUT.TXT')
  image = File.join(guest, 'dos32native.img')
  abort "Extracting stdout failed: #{lane}" unless system('mcopy', '-i', image, '::OUTPUT.TXT', output_file)
  abort "Unexpected DOS stdout: #{lane}" unless File.binread(output_file) == expected
  if status == 37
    data_file = File.join(guest, 'DATA.BIN')
    abort "Extracting binary output failed: #{lane}" unless system('mcopy', '-i', image, '::DATA.BIN', data_file)
    abort "Unexpected DOS binary output: #{lane}" unless File.binread(data_file) == data
  end
  puts "PASS #{lane}: exit status #{status} and stdout"
end
