#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'json'
require 'digest'
checker, manifest, source, kernel, sound, sdk, build, compiler, ar, nm, profile, version, sha, acceptance, acceptance_sha = ARGV
abort 'missing arguments' unless acceptance_sha
base = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sound-root', sound, '--sdk-root', sdk, '--build-root', build, '--compiler', compiler, '--ar', ar, '--nm', nm, '--profile', profile, '--version-root', version, '--version-sha256', sha, '--version-acceptance', acceptance, '--version-acceptance-sha256', acceptance_sha, '--receipt', File.join(build, 'sound-providers', 'receipt.json')]
_, err, status = Open3.capture3(*base)
abort "valid archive rejected: #{err}" unless status.success?
bad = base.dup; bad[bad.index(sha)] = '0' * 64
_, err, status = Open3.capture3(*bad)
abort "bad version hash accepted or incorrect failure: #{err}" if status.success? || !err.include?('version source SHA mismatch')
archive = File.join(build, 'sound-providers', 'libnext-original-sound-providers.a')
original = File.binread(archive)
begin
  abort 'unexpected archive index' unless original.byteslice(68, 12).include?('SYMDEF')
  altered = original.dup; altered.setbyte(88, altered.getbyte(88) ^ 1); File.binwrite(archive, altered)
  _, err, status = Open3.capture3(*base)
  abort "archive index mutation accepted or incorrect failure: #{err}" if status.success? || !err.include?('canonical archive mismatch')
ensure
  File.binwrite(archive, original)
end
version_object = File.join(build, 'sound-providers', 'sound_vers.o')
version_sidecar = version_object + '.provenance.json'
original_object = File.binread(version_object)
original_version_sidecar = File.binread(version_sidecar)
begin
  marker = '@(#)LIBRARY:sound'
  index = original_object.index(marker)
  abort 'test version stamp missing' unless index
  altered = original_object.dup; altered.setbyte(index + marker.size - 1, 'X'.ord)
  File.binwrite(version_object, altered)
  record = JSON.parse(original_version_sidecar)
  record['object_sha256'] = Digest::SHA256.hexdigest(altered)
  File.write(version_sidecar, JSON.pretty_generate(record)+"\n")
  _, err, status = Open3.capture3(*base)
  abort "version stamp mutation accepted or incorrect failure: #{err}" if status.success? || !err.include?('version stamp mismatch')
ensure
  File.binwrite(version_object, original_object)
  File.binwrite(version_sidecar, original_version_sidecar)
end
sidecar = archive + '.provenance.json'
original_sidecar = File.binread(sidecar)
begin
  {'producer' => ->(r) { r['tool']['sha256'] = '0' * 64 },
   'argv' => ->(r) { r['argv'][1] = 'rc' },
   'input' => ->(r) { r['inputs'][r['inputs'].keys.first] = '0' * 64 }}.each do |label, mutate|
    record = JSON.parse(original_sidecar); mutate.call(record)
    File.write(sidecar, JSON.pretty_generate(record)+"\n")
    _, err, status = Open3.capture3(*base)
    abort "archive #{label} mutation accepted or incorrect failure: #{err}" if status.success? || !err.include?('archive provenance mismatch')
  end
ensure
  File.binwrite(sidecar, original_sidecar)
end
_, err, status = Open3.capture3(*base)
abort "archive did not recover after restoration: #{err}" unless status.success?
puts 'sound version hash and stamp, archive index and producer mutations rejected'
