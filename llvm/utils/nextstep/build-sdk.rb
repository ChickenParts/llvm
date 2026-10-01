#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Use a locally supplied original SDK; never construct a substitute runtime.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'rbconfig'
require 'shellwords'

options = {toolchain: '/mnt/build/llvm/metachicken-llvm',
           work_dir: '/mnt/build/llvm/nextstep-bringup/sdk',
           language: 'c'}
OptionParser.new do |parser|
  parser.banner = "usage: #{$PROGRAM_NAME} --sysroot DIR [--runtime-file FILE] [--toolchain DIR] [--work-dir DIR] [--language c|objc] [--generate-only]"
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--toolchain DIR') { |value| options[:toolchain] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--language LANG', %w[c objc], 'Smoke language: c or objc (default: c)') { |value| options[:language] = value }
  parser.on('--runtime-file FILE', 'Use an original MH_FVMLIB instead of the SDK host archive') { |value| options[:runtime_file] = File.expand_path(value) }
  parser.on('--generate-only') { options[:generate_only] = true }
  parser.on('--manifest-only', 'Refresh sdk-inputs.json without rebuilding') { options[:manifest_only] = true }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
abort 'an original NeXT SDK --sysroot is required' unless options[:sysroot]
sysroot = File.expand_path(options.fetch(:sysroot))
toolchain = File.expand_path(options.fetch(:toolchain))
work_dir = File.expand_path(options.fetch(:work_dir))
clang = File.join(toolchain, 'bin/clang')
linker = File.join(toolchain, 'bin/ld64.lld')
[clang, linker].each { |path| abort "missing executable: #{path}" unless File.executable?(path) }
source_dir = File.expand_path(__dir__)
source = File.join(source_dir, options[:language] == 'objc' ? 'smoke-sdk.m' : 'smoke-sdk.c')
include_dir = File.join(sysroot, 'usr/include')
sdk_headers = Dir.glob(File.join(include_dir, '**', '*')).select do |path|
  File.file?(path)
end
required_header_dirs = [File.join(include_dir, 'ansi'), include_dir]
required_headers = %w[stdio.h stdlib.h string.h]
missing_headers = required_headers.reject do |name|
  required_header_dirs.any? { |dir| File.file?(File.join(dir, name)) }
end
unless missing_headers.empty?
  abort "missing original SDK headers: #{missing_headers.join(', ')} in #{required_header_dirs.join(' or ')}"
end
if options[:language] == 'objc'
  objc_header = File.join(include_dir, 'objc/Object.h')
  abort "missing original SDK header: #{objc_header}" unless File.file?(objc_header)
end

sdk_library_dirs = [File.join(sysroot, 'usr/lib'), File.join(sysroot, 'lib')]
sdk_library_dir = sdk_library_dirs.find do |dir|
  File.file?(File.join(dir, 'crt0.o')) &&
    (options[:runtime_file] || File.file?(File.join(dir, 'libsys_s.a')))
end
unless sdk_library_dir
  expected = options[:runtime_file] ? 'crt0.o' : 'crt0.o and libsys_s.a'
  abort "missing original SDK library inputs: #{expected} in #{sdk_library_dirs.join(' or ')}"
end
startup = File.join(sdk_library_dir, 'crt0.o')
runtime = options[:runtime_file] || File.join(sdk_library_dir, 'libsys_s.a')
inputs = (sdk_headers + [startup, runtime]).uniq
[startup, runtime, source].each do |path|
  abort "missing original SDK input: #{path}" unless File.file?(path)
end

def command(arguments)
  arguments.map { |argument| Shellwords.escape(argument).gsub('$', '$$') }.join(' ')
end
def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

common = [clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}",
          '-mcpu=M68040', '-fno-stack-protector', '-fno-unwind-tables',
          '-fno-asynchronous-unwind-tables', '-fno-pic', '-fno-builtin', '-O2']
compile = command(common + ['-MD', '-MF', 'smoke-sdk.d', '-c', source,
                            '-o', 'smoke-sdk.o'])
runtime_args = options[:runtime_file] ? ['-nodefaultlibs', options[:runtime_file]] : []
link = command(common + ['-fuse-ld=lld', 'smoke-sdk.o'] + runtime_args + ['-o', 'smoke-sdk'])
check = command([RbConfig.ruby, File.join(source_dir, 'check-static.rb'), '--allow-fvmlib', 'smoke-sdk'])
FileUtils.mkdir_p(work_dir)
manifest_path = File.join(work_dir, 'sdk-inputs.json')
manifest = {
  sysroot: sysroot,
  language: options[:language],
  inputs: inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] },
  source: {path: source, sha256: Digest::SHA256.file(source).hexdigest},
  toolchain: {
    path: toolchain,
    binaries: [clang, linker].to_h do |path|
      [path, Digest::SHA256.file(path).hexdigest]
    end
  },
  guest_execution: 'not checked'
}
temporary_manifest = "#{manifest_path}.#{Process.pid}.tmp"
File.write(temporary_manifest, JSON.pretty_generate(manifest) + "\n")
File.rename(temporary_manifest, manifest_path)
if options[:manifest_only]
  puts manifest_path
  exit 0
end

generator = File.join(source_dir, 'build-sdk.rb')
manifest_args = [RbConfig.ruby, generator, '--sysroot', sysroot,
                 '--toolchain', toolchain, '--work-dir', work_dir,
                 '--language', options[:language]]
manifest_args += ['--runtime-file', runtime] if options[:runtime_file]
manifest_command = command(manifest_args + ['--manifest-only'])
manifest_inputs = ([source, generator, clang, linker] + inputs).uniq
File.write(File.join(work_dir, 'build.ninja'), <<~NINJA)
  rule compile
    command = #{compile}
    depfile = smoke-sdk.d
    deps = gcc
  rule link
    command = #{link}
  rule check
    command = #{check} > smoke-sdk.format.json
  rule manifest
    command = #{manifest_command}
    description = Refresh SDK input hashes
  build smoke-sdk.o: compile #{ninja_path(source)} | #{ninja_path(clang)}
  build smoke-sdk: link smoke-sdk.o | #{([clang, linker, startup, runtime].map { |path| ninja_path(path) }.join(' '))}
  build smoke-sdk.format.json: check smoke-sdk | #{ninja_path(File.join(source_dir, 'check-static.rb'))}
  build sdk-manifest-force: phony
  build sdk-inputs.json: manifest sdk-manifest-force | #{manifest_inputs.map { |path| ninja_path(path) }.join(' ')}
  build nextstep-sdk: phony smoke-sdk.format.json sdk-inputs.json
  default nextstep-sdk
NINJA
if options[:generate_only]
  puts File.join(work_dir, 'build.ninja')
  exit 0
end
exit 1 unless system('ninja', '-C', work_dir, 'nextstep-sdk')
puts File.read(File.join(work_dir, 'smoke-sdk.format.json'))
puts 'SDK format gate passed. Guest marker and exit status still require execution.'
