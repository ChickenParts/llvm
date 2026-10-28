#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'json'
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
puts 'sound version hash, archive index and producer mutations rejected'
