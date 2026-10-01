#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build untouched original echo/wc with an external NeXTSTEP 3.1 SDK.

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'rbconfig'
require 'shellwords'

# Maintained original-source targets. Values are paths relative to --source-root.
TARGETS = {
  'echo' => 'cmds-42/bin/echo/echo.c',
  'wc' => 'cmds-42/usr.ucb/wc/wc.c'
}.freeze
OUTPUT_ROOT = '/mnt/build/llvm'.freeze

options = { toolchain: '/mnt/build/llvm/metachicken-llvm',
            work_dir: '/mnt/build/llvm/nextstep-bringup/original' }
selected = nil
parser = OptionParser.new do |p|
  p.banner = "usage: #{$PROGRAM_NAME} --source-root DIR --sysroot DIR [--toolchain DIR] [--work-dir DIR] [--target NAME] [--targets LIST] [--generate-only] [--manifest-only]"
  p.on('--source-root DIR', 'External read-only NeXTSrc root (required)') { |v| options[:source_root] = v }
  p.on('--sysroot DIR', 'Untouched NeXTSTEP 3.1 SDK root (required)') { |v| options[:sysroot] = v }
  p.on('--toolchain DIR') { |v| options[:toolchain] = v }
  p.on('--work-dir DIR') { |v| options[:work_dir] = v }
  p.on('--target NAME', TARGETS.keys, "Select one maintained target (repeatable; default: #{TARGETS.keys.join(',')})") do |v|
    selected ||= []
    selected << v
  end
  p.on('--targets LIST', "Comma-separated maintained targets (default: #{TARGETS.keys.join(',')})") do |v|
    selected ||= []
    selected.concat(v.split(',').map(&:strip).reject(&:empty?))
  end
  p.on('--generate-only') { options[:generate_only] = true }
  p.on('--manifest-only', 'Refresh original-inputs.json without building') { options[:manifest_only] = true }
  p.on_tail('-h', '--help', 'Show this help') do
    puts p
    exit 0
  end
end
parser.parse!
abort 'unexpected arguments' unless ARGV.empty?
abort 'an external NeXTSrc --source-root is required' unless options[:source_root]
abort 'an original NeXT SDK --sysroot is required' unless options[:sysroot]

targets = (selected.nil? || selected.empty? ? TARGETS.keys : selected.uniq)
unknown = targets - TARGETS.keys
abort "unknown target(s): #{unknown.join(', ')} (maintained: #{TARGETS.keys.join(', ')})" unless unknown.empty?

source_root = File.expand_path(options.fetch(:source_root))
sysroot = File.expand_path(options.fetch(:sysroot))
toolchain = File.expand_path(options.fetch(:toolchain))
work_dir = File.expand_path(options.fetch(:work_dir))
clang = File.join(toolchain, 'bin/clang')
linker = File.join(toolchain, 'bin/ld64.lld')
[clang, linker].each { |path| abort "missing executable: #{path}" unless File.executable?(path) }
source_dir = File.expand_path(__dir__)
check_script = File.join(source_dir, 'check-static.rb')
generator = File.join(source_dir, 'build-original.rb')
abort "missing format checker: #{check_script}" unless File.file?(check_script)
abort "missing external NeXTSrc root: #{source_root}" unless File.directory?(source_root)

sources = targets.to_h { |name| [name, File.join(source_root, TARGETS.fetch(name))] }
sources.each do |name, path|
  abort "missing original source for #{name}: #{path}" unless File.file?(path)
end

include_dir = File.join(sysroot, 'usr/include')
abort "missing original SDK include dir: #{include_dir}" unless File.directory?(include_dir)
sdk_headers = Dir.glob(File.join(include_dir, '**', '*')).select { |path| File.file?(path) }
required_header_dirs = [File.join(include_dir, 'ansi'), include_dir]
required_headers = %w[stdio.h stdlib.h string.h]
missing_headers = required_headers.reject do |name|
  required_header_dirs.any? { |dir| File.file?(File.join(dir, name)) }
end
unless missing_headers.empty?
  abort "missing original SDK headers: #{missing_headers.join(', ')} in #{required_header_dirs.join(' or ')}"
end

sdk_library_dirs = [File.join(sysroot, 'usr/lib'), File.join(sysroot, 'lib')]
sdk_library_dir = sdk_library_dirs.find do |dir|
  File.file?(File.join(dir, 'crt0.o')) && File.file?(File.join(dir, 'libsys_s.a'))
end
unless sdk_library_dir
  abort "missing original SDK library inputs: crt0.o and libsys_s.a in #{sdk_library_dirs.join(' or ')}"
end
startup = File.join(sdk_library_dir, 'crt0.o')
runtime = File.join(sdk_library_dir, 'libsys_s.a')
[startup, runtime].each { |path| abort "missing original SDK input: #{path}" unless File.file?(path) }
inputs = (sdk_headers + [startup, runtime]).uniq

def command(arguments)
  arguments.map { |argument| Shellwords.escape(argument).gsub('$', '$$') }.join(' ')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def canonical_path(path)
  expanded = File.expand_path(path)
  existing = expanded
  suffix = []
  until File.exist?(existing) || File.symlink?(existing)
    parent = File.dirname(existing)
    abort "cannot resolve output directory path: #{path}" if parent == existing
    suffix.unshift(File.basename(existing))
    existing = parent
  end

  File.expand_path(File.join(File.realpath(existing), *suffix))
rescue SystemCallError => error
  abort "cannot resolve output directory path #{path}: #{error.message}"
end

def path_within?(path, root)
  return true if path == root

  prefix = root.end_with?(File::SEPARATOR) ? root : "#{root}#{File::SEPARATOR}"
  path.start_with?(prefix)
