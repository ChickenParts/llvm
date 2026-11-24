#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require_relative 'guest-disk'

options = { memory: 128 }
OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb [--version-only] [--memory MB] CLANG_EXE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT'
  parser.on('--version-only', 'Check just the DOS-hosted executable and target') { options[:version_only] = true }
  parser.on('--memory MB', Integer, 'QEMU memory (default 128 MB)') { |value| options[:memory] = value }
  parser.parse!
  abort parser.banner unless ARGV.length == 5
end

clang, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)

def run!(*args)
  abort "Command failed: #{args.join(' ')}" unless system(*args)
end

# Use the established MS-DOS floppy runner for boot and serial acceptance.
# The compiler and its output need a separate writable FAT16 hard disk.
disk = File.join(output, 'work.img')
cylinders = 260
media = DOS32GuestDisk.format(disk, cylinders)
source = File.join(__dir__, 'probe.c')
mark_source = File.join(__dir__, 'DOSMARK.asm')
ninja_source = mark_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: nasm #{ninja_source}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')

compiler_hash = Digest::SHA256.file(clang).hexdigest
{ clang => 'CLANG.EXE', dpmi => 'CWSDPMI.EXE', source => 'PROBE.C' }.each do |path, name|
  run!('mcopy', '-i', media, path, "::#{name}")
end
abort 'Compiler changed during staging' unless compiler_hash == Digest::SHA256.file(clang).hexdigest

batch = [
  'A:\DOSMARK.COM DOS32HOST_BEGIN',
  'C:',
  'SET TMP=C:\\',
  'SET TEMP=C:\\',
  'CLANG --version > VERS.TXT',
  'IF ERRORLEVEL 1 GOTO VFAIL'
]
unless options[:version_only]
  batch.concat([
    'CLANG --target=i386-pc-msdosdjgpp -E -P PROBE.C -o PROBE.I',
    'IF ERRORLEVEL 1 GOTO EFAIL',
    'CLANG --target=i386-pc-msdosdjgpp -c PROBE.C -o PROBE.O',
    'IF ERRORLEVEL 1 GOTO CFAIL'
  ])
end
batch.concat([
  'A:\DOSMARK.COM DOS32HOST_DONE', 'GOTO END',
  ':VFAIL', 'A:\DOSMARK.COM DOS32HOST_FAIL: version', 'GOTO END',
  ':EFAIL', 'A:\DOSMARK.COM DOS32HOST_FAIL: preprocess', 'GOTO END',
  ':CFAIL', 'A:\DOSMARK.COM DOS32HOST_FAIL: compile',
  ':END'
])

guest = File.join(output, 'guest')
run!('ruby', runner, '--name', 'DOS32HOST', '--memory', options.fetch(:memory).to_s,
     '--boot-image', boot, '--program', File.join(output, 'DOSMARK.COM'), '--config', 'FILES=64',
     '--source', mark_source, '--source', source, '--out', guest,
     *DOS32GuestDisk.qemu_args(disk, cylinders),
     '--autoexec', batch.join('\n'))

result = JSON.parse(File.read(File.join(guest, 'result.json')))
abort 'Guest did not finish cleanly' unless result.fetch('finished') &&
                                            result.fetch('failure_lines').empty? &&
                                            result.fetch('qemu_exit_status').zero? &&
                                            result.fetch('boot_image_unchanged')
files = options[:version_only] ? %w[VERS.TXT] : %w[VERS.TXT PROBE.I PROBE.O]
files.each { |name| run!('mcopy', '-i', media, "::#{name}", File.join(output, name)) }
version = File.binread(File.join(output, 'VERS.TXT'))
abort "Unexpected version or default target:\n#{version}" unless
  version.match?(/^clang version \d/) && version.match?(/^Target: i[3-6]86-.*msdosdjgpp\s*$/)

unless options[:version_only]
  preprocessed = File.binread(File.join(output, 'PROBE.I'))
  abort 'Unexpected preprocessor output' unless preprocessed.match?(/int\s+dos32_host_probe\(void\)\s*\{\s*return\s+37;\s*\}/)
  object = File.binread(File.join(output, 'PROBE.O'))
  abort 'Expected an i386 COFF object defining the probe symbol' unless
    object.bytesize >= 20 && object.unpack1('v') == 0x14c && object.include?("_dos32_host_probe\0")
end

puts "Compiler SHA-256 #{compiler_hash}"
puts version
puts(options[:version_only] ? 'PASS DOS-hosted version' : 'PASS DOS-hosted version/preprocess/compile')
