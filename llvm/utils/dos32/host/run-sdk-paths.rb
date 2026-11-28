#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require_relative 'guest-disk'

doslfn = nil
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: run-sdk-paths.rb [--doslfn DOSLFN_COM] PACKAGE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT'
  opts.on('--doslfn PATH', 'Use DOSLFN 0.41f and genuine long paths') { |path| doslfn = File.realpath(path) }
end
parser.parse!
abort parser.to_s unless ARGV.length == 5
package, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
memory = Integer(ENV.fetch('DOS32_SDK_MEMORY_MB', '512'), 10)
abort 'DOS32_SDK_MEMORY_MB must be a positive integer' unless memory.positive?

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
pins = {
  boot => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  dpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  runner => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}
pins[doslfn] = 'bbc8347e95bdf5df6a9d226bd66a009fbc9003cce86b786b7c738e406f223251' if doslfn
pins.each { |path, hash| abort "Unexpected SHA-256 for #{path}" unless sha256.call(path) == hash }

def run!(*args)
  abort "Command failed: #{args.join(' ')}" unless system(*args)
end

Dir.mkdir(output)
fixture_dir = File.join(output, 'inputs')
Dir.mkdir(fixture_dir)
disk = File.join(output, 'sdk.img')
cylinders = 760
media = DOS32GuestDisk.format(disk, cylinders, sectors_per_cluster: 16)
package_files = %w[CLANG.EXE CLANGXX.EXE LLD.EXE LLVM-AR.EXE HDRS.OVL HDRS SDK]
run!('mcopy', '-i', media, '-s', *package_files.map { |name| File.join(package, name) }, '::')

source_dir, binary_dir = doslfn ? ['Long source directory', 'Long output directory'] : %w[SRC BIN]
c_source, cxx_source = doslfn ? ['First signal program.c', 'Second signal program.cpp'] : %w[CHECK.C CHECK.CPP]
c_binary, cxx_binary = doslfn ? ['Native C fixture.exe', 'Native CXX fixture.exe'] : %w[CHECKC.EXE CHECKXX.EXE]
c_guest_path, cxx_guest_path = [c_binary, cxx_binary].map do |name|
  ['C:', binary_dir, name].join('\\').dump
end
run!('mmd', '-i', media, "::/#{source_dir}", "::/#{binary_dir}")

