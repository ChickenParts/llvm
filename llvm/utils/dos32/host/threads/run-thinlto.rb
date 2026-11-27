#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require_relative '../guest-disk'

PINS = {
  boot_image: '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi: 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}.freeze

abort 'Usage: run-thinlto.rb PACKAGE_DIR CROSS_CLANG BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 6
package, cross_clang, boot, cwsdpmi, guest_runner = ARGV.first(5).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
abort "Cross Clang is not executable: #{cross_clang}" unless File.executable?(cross_clang)

memory = begin
  Integer(ENV.fetch('DOS32_THINLTO_MEMORY_MB', '512'), 10)
rescue ArgumentError
  abort 'DOS32_THINLTO_MEMORY_MB must be a positive integer'
end
abort 'DOS32_THINLTO_MEMORY_MB must be a positive integer' unless memory.positive?

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = { boot_image: boot, cwsdpmi: cwsdpmi, guest_runner: guest_runner }.fetch(key)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

package_files = %w[CLANGXX.EXE LLD.EXE HDRS.OVL].map { |name| File.join(package, name) }
package_sdk = File.join(package, 'SDK')
abort 'Package must contain CLANGXX.EXE, LLD.EXE, HDRS.OVL, and SDK/' unless
  package_files.all? { |path| File.file?(path) } && File.directory?(package_sdk)
thread_archive = File.join(package_sdk, 'LIB', 'DOS32', 'THREADED', 'THREADS.A')
threaded_package = File.file?(thread_archive)
abort "Invalid threaded SDK archive path: #{thread_archive}" if File.exist?(thread_archive) && !threaded_package

cross_clang_version, version_error, version_status = Open3.capture3(cross_clang, '--version')
abort "Cross Clang --version failed: #{version_error}" unless version_status.success?
ninja_version, ninja_error, ninja_status = Open3.capture3('ninja', '--version')
abort "Ninja --version failed: #{ninja_error}" unless ninja_status.success?

fixture_dir = File.join(__dir__, 'thinlto')
fixtures = %w[LTOA.cpp LTOB.cpp LTOMAIN.cpp].to_h do |name|
  [name, File.join(fixture_dir, name)]
end
reporter = File.expand_path('../DOSMARK.asm', __dir__)
abort "Missing ThinLTO fixture: #{fixture_dir}" unless fixtures.values.all? { |path| File.file?(path) }
abort "Missing DOS marker source: #{reporter}" unless File.file?(reporter)

FileUtils.mkdir_p(output)
fixtures.each { |name, path| FileUtils.cp(path, File.join(output, name)) }
FileUtils.cp(reporter, File.join(output, 'DOSMARK.asm'))

# Ninja expands variables before passing the command to the shell. Escape '$'
# after shell quoting so paths containing it remain literal.
clang_command = Shellwords.escape(cross_clang).gsub('$', '$$')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule cross_clang_thinlto
    command = #{clang_command} --target=i386-pc-msdos -march=i386 -std=c++17 -O2 -flto=thin -fno-exceptions -fno-rtti -nostdlibinc -nostdinc++ -c $in -o $out
    description = CROSS-CLANG ThinLTO $out

  rule nasm
    command = nasm -w+error -f bin $in -o $out
    description = NASM $out

  build LTOA.O: cross_clang_thinlto LTOA.cpp
  build LTOB.O: cross_clang_thinlto LTOB.cpp
  build LTOMAIN.O: cross_clang_thinlto LTOMAIN.cpp
  build dos32-thinlto-inputs: phony LTOA.O LTOB.O LTOMAIN.O
  build DOSMARK.COM: nasm DOSMARK.asm
  default dos32-thinlto-inputs DOSMARK.COM
NINJA


def run!(*command)
  abort "Command failed: #{command.join(' ')}" unless system(*command)
end

run!('ninja', '-C', output, 'dos32-thinlto-inputs', 'DOSMARK.COM')

response_path = File.join(output, 'LTO.RSP')
response_lines = <<~RSP.lines(chomp: true)
  -flto=thin
  -resource-dir
  C:\\SDK
  -ivfsoverlay
  C:\\HDRS.OVL
  -Wl,--threads=2
  -Wl,--thinlto-jobs=2
  LTOA.O
  LTOB.O
  LTOMAIN.O
RSP
response_lines << 'C:/SDK/LIB/DOS32/THREADED/THREADS.A' if threaded_package
response_lines << '-o'
response_lines << 'THIN.EXE'
File.write(response_path, response_lines.join("\n") + "\n")

cylinders = 760
disk = File.join(output, 'thinlto.img')
media = DOS32GuestDisk.format(disk, cylinders, sectors_per_cluster: 16)
run!('mcopy', '-i', media, '-s', *package_files, package_sdk, '::')
staged_inputs = %w[LTOA.O LTOB.O LTOMAIN.O LTO.RSP DOSMARK.COM].map do |name|
  File.join(output, name)
end
run!('mcopy', '-i', media, *staged_inputs, '::')

batch = [
  'DOSMARK DOS32THINLTO_BEGIN', 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p', 'C:',
  'SET TMP=C:\\', 'SET TEMP=C:\\',
  'A:\DOSMARK DOS32THINLTO_LINK', 'CLANGXX.EXE @LTO.RSP',
  'IF ERRORLEVEL 1 GOTO LFAIL', 'IF NOT EXIST THIN.EXE GOTO LFAIL',
  'A:\DOSMARK DOS32THINLTO_RUN', 'THIN.EXE > LTO.OUT',
  'IF ERRORLEVEL 38 GOTO RFAIL', 'IF NOT ERRORLEVEL 37 GOTO RFAIL',
  'A:\DOSMARK DOS32THINLTO_DONE', 'GOTO END',
  ':LFAIL', 'A:\DOSMARK DOS32THINLTO_FAIL: link', 'GOTO END',
  ':RFAIL', 'A:\DOSMARK DOS32THINLTO_FAIL: run', ':END'
]

guest = File.join(output, 'guest')
guest_sources = [reporter, *fixtures.values, *staged_inputs, File.expand_path(__FILE__)]
command = [
  'ruby', guest_runner, '--name', 'DOS32THINLTO', '--boot-image', boot,
  '--program', File.join(output, 'DOSMARK.COM'), '--out', guest,
  '--memory', memory.to_s, '--cpu', '486', '--config', 'FILES=64',
  '--stage', "#{cwsdpmi}=CWSDPMI.EXE",
  '--stage', "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM",
  *DOS32GuestDisk.qemu_args(disk, cylinders), '--autoexec', batch.join('\\n'),
  *guest_sources.flat_map { |path| ['--source', path] }
]
run!(*command)

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
       result.fetch('qemu_exit_status').zero? && result.fetch('boot_image_unchanged')
  abort "incomplete ThinLTO guest acceptance: #{result_path}"
end

serial_path = File.join(guest, 'serial.log')
serial_lines = File.readlines(serial_path, chomp: true)
expected_markers = %w[DOS32THINLTO_BEGIN DOS32THINLTO_LINK DOS32THINLTO_RUN DOS32THINLTO_DONE]
marker_lines = serial_lines.select { |line| line.start_with?('DOS32THINLTO_') }
abort "unexpected guest markers: #{marker_lines.inspect}" unless marker_lines == expected_markers

%w[THIN.EXE LTO.OUT].each do |name|
  run!('mcopy', '-i', media, "::#{name}", File.join(output, name))
end
abort 'ThinLTO guest output differs' unless File.binread(File.join(output, 'LTO.OUT')) == "DOS32 THINLTO PASS\r\n"

package_tree_digest = Digest::SHA256.new
package_paths = package_files + Dir.glob(File.join(package_sdk, '**', '*')).select { |path| File.file?(path) }
package_paths.uniq.sort.each do |path|
  package_tree_digest.update(path.delete_prefix("#{package}/"))
  package_tree_digest.update("\0")
  package_tree_digest.update(File.binread(path))
end
manifest = {
  cross_clang: cross_clang,
  cross_clang_sha256: sha256.call(cross_clang),
  cross_clang_version: cross_clang_version.lines.map(&:strip),
  cross_clang_args: %w[--target=i386-pc-msdos -march=i386 -std=c++17 -O2 -flto=thin -fno-exceptions -fno-rtti -nostdlibinc -nostdinc++],
  ninja_version: ninja_version.strip,
  package_sha256: package_tree_digest.hexdigest,
  guest_link_command: 'CLANGXX.EXE @LTO.RSP',
  guest_default_linker: %q{C:\LLD.EXE},
  linker_args: File.readlines(response_path, chomp: true),
  threaded_sdk_archive_sha256: threaded_package ? sha256.call(thread_archive) : nil,
  clangxx_sha256: sha256.call(File.join(package, 'CLANGXX.EXE')),
  lld_sha256: sha256.call(File.join(package, 'LLD.EXE')),
  hdrs_overlay_sha256: sha256.call(File.join(package, 'HDRS.OVL')),
  lld_threads: 2,
  thinlto_jobs: 2,
  memory_mb: memory,
  pins: PINS,
  boot_image_sha256: sha256.call(boot),
  cwsdpmi_sha256: sha256.call(cwsdpmi),
  guest_runner_sha256: sha256.call(guest_runner),
  fixture_sha256: fixtures.to_h { |name, path| [name, sha256.call(path)] },
  bitcode_sha256: %w[LTOA.O LTOB.O LTOMAIN.O].to_h { |name| [name, sha256.call(File.join(output, name))] },
  response_sha256: sha256.call(response_path),
  guest_result: result_path,
  guest_result_sha256: sha256.call(result_path),
  serial_log_sha256: sha256.call(serial_path),
  executable_sha256: sha256.call(File.join(output, 'THIN.EXE')),
  output: File.join(output, 'LTO.OUT'),
  output_sha256: sha256.call(File.join(output, 'LTO.OUT'))
}
manifest_path = File.join(output, 'thinlto-acceptance.json')
File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
puts 'PASS DOS-hosted ThinLTO link with --threads=2 and --thinlto-jobs=2'
puts manifest_path
