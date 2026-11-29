#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require_relative 'guest-disk'

options = {}
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: run-ia16-boot.rb --host-tools DIR --sdk-manifest FILE PACKAGE BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT'
  opts.on('--host-tools DIR', 'Matching Linux-hosted LLVM bin directory') do |path|
    options[:host_tools] = File.realpath(path)
  end
  opts.on('--sdk-manifest FILE', 'Pinned DOS32 handoff MANIFEST.json') do |path|
    options[:sdk_manifest] = File.realpath(path)
  end
end
parser.parse!
abort parser.to_s unless ARGV.length == 5 &&
                         %i[host_tools sdk_manifest].all? { |key| options.key?(key) }

package, boot_image, cwsdpmi, guest_runner = ARGV.first(4).map { |path| File.realpath(path) }
output = File.expand_path(ARGV.last)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)

HOST_TOOLS = options.fetch(:host_tools)
SDK_MANIFEST = options.fetch(:sdk_manifest)
REPO_ROOT = File.expand_path('../../../..', __dir__)
BOOT_SOURCE = File.join(REPO_ROOT, 'llvm/tools/llvm-ia16-boot/examples/boot.c')
FAT_LAYOUT = File.join(REPO_ROOT, 'llvm/tools/llvm-ia16-boot/examples/fat12.json')
DOSMARK_SOURCE = File.join(__dir__, 'DOSMARK.asm')
SDK_REVISION = 'c08ee6d82f41'
PINS = {
  boot_image => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  BOOT_SOURCE => '60840d6fe23283a9ab548fb2f0d5b66b9fdd8460f4140466ee3a137e2e033e3b',
  FAT_LAYOUT => 'a824bfbcda625e2f4c92c3a451a7d811f0febf59590368d662e55763dc1a883a'
}.freeze
CHILD_TOOL_PINS = {
  'CLANG.EXE' => 'ebbcaf6b322ccc91fac8cfa5dc9c6d8df88a66bf1fa0bd199bad5971493f59c2',
  'LLD.EXE' => '52749aa29e4c2381130fc6ab3ad4420e43992346c6c1654ab8d07b5073fbf2b9',
  'LLVM-AR.EXE' => 'b04a91e7240a0386214bc348276d32e8d99405deaa65a52a2fd278e736957b21'
}.freeze

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |path, expected|
  abort "Unexpected SHA-256 for #{path}" unless sha256.call(path) == expected
end

sdk_manifest = JSON.parse(File.read(SDK_MANIFEST))
abort 'Unexpected DOS32 SDK handoff revision' unless sdk_manifest.fetch('llvm_revision') == SDK_REVISION
abort 'Unexpected DOS32 SDK target' unless sdk_manifest.fetch('target') == 'i386-pc-msdos'
abort 'Unexpected CWSDPMI pin in SDK handoff manifest' unless
  sdk_manifest.dig('qualification', 'cwsdpmi_sha256') == PINS.fetch(cwsdpmi)

required_package_files = %w[IA16BOOT.EXE CLANG.EXE LLD.EXE LLVM-AR.EXE HDRS.OVL]
required_package_files.each do |name|
  path = File.join(package, name)
  abort "Missing package file #{name}" unless File.file?(path)
end
%w[HDRS SDK].each do |name|
  abort "Missing package directory #{name}" unless File.directory?(File.join(package, name))
end
CHILD_TOOL_PINS.each do |name, expected|
  path = File.join(package, name)
  abort "Unexpected SHA-256 for packaged #{name}" unless sha256.call(path) == expected
end
abort 'IA16BOOT.EXE is not an MZ executable' unless File.binread(File.join(package, 'IA16BOOT.EXE'), 2) == 'MZ'
abort 'Package is missing the staged DOS32 math alias' unless
  File.file?(File.join(package, 'SDK', 'LIB', 'DOS32', 'LIBM.A'))

host_tool = File.join(HOST_TOOLS, 'llvm-ia16-boot')
host_clang = File.join(HOST_TOOLS, 'clang')
host_lld = File.join(HOST_TOOLS, 'ld.lld')
[host_tool, host_clang, host_lld].each do |path|
  abort "Missing matching Linux host tool: #{path}" unless File.file?(path)
end

def run!(*args)
  abort "Command failed: #{args.join(' ')}" unless system(*args)
end

def checked_run!(*args)
  stdout, stderr, status = Open3.capture3(*args)
  abort "Command failed: #{args.join(' ')}\n#{stdout}\n#{stderr}" unless status.success?
  stdout