end

def paths_overlap?(first, second)
  path_within?(first, second) || path_within?(second, first)
end

def validate_output_directory(work_dir, source_root, sysroot)
  allowed_root = File.realpath(OUTPUT_ROOT)
  canonical_work_dir = canonical_path(work_dir)
  unless path_within?(canonical_work_dir, allowed_root)
    abort "output work directory must be under #{allowed_root}: #{canonical_work_dir}"
  end

  [source_root, sysroot].each do |input_root|
    canonical_input_root = File.realpath(input_root)
    if paths_overlap?(canonical_work_dir, canonical_input_root)
      abort "output work directory overlaps read-only input root: #{canonical_input_root}"
    end
  end

  canonical_work_dir
rescue SystemCallError => error
  abort "cannot resolve output or input directory: #{error.message}"
end

def reject_generated_symlink_outputs(work_dir, targets)
  outputs = %w[build.ninja original-inputs.json .ninja_log .ninja_deps]
  outputs << "original-inputs.json.#{Process.pid}.tmp"
  targets.each do |name|
    outputs.concat([name, "#{name}.o", "#{name}.d", "#{name}.format.json"])
  end

  outputs.uniq.each do |relative_path|
    path = File.join(work_dir, relative_path)
    abort "refusing generated output symlink: #{path}" if File.symlink?(path)
  end
end

work_dir = validate_output_directory(work_dir, source_root, sysroot)
reject_generated_symlink_outputs(work_dir, targets)

# Historical source dialect (M68040, GNU89) plus the existing safe runtime
# flags shared with build-sdk.rb. No warning suppression is added.
common = [clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}",
          '-mcpu=M68040', '-std=gnu89', '-fno-stack-protector',
          '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
          '-fno-pic', '-fno-builtin', '-O2']

per_target = {}
targets.each do |name|
  source = sources.fetch(name)
  compile = command(common + ['-MD', '-MF', "#{name}.d", '-c', source, '-o', "#{name}.o"])
  link = command(common + ['-fuse-ld=lld', "#{name}.o", '-o', name])
  check = command([RbConfig.ruby, check_script, '--allow-fvmlib', name])
  per_target[name] = { source: source, compile: compile, link: link, check: check }
end

FileUtils.mkdir_p(work_dir)
manifest_path = File.join(work_dir, 'original-inputs.json')
manifest = {
  source_root: source_root,
  sysroot: sysroot,
  targets: targets,
  sources: sources.to_h { |name, path| [path, Digest::SHA256.file(path).hexdigest] },
  inputs: inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] },
  startup: { path: startup, sha256: Digest::SHA256.file(startup).hexdigest },
  runtime: { path: runtime, sha256: Digest::SHA256.file(runtime).hexdigest },
  toolchain: {
    path: toolchain,
    binaries: [clang, linker].to_h do |path|
      [path, Digest::SHA256.file(path).hexdigest]
    end
  },
  build_tools: {
    generator: {
      path: generator,
      sha256: Digest::SHA256.file(generator).hexdigest
    },
    format_checker: {
      path: check_script,
      sha256: Digest::SHA256.file(check_script).hexdigest
    }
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

manifest_args = [RbConfig.ruby, generator, '--source-root', source_root,
                 '--sysroot', sysroot, '--toolchain', toolchain,
                 '--work-dir', work_dir, '--targets', targets.join(',')]
manifest_command = command(manifest_args + ['--manifest-only'])
manifest_inputs = (sources.values + [generator, check_script, clang, linker] + inputs).uniq

ninja_rules = []
targets.each do |name|
  ninja_rules << 'rule compile_' + name
  ninja_rules << "  command = #{per_target.fetch(name)[:compile]}"
  ninja_rules << '  depfile = ' + name + '.d'
  ninja_rules << '  deps = gcc'
  ninja_rules << 'rule link_' + name
  ninja_rules << "  command = #{per_target.fetch(name)[:link]}"
  ninja_rules << 'rule check_' + name
  ninja_rules << "  command = #{per_target.fetch(name)[:check]} > #{name}.format.json"
end
ninja_rules << 'rule manifest'
ninja_rules << "  command = #{manifest_command}"
ninja_rules << '  description = Refresh original input hashes'
builds = []
targets.each do |name|
  source = sources.fetch(name)
  builds << "build #{name}.o: compile_#{name} #{ninja_path(source)} | #{ninja_path(clang)}"
  builds << "build #{name}: link_#{name} #{name}.o | #{([clang, linker, startup, runtime].map { |path| ninja_path(path) }.join(' '))}"
  builds << "build #{name}.format.json: check_#{name} #{name} | #{ninja_path(check_script)}"
end
builds << 'build original-manifest-force: phony'
builds << "build original-inputs.json: manifest original-manifest-force | #{manifest_inputs.map { |path| ninja_path(path) }.join(' ')}"
formats = targets.map { |name| "#{name}.format.json" }.join(' ')
builds << "build nextstep-original: phony #{targets.join(' ')} #{formats} original-inputs.json"
builds << 'default nextstep-original'
File.write(File.join(work_dir, 'build.ninja'), (ninja_rules + builds).join("\n") + "\n")
if options[:generate_only]
  puts File.join(work_dir, 'build.ninja')
  exit 0
end
exit 1 unless system('ninja', '-C', work_dir, 'nextstep-original')
targets.each do |name|
  puts File.read(File.join(work_dir, "#{name}.format.json"))
end
puts 'Original format gate passed. Guest execution not checked; guest marker and exit status still require execution.'
