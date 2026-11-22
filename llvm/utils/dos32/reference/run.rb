#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

options = {}
usage = 'Usage: run.rb [--clang PATH [--sdk-include DIR] [--gcc-toolchain DIR]] DJGPP_G++ BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT'
OptionParser.new do |parser|
  parser.banner = usage
  parser.on('--clang PATH', 'Run GCC/Clang mixed C calls and C++ exceptions') do |path|
    options[:clang] = File.expand_path(path)
  end
  parser.on('--sdk-include DIR', 'Also compile the C startup and libc probe with Clang') do |path|
    options[:sdk_include] = File.realpath(path)
  end
  parser.on('--gcc-toolchain DIR', 'Also link the startup probe through the Clang driver') do |path|
    options[:gcc_toolchain] = File.realpath(path)
  end
end.parse!
abort usage unless ARGV.length == 5
abort '--sdk-include requires --clang' if options[:sdk_include] && !options[:clang]
abort '--gcc-toolchain requires --clang' if options[:gcc_toolchain] && !options[:clang]

compiler, boot_image, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)

source = File.join(__dir__, 'host.cpp')
escape_ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
escape_command = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
substitutions = {
  'COMPILER' => escape_command.call(compiler),
  'COMPILER_DEP' => escape_ninja_path.call(compiler),
  'SOURCE' => escape_ninja_path.call(source)
}
FileUtils.mkdir_p(output)

version, status = Open3.capture2e(compiler, '--version')
abort version unless status.success?
File.write(File.join(output, 'compiler.txt'), version)
profiles = { 'reference' => 'build.ninja.in' }
clang = options[:clang]
if clang
  abort "Clang executable missing: #{clang}" unless File.executable?(clang)
  profiles.merge!('clang-caller' => 'mixed.ninja.in', 'clang-callee' => 'mixed.ninja.in')
  profiles['clang-cxx-exception'] = 'exception.ninja.in'
  profiles['clang-startup'] = 'startup.ninja.in' if options[:sdk_include]
  profiles['clang-driver'] = 'driver.ninja.in' if options[:gcc_toolchain]
  substitutions['CLANG'] = escape_command.call(clang)
  substitutions['CLANG_DEP'] = escape_ninja_path.call(clang)
end

profiles.each do |profile, template|
  lane = clang ? File.join(output, profile) : output
  startup_probe = %w[clang-startup clang-driver].include?(profile)
  FileUtils.mkdir_p(lane)
  files = { compiler: compiler, boot_image: boot_image, dpmi: dpmi, source: source }
  fields = substitutions.dup
  if template == 'mixed.ninja.in'
    files[:clang] = clang
    files[:caller] = File.expand_path('../interop/caller.c', __dir__)
    files[:callee] = File.expand_path('../interop/callee.c', __dir__)
    fields.merge!(
      'CALLER' => escape_ninja_path.call(files[:caller]),
      'CALLEE' => escape_ninja_path.call(files[:callee]),
      'CALLER_RULE' => profile == 'clang-caller' ? 'clang' : 'gcc',
      'CALLEE_RULE' => profile == 'clang-callee' ? 'clang' : 'gcc'
    )
  elsif startup_probe
    files[:clang] = clang
    files[:source] = File.expand_path('../interop/startup.c', __dir__)
    fields['SOURCE'] = escape_ninja_path.call(files[:source])
    if profile == 'clang-driver'
      sdk = options.fetch(:gcc_toolchain)
      fields['GCC_TOOLCHAIN'] = escape_command.call(sdk)
      files[:compiler] = File.join(sdk, 'bin', 'i586-pc-msdosdjgpp-gcc')
      fields['COMPILER_DEP'] = escape_ninja_path.call(files[:compiler])
    else
      fields['SDK_INCLUDE'] = escape_command.call(options.fetch(:sdk_include))
    end
  elsif profile == 'clang-cxx-exception'
    files[:clang] = clang
    files[:thrower] = File.expand_path('../interop/thrower.cpp', __dir__)
    fields['THROWER'] = escape_ninja_path.call(files[:thrower])
  end
  graph = File.read(File.join(__dir__, template))
  File.write(File.join(lane, 'build.ninja'),
             graph.gsub(/@([A-Z_]+)@/) { fields.fetch(Regexp.last_match(1)) })
  abort "Build failed: #{profile}" unless system('ninja', '-C', lane, 'HOSTREF.EXE')

  files[:program] = File.join(lane, 'HOSTREF.EXE')
  guest = File.join(lane, 'guest')
  sources = %i[source caller callee thrower].filter_map { |key| files[key] }
  source_args = sources.flat_map { |path| ['--source', path] }
  autoexec = 'SET TMP=A:\\nSET TEMP=A:\\n'
  autoexec += 'SET DOS32_TOKEN=BOOT\n' if startup_probe
  autoexec += 'HOSTREF parent'
  abort "DOS guest failed: #{profile}" unless system(
    'ruby', runner, '--name', 'DOS32REF', '--boot-image', boot_image,
    '--program', files[:program], '--stage', "#{dpmi}=CWSDPMI.EXE", *source_args,
    '--out', guest, '--autoexec', autoexec
  )
  result = JSON.parse(File.read(File.join(guest, 'result.json')))
  abort "Incomplete guest execution: #{profile}" unless result.fetch('finished') &&
                                                        result.fetch('failure_lines').empty? &&
                                                        result.fetch('qemu_exit_status') == 0 &&
                                                        result.fetch('boot_image_unchanged')
  File.write(File.join(lane, 'provenance.json'), JSON.pretty_generate(
    files.transform_values { |path| { bytes: File.size(path), sha256: Digest::SHA256.file(path).hexdigest } }
  ) + "\n")
  puts "PASS #{profile}"
end