fixtures = {
  "#{source_dir}/#{c_source}" => <<~C,
    #include <signal.h>
    #include <stdio.h>
    static volatile sig_atomic_t seen;
    static void record(int signum) { seen = signum; }
    int main(void) {
      if (signal(SIGTERM, record) != SIG_DFL || raise(SIGTERM) || seen != SIGTERM)
        return 1;
      return puts("DOSHOSTPATH C PASS") < 0 ? 2 : 37;
    }
  C
  "#{source_dir}/#{cxx_source}" => <<~CPP,
    #include <cstdio>
    #include <csignal>
    #include <string>
    static volatile std::sig_atomic_t seen;
    static void record(int signum) { seen = signum; }
    int main() {
      if (std::signal(SIGINT, record) != SIG_DFL ||
          std::raise(SIGINT) || seen != SIGINT)
        return 1;
      std::string message = "DOSHOSTPATH";
      message += " CXX PASS";
      return std::puts(message.c_str()) < 0 ? 2 : 37;
    }
  CPP
  'LAUNCH.C' => <<~C
    extern int __llvm_libc_dos_exec_wait(const char *, const char *);
    int main(void) {
      if (__llvm_libc_dos_exec_wait(#{c_guest_path}, "") != 37)
        return 41;
      if (__llvm_libc_dos_exec_wait(#{cxx_guest_path}, "") != 37)
        return 42;
      return 37;
    }
  C
}
flags = "-resource-dir C:/SDK\n-ivfsoverlay C:/HDRS.OVL\n"
fixtures['C.RSP'] = flags + %(-x c -std=c23 "C:/#{source_dir}/#{c_source}" -o "C:/#{binary_dir}/#{c_binary}"\n)
fixtures['CXX.RSP'] = flags + %(-std=c++17 "C:/#{source_dir}/#{cxx_source}" -o "C:/#{binary_dir}/#{cxx_binary}"\n)
fixtures['LAUNCH.RSP'] = flags + "-x c -std=c23 LAUNCH.C -o LAUNCH.EXE\n"
source_paths = fixtures.map do |name, contents|
  path = File.join(fixture_dir, name)
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, contents.gsub("\n", "\r\n"))
  run!('mcopy', '-i', media, path, "::/#{name}")
  path
end

reporter_source = File.join(__dir__, 'DOSMARK.asm')
escaped_source = reporter_source.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: nasm #{escaped_source}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')

batch = ['DOSMARK DOSHOSTPATH_BEGIN']
batch << 'DOSLFN' if doslfn
batch.concat([
  'SET LFN=Y', 'CWSDPMI -p', 'C:', 'SET TMP=C:\\', 'SET TEMP=C:\\',
  'A:\DOSMARK DOSHOSTPATH_C', 'CLANG.EXE @C.RSP', 'IF ERRORLEVEL 1 GOTO CFAIL',
  'A:\DOSMARK DOSHOSTPATH_CXX', 'CLANGXX.EXE @CXX.RSP', 'IF ERRORLEVEL 1 GOTO XFAIL',
  'A:\DOSMARK DOSHOSTPATH_RUN', 'CLANG.EXE @LAUNCH.RSP', 'IF ERRORLEVEL 1 GOTO AFAIL',
  'LAUNCH.EXE > OUTPUT.TXT', 'IF ERRORLEVEL 38 GOTO RFAIL', 'IF NOT ERRORLEVEL 37 GOTO RFAIL',
  'A:\DOSMARK DOSHOSTPATH_DONE', 'GOTO END',
  ':CFAIL', 'A:\DOSMARK DOSHOSTPATH_FAIL: C build', 'GOTO END',
  ':XFAIL', 'A:\DOSMARK DOSHOSTPATH_FAIL: C++ build', 'GOTO END',
  ':AFAIL', 'A:\DOSMARK DOSHOSTPATH_FAIL: launcher build', 'GOTO END',
  ':RFAIL', 'A:\DOSMARK DOSHOSTPATH_FAIL: child status', ':END'
])
guest = File.join(output, 'guest')
mode = doslfn ? 'doslfn' : 'plain'
stages = ['--stage', "#{dpmi}=CWSDPMI.EXE"]
stages.concat(['--stage', "#{doslfn}=DOSLFN.COM"]) if doslfn
run!('ruby', runner, '--name', 'DOSHOSTPATH', '--cpu', '486', '--memory', memory.to_s, '--config', 'FILES=64',
     '--boot-image', boot, '--program', File.join(output, 'DOSMARK.COM'), '--out', guest,
     *stages, *source_paths.flat_map { |path| ['--source', path] },
     *DOS32GuestDisk.qemu_args(disk, cylinders), '--extra-qemu=-name', "--extra-qemu=llvm-dos32-sdk-#{mode}",
     '--autoexec', batch.join('\n'))

result = JSON.parse(File.read(File.join(guest, 'result.json')))
markers = %w[BEGIN C CXX RUN DONE].map { |suffix| "DOSHOSTPATH_#{suffix}" }
abort 'Guest did not finish cleanly' unless result.fetch('finished') &&
  result.fetch('failure_lines').empty? && result.fetch('qemu_exit_status').zero? &&
  result.fetch('boot_image_unchanged') && result.fetch('cpu') == '486' &&
  result.fetch('memory_mb') == memory && File.binread(File.join(guest, 'serial.log')).lines.map(&:chomp) == markers

[c_binary, cxx_binary].each do |name|
  path = File.join(output, name)
  run!('mcopy', '-i', media, "::/#{binary_dir}/#{name}", path)
  abort "Expected a native MZ executable: #{name}" unless File.binread(path, 2) == 'MZ'
end
run!('mcopy', '-i', media, '::/OUTPUT.TXT', File.join(output, 'OUTPUT.TXT'))
abort 'Unexpected C/C++ program stdout' unless File.binread(File.join(output, 'OUTPUT.TXT')) ==
  "DOSHOSTPATH C PASS\r\nDOSHOSTPATH CXX PASS\r\n"

puts "PASS #{mode}: DOS-hosted C and C++ compile, LLD link, and execute using the packaged SDK"