end
host_version = checked_run!(host_tool, '--version').strip

FileUtils.mkdir_p(output)
host_output = File.join(output, 'linux-reference')
FileUtils.mkdir_p(host_output)
host_sector_path = File.join(host_output, 'VBR.BIN')
host_report_path = "#{host_sector_path}.json"
run!(host_tool, 'fat-vbr', '--layout', FAT_LAYOUT, '--clang', host_clang,
     '--lld', host_lld, BOOT_SOURCE, '-o', host_sector_path)
host_sector = File.binread(host_sector_path)
host_report = JSON.parse(File.read(host_report_path))
abort 'Matching Linux host tool produced an unexpected FAT12 VBR hash' unless
  sha256.call(host_sector_path) == '6167d092d94c45ef7f92806419909693a6e30ed3ea4a766b462d0c496cba9476'

inputs = File.join(output, 'inputs')
FileUtils.mkdir_p(inputs)
fixture_contents = {
  'BOOT.C' => File.binread(BOOT_SOURCE),
  'FAT12.JSN' => File.binread(FAT_LAYOUT),
  'COMPILE.C' => "int boot(void) { return @; }\n",
  'LINKBAD.C' => "extern int ia16boot_missing(void);\nint boot(void) { return ia16boot_missing(); }\n"
}
fixture_paths = fixture_contents.map do |name, contents|
  path = File.join(inputs, name)
  File.binwrite(path, contents)
  path
end

disk = File.join(output, 'ia16boot.img')
media = DOS32GuestDisk.format(disk, 760, sectors_per_cluster: 16)
package_entries = Dir.children(package).sort.map { |name| File.join(package, name) }
run!('mcopy', '-i', media, '-s', *package_entries, '::')
run!('mcopy', '-i', media, *fixture_paths, '::')

escaped_source = DOSMARK_SOURCE.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule nasm
    command = nasm -w+error -f bin $in -o $out
  build DOSMARK.COM: nasm #{escaped_source}
NINJA
run!('ninja', '-C', output, 'DOSMARK.COM')

batch = [
  'A:\\DOSMARK IA16BOOT_BEGIN', 'CWSDPMI -p', 'C:', 'SET TMP=C:\\', 'SET TEMP=C:\\',
  'A:\\DOSMARK IA16BOOT_VERSION', 'IA16BOOT.EXE --version > VERSION.TXT',
  'IF ERRORLEVEL 1 GOTO VERSION_ERROR', 'IF NOT EXIST VERSION.TXT GOTO VERSION_ERROR',
  'A:\\DOSMARK IA16BOOT_BUILD', 'IA16BOOT.EXE fat-vbr --layout FAT12.JSN BOOT.C -o VBR.BIN',
  'IF ERRORLEVEL 1 GOTO BUILD_ERROR', 'IF NOT EXIST VBR.BIN GOTO BUILD_ERROR',
  'IF NOT EXIST VBR.JSN GOTO REPORT_ERROR',
  'A:\\DOSMARK IA16BOOT_RERUN', 'IA16BOOT.EXE fat-vbr --layout FAT12.JSN BOOT.C -o VBR.BIN',
  'IF ERRORLEVEL 1 GOTO RERUN_ERROR',
  'A:\\DOSMARK IA16BOOT_COMPILE_NEGATIVE',
  'IA16BOOT.EXE fat-vbr --layout FAT12.JSN COMPILE.C -o CNEG.BIN',
  'IF NOT ERRORLEVEL 1 GOTO COMPILE_ERROR',
  'IF EXIST CNEG.BIN GOTO COMPILE_ERROR', 'IF EXIST CNEG.JSN GOTO COMPILE_ERROR',
  'A:\\DOSMARK IA16BOOT_COMPILE_PROPAGATED',
  'A:\\DOSMARK IA16BOOT_LINK_NEGATIVE',
  'IA16BOOT.EXE fat-vbr --layout FAT12.JSN LINKBAD.C -o LNEG.BIN',
  'IF NOT ERRORLEVEL 1 GOTO LINK_ERROR',
  'IF EXIST LNEG.BIN GOTO LINK_ERROR', 'IF EXIST LNEG.JSN GOTO LINK_ERROR',
  'A:\\DOSMARK IA16BOOT_LINK_PROPAGATED',
  'MKDIR DIR.BIN', 'IF ERRORLEVEL 1 GOTO DIRECTORY_ERROR',
  'ECHO KEEP>DIR.BIN\\KEEP.TXT',
  'A:\\DOSMARK IA16BOOT_DIRECTORY_NEGATIVE',
  'IA16BOOT.EXE fat-vbr --layout FAT12.JSN BOOT.C -o DIR.BIN',
  'IF NOT ERRORLEVEL 1 GOTO DIRECTORY_ERROR',
  'IF NOT EXIST DIR.BIN\\KEEP.TXT GOTO DIRECTORY_ERROR',
  'IF EXIST DIR.JSN GOTO DIRECTORY_ERROR',
  'A:\\DOSMARK IA16BOOT_DIRECTORY_PRESERVED',
  'A:\\DOSMARK IA16BOOT_DONE', 'GOTO END',
  ':VERSION_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: version', 'GOTO END',
  ':BUILD_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: build', 'GOTO END',
  ':REPORT_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: report', 'GOTO END',
  ':RERUN_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: replacement', 'GOTO END',
  ':COMPILE_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: compile status', 'GOTO END',
  ':LINK_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: link status', 'GOTO END',
  ':DIRECTORY_ERROR', 'A:\\DOSMARK IA16BOOT_FAIL: directory preservation', ':END'
]

