#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Build and format-check the native-FPU guest at both O0 and O1. Guest
# execution remains a separate operator-driven step through guest.rb.
require 'fileutils'
require 'optparse'
require 'open3'
require 'rbconfig'
require 'shellwords'

options = {
  toolchain: '/mnt/build/llvm/metachicken-llvm',
  sysroot: '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31',
  work_dir: '/mnt/build/llvm/nextstep-bringup/native-fpu-acceptance'
}
OptionParser.new do |parser|
  parser.banner = "usage: #{$PROGRAM_NAME} [--clang PATH] [--toolchain DIR] [--sysroot DIR] [--work-dir DIR] [--generate-only]"
  parser.on('--clang PATH', 'Compiler executable to validate') { |value| options[:clang] = value }
  parser.on('--toolchain DIR', 'Runtime resources and ld64.lld toolchain') { |value| options[:toolchain] = value }
  parser.on('--sysroot DIR', 'Original NeXTSTEP 3.1 SDK sysroot') { |value| options[:sysroot] = value }
  parser.on('--work-dir DIR', 'Generated build outputs') { |value| options[:work_dir] = value }
  parser.on('--generate-only') { options[:generate_only] = true }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?

toolchain = File.expand_path(options.fetch(:toolchain))
sysroot = File.expand_path(options.fetch(:sysroot))
work_dir = File.expand_path(options.fetch(:work_dir))
clang = File.expand_path(options[:clang] || File.join(toolchain, 'bin/clang'))
linker = File.join(toolchain, 'bin/ld64.lld')
runtime_clang = File.join(toolchain, 'bin/clang')
[clang, linker, runtime_clang].each do |path|
  abort "missing executable: #{path}" unless File.executable?(path)
end
resource_dir_output, resource_dir_status = Open3.capture2e(runtime_clang, '-print-resource-dir')
resource_dir = resource_dir_output.strip
source_dir = File.expand_path(__dir__)
guest_source = File.join(source_dir, 'native-fpu-guest.c')
abi_source = File.join(source_dir, 'nextstep-abi-oracle.s')
checker = File.expand_path('../check-static.rb', __dir__)

unless resource_dir_status.success? && File.directory?(resource_dir)
  abort "could not query Clang resource directory from #{runtime_clang}: #{resource_dir_output.strip}"
end
abort "missing SDK sysroot: #{sysroot}" unless File.directory?(sysroot)
[guest_source, abi_source, checker].each do |path|
  abort "missing input: #{path}" unless File.file?(path)
end

def shell_argument(value)
  Shellwords.escape(value).gsub('$', '$$')
end

def ninja_path(value)
  value.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def command(arguments)
  arguments.map { |argument| shell_argument(argument) }.join(' ')
end

common = [clang, '--target=m68k-next-nextstep', '-mcpu=M68040',
          '-Xclang', '-target-feature', '-Xclang', '+native-fpu',
          "--sysroot=#{sysroot}", "-resource-dir=#{resource_dir}",
          '--rtlib=compiler-rt', "-fuse-ld=#{linker}", '-std=gnu89',
          '-fno-builtin', '-fno-pic', '-fno-stack-protector',
          guest_source, abi_source]
FileUtils.mkdir_p(work_dir)
File.write(File.join(work_dir, 'build.ninja'), <<~NINJA)
  rule compile
    command = $invocation
    description = Compile NeXTSTEP native-FPU guest at O$level
  rule check-format
    command = $invocation > $out
    description = Check NeXTSTEP Mach-O format for $in
  build native-fpu-o0: compile #{ninja_path(guest_source)} #{ninja_path(abi_source)} | #{ninja_path(clang)} #{ninja_path(linker)}
    invocation = #{command(common + ['-O0', '-o', File.join(work_dir, 'native-fpu-o0')])}
    level = 0
  build native-fpu-o1: compile #{ninja_path(guest_source)} #{ninja_path(abi_source)} | #{ninja_path(clang)} #{ninja_path(linker)}
    invocation = #{command(common + ['-O1', '-o', File.join(work_dir, 'native-fpu-o1')])}
    level = 1
  build native-fpu-o0.format.json: check-format native-fpu-o0 | #{ninja_path(checker)}
    invocation = #{command([RbConfig.ruby, checker, '--allow-fvmlib', File.join(work_dir, 'native-fpu-o0')])}
  build native-fpu-o1.format.json: check-format native-fpu-o1 | #{ninja_path(checker)}
    invocation = #{command([RbConfig.ruby, checker, '--allow-fvmlib', File.join(work_dir, 'native-fpu-o1')])}
  build native-fpu: phony native-fpu-o0.format.json native-fpu-o1.format.json
  default native-fpu
NINJA

if options[:generate_only]
  puts File.join(work_dir, 'build.ninja')
  exit 0
end

exit 1 unless system('ninja', '-C', work_dir, 'native-fpu')
puts 'Both O0 and O1 NeXTSTEP executables passed the Mach-O format check.'
puts 'Run the executables in the pinned guest using llvm/utils/nextstep/guest.rb.'
