#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort 'Usage: run.rb DJGPP_G++ BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5

compiler, boot_image, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)

source = File.join(__dir__, 'host.cpp')
escape_ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
substitutions = {
  'COMPILER' => Shellwords.escape(compiler).gsub('$', '$$'),
  'COMPILER_DEP' => escape_ninja_path.call(compiler),
  'SOURCE' => escape_ninja_path.call(source)
}
FileUtils.mkdir_p(output)
graph = File.read(File.join(__dir__, 'build.ninja.in'))
File.write(File.join(output, 'build.ninja'), graph.gsub(/@([A-Z_]+)@/) { substitutions.fetch(Regexp.last_match(1)) })
program = File.join(output, 'HOSTREF.EXE')

version, status = Open3.capture2e(compiler, '--version')
abort version unless status.success?
File.write(File.join(output, 'compiler.txt'), version)
abort 'DJGPP probe build failed' unless system('ninja', '-C', output, 'HOSTREF.EXE')

guest = File.join(output, 'guest')
abort 'DOS guest failed' unless system(
  'ruby', runner, '--name', 'DOS32REF', '--boot-image', boot_image,
  '--program', program, '--stage', "#{dpmi}=CWSDPMI.EXE", '--source', source,
  '--out', guest, '--autoexec', 'SET TMP=A:\\nSET TEMP=A:\\nHOSTREF parent'
)
result = JSON.parse(File.read(File.join(guest, 'result.json')))
abort 'Incomplete guest execution' unless result.fetch('finished') &&
                                          result.fetch('failure_lines').empty? &&
                                          result.fetch('qemu_exit_status') == 0 &&
                                          result.fetch('boot_image_unchanged')
files = { compiler: compiler, boot_image: boot_image, dpmi: dpmi, source: source, program: program }
File.write(File.join(output, 'provenance.json'), JSON.pretty_generate(
  files.transform_values { |path| { bytes: File.size(path), sha256: Digest::SHA256.file(path).hexdigest } }
) + "\n")