guest = File.join(output, 'guest')
guest_sources = [DOSMARK_SOURCE] + fixture_paths
run!('ruby', guest_runner, '--name', 'IA16BOOT', '--cpu', '486', '--memory', '512',
     '--config', 'FILES=64', '--boot-image', boot_image,
     '--program', File.join(output, 'DOSMARK.COM'), '--stage', "#{cwsdpmi}=CWSDPMI.EXE",
     '--out', guest, *guest_sources.flat_map { |path| ['--source', path] },
     *DOS32GuestDisk.qemu_args(disk, 760), '--extra-qemu=-name', '--extra-qemu=llvm-ia16-boot-issue362',
     '--autoexec', batch.join('\\n'))

result_path = File.join(guest, 'result.json')
result = JSON.parse(File.read(result_path))
expected_markers = %w[
  BEGIN VERSION BUILD RERUN COMPILE_NEGATIVE COMPILE_PROPAGATED LINK_NEGATIVE
  LINK_PROPAGATED DIRECTORY_NEGATIVE DIRECTORY_PRESERVED DONE
].map { |marker| "IA16BOOT_#{marker}" }
actual_markers = File.readlines(File.join(guest, 'serial.log'), chomp: true)
abort "Unexpected guest markers: #{actual_markers.inspect}" unless actual_markers == expected_markers
abort 'Guest did not finish cleanly' unless result.fetch('finished') &&
                                            result.fetch('failure_lines').empty? &&
                                            result.fetch('qemu_exit_status').zero? &&
                                            result.fetch('boot_image_unchanged') &&
                                            result.fetch('cpu') == '486' &&
                                            result.fetch('memory_mb') == 512
qemu_command = result.fetch('commands').find { |command| File.basename(command.first).start_with?('qemu-system') }
abort 'Acceptance QEMU command was not explicitly headless' unless
  qemu_command && qemu_command.each_cons(2).any? { |a, b| a == '-display' && b == 'none' }

dos_sector_path = File.join(output, 'VBR.BIN')
dos_report_path = File.join(output, 'VBR.JSN')
version_path = File.join(output, 'VERSION.TXT')
directory_sentinel = File.join(output, 'KEEP.TXT')
{
  'VBR.BIN' => dos_sector_path,
  'VBR.JSN' => dos_report_path,
  'VERSION.TXT' => version_path,
  'DIR.BIN/KEEP.TXT' => directory_sentinel
}.each do |dos_name, local_path|
  run!('mcopy', '-i', media, "::/#{dos_name}", local_path)
end

dos_sector = File.binread(dos_sector_path)
abort "DOS VBR has #{dos_sector.bytesize} bytes, expected 512" unless dos_sector.bytesize == 512
abort 'DOS VBR differs from matching Linux-hosted output' unless dos_sector == host_sector
abort 'DOS VBR BPB differs from matching Linux-hosted output' unless
  dos_sector.byteslice(0, 62) == host_sector.byteslice(0, 62)
abort 'DOS VBR boot signature is invalid' unless dos_sector.byteslice(510, 2) == "\x55\xaa".b
abort 'Unexpected FAT12 VBR entry jump' unless dos_sector.byteslice(0, 3) == "\xeb\x3c\x90".b
dos_report = JSON.parse(File.read(dos_report_path))
abort 'DOS VBR JSON report differs semantically from matching Linux-hosted report' unless
  dos_report == host_report
