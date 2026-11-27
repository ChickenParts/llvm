#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

resource_override = nil
host_filesystem_exe = nil
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: run-lfn.rb [OPTIONS] CLANG LLD DJGPP_ROOT GO32_STUB BOOT_IMAGE CWSDPMI_EXE DOSLFN_COM MSDOS_GUEST_RB OUTPUT'
  opts.on('--resource-dir DIR', 'Test a staged native SDK') { |dir| resource_override = File.expand_path(dir) }
  opts.on('--host-filesystem-exe PATH', 'Also run the LLVM Support filesystem fixture') do |path|
    host_filesystem_exe = File.realpath(path)
  end
end
parser.parse!
abort parser.to_s unless ARGV.length == 9
clang, lld, sdk, stub, boot, dpmi, doslfn, runner = ARGV.first(8).map { |path| File.expand_path(path) }
out = File.join(File.realpath(File.dirname(ARGV.last)), File.basename(ARGV.last))
repo = File.realpath(File.expand_path('../../../..', __dir__))
abort 'Use a fresh output directory outside the repository' if out == repo || out.start_with?(repo + '/')
Dir.mkdir(out)

pins = {
  stub => 'b46dbc559e37fdb5f6d6e8584bbda12e5318d9070d990454fe417a261f0fffe3',
  boot => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  dpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  doslfn => 'bbc8347e95bdf5df6a9d226bd66a009fbc9003cce86b786b7c738e406f223251',
  runner => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
pins.each { |path, digest| abort "Unexpected SHA-256 for #{path}" unless hash.call(path) == digest }

source = File.join(__dir__, 'lfn-probe.c')
reporter_source = File.expand_path('../host/DOSMARK.asm', __dir__)
escape = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
native_resource = resource_override ? "-resource-dir=#{shell.call(resource_override)}" : ''
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule native
    command = #{shell.call(clang)} --target=i386-pc-msdos #{native_resource} -std=c23 -O2 -Wall -Wextra -Werror $in -o $out
  rule go32
    command = #{shell.call(clang)} --target=i386-pc-msdosdjgpp --gcc-toolchain=#{shell.call(sdk)} -std=gnu23 -O2 -Wall -Wextra -Werror -fuse-ld=lld --ld-path=#{shell.call(lld)} -Wl,--go32-stub=#{shell.call(stub)} $in -o $out
  rule marker
    command = nasm -w+error -f bin $in -o $out
  build NATLFN.EXE: native #{escape.call(source)}
  build GO32LFN.EXE: go32 #{escape.call(source)}
  build DOSMARK.COM: marker #{escape.call(reporter_source)}
NINJA
abort 'Could not build the DOS32 LFN probes' unless system('ninja', '-C', out, 'NATLFN.EXE', 'GO32LFN.EXE', 'DOSMARK.COM')

seed = File.join(out, 'seed.txt')
File.binwrite(seed, "Y\n")
resource, status = Open3.capture2e(clang, '--print-resource-dir')
abort resource unless status.success?
native_archive = File.join(resource_override || resource.strip, 'lib/dos32/libdos32_runtime.a')
inputs = [source, clang, lld, native_archive, *pins.keys].to_h { |path| [path, hash.call(path)] }
inputs[host_filesystem_exe] = hash.call(host_filesystem_exe) if host_filesystem_exe
File.write(File.join(out, 'provenance.json'), JSON.pretty_generate(inputs) + "\n")

def expect_status(batch, command, status)
  batch.concat([command, "IF ERRORLEVEL #{status + 1} GOTO FAIL", "IF NOT ERRORLEVEL #{status} GOTO FAIL"])
end

{ 'plain' => false, 'doslfn' => true }.each do |lane, has_lfn|
  guest = File.join(out, lane)
  batch = ['SET TMP=A:', 'SET TEMP=A:']
  batch << 'DOSLFN' if has_lfn
  batch.concat(['SET LFN=Y', 'CWSDPMI -p', 'DOSMARK DOS32LFN_BEGIN'])
  expected = ['DOS32LFN_BEGIN', has_lfn ? 'DOS32LFN_HOST_OK' : 'DOS32LFN_HOST_UNSUPPORTED',
              'DOS32LFN_NATIVE_ALIAS_OK']
  expect_status(batch, 'GO32LFN', has_lfn ? 37 : 23)
  batch << "DOSMARK #{expected[1]}"
  expect_status(batch, 'NATLFN SHORT', 37)
  batch << "DOSMARK #{expected[2]}"
  expect_status(batch, 'NATLFN', has_lfn ? 37 : 20)
  expected << (has_lfn ? 'DOS32LFN_NATIVE_LONG_OK' : 'DOS32LFN_NATIVE_LONG_REJECTED')
  batch << "DOSMARK #{expected.last}"
  if has_lfn
    expect_status(batch, 'NATLFN MUTATE', 37)
    expected << 'DOS32LFN_NATIVE_MUTATIONS_OK'
    batch << "DOSMARK #{expected.last}"
  end
  if host_filesystem_exe
    expect_status(batch, has_lfn ? 'DOSFS LFN' : 'DOSFS', 37)
    expected << 'DOS32LFN_HOSTED_FILESYSTEM_OK'
    batch << "DOSMARK #{expected.last}"
  end
  expected << 'DOS32LFN_DONE'
  batch.concat(["DOSMARK #{expected.last}", 'GOTO END', ':FAIL',
                'DOSMARK DOS32LFN_FAIL: unexpected status', ':END'])
  stages = { 'CWSDPMI.EXE' => dpmi, 'DeepName Control.txt' => seed,
             'NATLFN.EXE' => File.join(out, 'NATLFN.EXE'), 'GO32LFN.EXE' => File.join(out, 'GO32LFN.EXE') }
  if has_lfn
    stages['DOSLFN.COM'] = doslfn
    child = File.join(out, 'CHILD.EXE')
    File.link(File.join(out, 'NATLFN.EXE'), child)
    stages['CHILD.EXE'] = child
  end
  stages['DOSFS.EXE'] = host_filesystem_exe if host_filesystem_exe
  abort "DOS guest failed: #{lane}" unless system(
    'ruby', runner, '--name', 'DOS32LFN', '--boot-image', boot, '--program', File.join(out, 'DOSMARK.COM'),
    '--out', guest, '--source', source, '--cpu', '486', '--memory', '128',
    '--autoexec', batch.join('\n'), '--extra-qemu=-name', "--extra-qemu=llvm-dos32-lfn-#{lane}",
    *stages.flat_map { |name, path| ['--stage', "#{path}=#{name}"] }
  )
  result = JSON.parse(File.read(File.join(guest, 'result.json')))
  serial = File.binread(File.join(guest, 'serial.log')).lines.map(&:chomp)
  abort "Unexpected DOS result: #{lane}" unless result.fetch('finished') &&
    result.fetch('failure_lines').empty? && result.fetch('qemu_exit_status').zero? &&
    result.fetch('boot_image_unchanged') && result.fetch('cpu') == '486' &&
    result.fetch('memory_mb') == 128 && serial == expected

  directory, status = Open3.capture2e('mdir', '-i', File.join(guest, 'dos32lfn.img'), '::')
  abort directory unless status.success?
  has_long_entry = directory.lines.any? do |line|
    line.match?(/\Adeepna~1\s+txt\s/i) && line.include?('DeepName Control.txt')
  end
  abort "Missing VFAT name and distinct alias: #{lane}" unless has_long_entry
  if has_lfn
    {'DeepName Renamed One.txt' => 'ABC', 'DeepName Created Two.txt' => '4Z'}.each do |name, bytes|
      abort "Missing exact VFAT name: #{name}" unless directory.include?(name)
      path = File.join(guest, name)
      abort "Could not read #{name}" unless system('mcopy', '-i', File.join(guest, 'dos32lfn.img'), "::#{name}", path)
      abort "Unexpected contents: #{name}" unless File.binread(path) == bytes
    end
    abort 'Stale long names remain' if directory.include?('DeepName Created One.txt') ||
                                      directory.include?('DeepName Remove Me.txt')
  end
  puts "PASS #{lane}: exact 8.3 alias and expected native long-name behavior"
end
