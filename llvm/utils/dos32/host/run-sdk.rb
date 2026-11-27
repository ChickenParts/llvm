#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'
require_relative 'guest-disk'

abort 'Usage: run-sdk.rb PACKAGE_DIR BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5
package, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
memory = Integer(ENV.fetch('DOS32_SDK_MEMORY_MB', '256'), 10)
abort 'DOS32_SDK_MEMORY_MB must be a positive integer' unless memory.positive?

files = %w[CLANG.EXE CLANGXX.EXE LLD.EXE LLVM-AR.EXE HDRS.OVL].map { |name| File.join(package, name) }
directories = %w[HDRS SDK].map { |name| File.join(package, name) }
abort 'Expected a complete DOS32 SDK package' unless files.all? { |path| File.file?(path) } &&
                                                        directories.all? { |path| File.directory?(path) }

def run!(*args)
  abort "Command failed: #{args.join(' ')}" unless system(*args)
end

FileUtils.mkdir_p(output)
disk = File.join(output, 'sdk.img')
# The native Clang and LLD executables are large. Keep the disk within DOS
# 6.22's CHS range and use 8 KB clusters to stay within FAT16's cluster cap.
cylinders = 760
media = DOS32GuestDisk.format(disk, cylinders, sectors_per_cluster: 16)
run!('mcopy', '-i', media, '-s', *files, *directories, '::')

sources = {
  'FIRST.C' => "int first(void) { return 19; }\n",
  'SECOND.C' => "int second(void) { return 23; }\n",
  'CHECK.CPP' => <<~CPP
    #include <cstdio>
    #include <string>
    extern "C" int first(void);
    extern "C" int second(void);
    int main() {
      std::string result = "archive";
      result += "-linked";
      if (first() + second() != 42 || result != "archive-linked")
        return 1;
      return std::puts(result.c_str()) < 0 ? 2 : 37;
    }
  CPP
}
source_paths = sources.map do |name, contents|
  path = File.join(output, name)
  File.write(path, contents)
  path
end
run!('mcopy', '-i', media, *source_paths, '::')

reporter_source = File.join(__dir__, 'DOSMARK.asm')
escaped_source = reporter_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: nasm #{escaped_source}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')

flags = '-resource-dir C:\SDK -ivfsoverlay C:\HDRS.OVL'
batch = [
  'DOSMARK DOSSDK_BEGIN', 'CWSDPMI -p', 'C:', 'SET TMP=C:\\', 'SET TEMP=C:\\',
  'A:\DOSMARK DOSSDK_COMPILE',
  "CLANG.EXE -x c #{flags} -c FIRST.C SECOND.C",
  'IF ERRORLEVEL 1 GOTO CFAIL', 'IF NOT EXIST FIRST.O GOTO CFAIL',
  'IF NOT EXIST SECOND.O GOTO CFAIL',
  'A:\DOSMARK DOSSDK_ARCHIVE',
  'LLVM-AR.EXE rcs PARTS.A FIRST.O', 'IF ERRORLEVEL 1 GOTO AFAIL',
  'LLVM-AR.EXE rcs PARTS.A SECOND.O', 'IF ERRORLEVEL 1 GOTO AFAIL',
  'LLVM-AR.EXE t PARTS.A > MEMBERS.TXT', 'IF ERRORLEVEL 1 GOTO AFAIL',
  'A:\DOSMARK DOSSDK_LINK',
  "CLANGXX.EXE #{flags} CHECK.CPP PARTS.A -o CHECK.EXE",
  'IF ERRORLEVEL 1 GOTO LFAIL', 'IF NOT EXIST CHECK.EXE GOTO LFAIL',
  'A:\DOSMARK DOSSDK_RUN', 'CHECK.EXE > OUTPUT.TXT',
  'IF ERRORLEVEL 38 GOTO RFAIL', 'IF NOT ERRORLEVEL 37 GOTO RFAIL',
  'A:\DOSMARK DOSSDK_DONE', 'GOTO END',
  ':CFAIL', 'A:\DOSMARK DOSSDK_FAIL: compile', 'GOTO END',
  ':AFAIL', 'A:\DOSMARK DOSSDK_FAIL: archive', 'GOTO END',
  ':LFAIL', 'A:\DOSMARK DOSSDK_FAIL: link', 'GOTO END',
  ':RFAIL', 'A:\DOSMARK DOSSDK_FAIL: run', ':END'
]
guest = File.join(output, 'guest')
run!('ruby', runner, '--name', 'DOSSDK', '--memory', memory.to_s, '--config', 'FILES=64',
     '--boot-image', boot, '--program', File.join(output, 'DOSMARK.COM'),
     '--stage', "#{dpmi}=CWSDPMI.EXE", '--out', guest,
     *([reporter_source] + source_paths).flat_map { |path| ['--source', path] },
     *DOS32GuestDisk.qemu_args(disk, cylinders),
     '--autoexec', batch.join('\n'))

result = JSON.parse(File.read(File.join(guest, 'result.json')))
abort 'Guest did not finish cleanly' unless result.fetch('finished') &&
                                            result.fetch('failure_lines').empty? &&
                                            result.fetch('qemu_exit_status').zero? &&
                                            result.fetch('boot_image_unchanged')
%w[PARTS.A MEMBERS.TXT CHECK.EXE OUTPUT.TXT].each do |name|
  run!('mcopy', '-i', media, "::#{name}", File.join(output, name))
end
members = File.binread(File.join(output, 'MEMBERS.TXT')).lines.map { |line| line.strip.upcase }
abort "Unexpected archive members: #{members.inspect}" unless members == %w[FIRST.O SECOND.O]
abort 'Unexpected program output' unless File.binread(File.join(output, 'OUTPUT.TXT')) == "archive-linked\r\n"
puts 'PASS DOS-hosted C and C++ compilation, LLVM archive creation and indexing, LLD linking, and execution'
