#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Build and inspect the static smoke test. Guest execution is a separate gate.
require 'fileutils'
require 'optparse'
require 'rbconfig'
require 'shellwords'

options = {toolchain: '/mnt/build/llvm/metachicken-llvm',
           work_dir: '/mnt/build/llvm/nextstep-bringup/static'}
OptionParser.new do |parser|
  parser.banner = "usage: #{$PROGRAM_NAME} [--toolchain DIR] [--work-dir DIR] [--generate-only]"
  parser.on('--toolchain DIR') { |value| options[:toolchain] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--generate-only') { options[:generate_only] = true }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
toolchain = File.expand_path(options.fetch(:toolchain))
work_dir = File.expand_path(options.fetch(:work_dir))
tools = %w[clang llvm-mc ld64.lld].to_h do |name|
  path = File.join(toolchain, 'bin', name)
  abort "missing executable: #{path}" unless File.executable?(path)
  [name, path]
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

source = File.expand_path(__dir__)
compile = command([tools.fetch('clang'), '--target=m68k-unknown-unknown-macho',
                   '-mcpu=M68040', '-ffreestanding', '-fno-stack-protector',
                   '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
                   '-fno-pic', '-O2', '-c', File.join(source, 'smoke.c'),
                   '-o', 'smoke.o'])
assemble = command([tools.fetch('llvm-mc'), '--triple=m68k-unknown-unknown-macho',
                    '--mcpu=M68040', '--filetype=obj', File.join(source, 'start.s'),
                    '-o', 'start.o'])
link = command([tools.fetch('ld64.lld'), '-arch', 'm68k', '-static', '-e', '_start',
                '-o', 'smoke', 'start.o', 'smoke.o'])
check = command([RbConfig.ruby, File.join(source, 'check-static.rb'), 'smoke'])
FileUtils.mkdir_p(work_dir)
File.write(File.join(work_dir, 'build.ninja'), <<~NINJA)
  rule compile
    command = #{compile}
  rule assemble
    command = #{assemble}
  rule link
    command = #{link}
  rule check
    command = #{check} > smoke.format.json
  build smoke.o: compile #{ninja_path(File.join(source, 'smoke.c'))} | #{ninja_path(tools.fetch('clang'))}
  build start.o: assemble #{ninja_path(File.join(source, 'start.s'))} | #{ninja_path(tools.fetch('llvm-mc'))}
  build smoke: link start.o smoke.o | #{ninja_path(tools.fetch('ld64.lld'))}
  build smoke.format.json: check smoke | #{ninja_path(File.join(source, 'check-static.rb'))}
  build nextstep-static: phony smoke.format.json
  default nextstep-static
NINJA
if options[:generate_only]
  puts File.join(work_dir, 'build.ninja')
  exit 0
end
exit 1 unless system('ninja', '-C', work_dir, 'nextstep-static')
puts File.read(File.join(work_dir, 'smoke.format.json'))
puts 'Format gate passed. Guest marker and exit status still require execution.'
