#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
require 'tempfile'
checker, manifest, source, kernel, sound, sdk, build, compiler, nm, profile = ARGV
abort 'missing arguments' unless profile
base = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sound-root', sound, '--sdk-root', sdk, '--build-root', build, '--compiler', compiler, '--nm', nm, '--profile', profile]
_, err, status = Open3.capture3(*base)
abort "valid objects rejected: #{err}" unless status.success?
sidecar = File.join(build, 'sound-providers', 'utilsound.o.provenance.json')
original = File.binread(sidecar)
begin
  {
    'compiler mismatch' => ->(r) { r['compiler']['sha256'] = '0' * 64 },
    'argv mismatch' => ->(r) { r['argv'][1] = '--target=invalid' },
    'compile helper mismatch' => ->(r) { r['helpers'][r['helpers'].keys.first] = '0' * 64 },
    'input mismatch' => ->(r) { r['inputs'][r['inputs'].keys.first] = '0' * 64 },
    'object mismatch' => ->(r) { r['object_sha256'] = '0' * 64 }
  }.each do |expected, mutate|
    record = JSON.parse(original); mutate.call(record)
    File.write(sidecar, JSON.pretty_generate(record)+"\n")
    _, err, status = Open3.capture3(*base)
    abort "#{expected} mutation accepted or incorrect failure: #{err}" if status.success? || !err.include?(expected)
  end
ensure
  File.binwrite(sidecar, original)
end
manifest_data = JSON.parse(File.read(manifest))
entry = manifest_data.fetch('definitions').fetch('utilsound').first
abort 'definition manifest must pin symbol kinds' unless entry.is_a?(Array) && entry.size == 2
entry[0] = entry[0] == 'T' ? 'D' : 'T'
Tempfile.create(['sound-kind', '.json']) do |file|
  file.write(JSON.generate(manifest_data)); file.flush
  mutated = base.dup; mutated[mutated.index(manifest)] = file.path
  _, err, status = Open3.capture3(*mutated)
  abort "changed symbol kind accepted or incorrect failure: #{err}" if status.success? || !err.include?('definitions mismatch')
end
puts 'sound compiler, argv, helper, dependency, object, and definition-kind mutations rejected'