abort 'DOS report records the wrong code size' unless dos_report.fetch('code_bytes') == 168
abort 'DOS version output differs from matching Linux tool' unless
  File.binread(version_path).strip == host_version
abort 'Directory output path or its contents were not preserved' unless
  File.binread(directory_sentinel) == "KEEP\r\n" && !File.exist?(File.join(output, 'DIR.JSN'))

dir_output = checked_run!('mdir', '-b', '-i', media, '::')
abort 'Temporary DOS response or output files were left behind' if
  dir_output.match?(/\bIA16[0-9A-F]{4}\.(?:TMP|BAK)\b/i) ||
  dir_output.match?(/\bI-[0-9A-F]{6}\b/i)

def canonical_json(value)
  case value
  when Hash
    value.keys.sort.to_h { |key| [key, canonical_json(value.fetch(key))] }
  when Array
    value.map { |item| canonical_json(item) }
  else
    value
  end
end

revision = checked_run!('git', '-C', REPO_ROOT, 'rev-parse', 'HEAD').strip
package_hashes = Dir.glob(File.join(package, '**', '*')).select { |path| File.file?(path) }
                                     .sort.to_h { |path| [path.delete_prefix("#{package}#{File::SEPARATOR}"), sha256.call(path)] }
manifest = {
  llvm_revision: revision,
  llvm_version: host_version.delete_prefix('llvm-ia16-boot '),
  dos_program: {
    dos_name: 'IA16BOOT.EXE',
    sha256: sha256.call(File.join(package, 'IA16BOOT.EXE')),
    version_output: File.binread(version_path).strip
  },
  dos_sdk_handoff: {
    revision: SDK_REVISION,
    manifest_path: SDK_MANIFEST,
    manifest_sha256: sha256.call(SDK_MANIFEST),
    target: sdk_manifest.fetch('target'),
    child_tools: CHILD_TOOL_PINS.keys.to_h do |name|
      [name, {path: File.join(package, name), sha256: sha256.call(File.join(package, name))}]
    end,
    package_files: package_hashes
  },
  inputs: {
    boot_c_sha256: sha256.call(BOOT_SOURCE),
    fat12_json_sha256: sha256.call(FAT_LAYOUT),
    compile_failure_source_sha256: sha256.call(File.join(inputs, 'COMPILE.C')),
    link_failure_source_sha256: sha256.call(File.join(inputs, 'LINKBAD.C'))
  },
  host_reference: {
    tool: host_tool,
    tool_sha256: sha256.call(host_tool),
    clang: host_clang,
    clang_sha256: sha256.call(host_clang),
    lld: host_lld,
    lld_sha256: sha256.call(host_lld),
    sector_sha256: sha256.call(host_sector_path),
    report_sha256: sha256.call(host_report_path),
    report_semantics_sha256: Digest::SHA256.hexdigest(JSON.generate(canonical_json(host_report)))
  },
  dos_guest: {
    guest_runner: guest_runner,
    guest_runner_sha256: sha256.call(guest_runner),
    boot_image_sha256: sha256.call(boot_image),
    cwsdpmi_sha256: sha256.call(cwsdpmi),
    cpu: result.fetch('cpu'),
    memory_mb: result.fetch('memory_mb'),
    result_sha256: sha256.call(result_path),
    guest_image_sha256: result.fetch('guest_image_sha256'),
    fat16_image_path: disk,
    fat16_image_sha256: sha256.call(disk),
  },
  outputs: {
    dos_sector_sha256: sha256.call(dos_sector_path),
    dos_report_sha256: sha256.call(dos_report_path),
    dos_report_semantics_sha256: Digest::SHA256.hexdigest(JSON.generate(canonical_json(dos_report))),
    byte_identical_to_linux: dos_sector == host_sector,
    report_semantics_match_linux: dos_report == host_report,
    sector_bytes: dos_sector.bytesize,
    boot_signature: dos_sector.byteslice(510, 2).unpack1('H*'),
    code_bytes: dos_report.fetch('code_bytes')
  },
  propagated_failures: {
    child_compile_failure: true,
    child_link_failure: true,
    existing_directory_preserved: true,
    output_replacement: true
  }
}
manifest_path = File.join(output, 'MANIFEST.json')
File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
puts "PASS DOS-hosted IA16BOOT.EXE: exact 512-byte FAT12 VBR and JSON report match Linux (#{host_version}); receipt #{manifest_path}"
