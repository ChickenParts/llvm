#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
checker, manifest, source, kernel, sdk, original, compiler, ar, nm, profile = ARGV
abort 'missing arguments' unless profile
Dir.mktmpdir('tail-receipt-') do |build|
  FileUtils.cp_r(File.join(original, 'runtime-tail-providers'), build)
  dir = File.join(build, 'runtime-tail-providers')
  archive = File.join(dir, 'libnext-original-runtime-tail.a')
  # Relocate only output paths. Source input identities remain unchanged.
  Dir.glob(File.join(dir, '*.o.provenance.json')).each do |path|
    File.write(path, File.read(path).gsub(original, build))
  end
  ap = archive + '.provenance.json'
  archive_record = JSON.parse(File.read(ap).gsub(original, build))
  archive_record['inputs'].keys.each { |path| archive_record['inputs'][path] = Digest::SHA256.file(path).hexdigest }
  File.write(ap, JSON.pretty_generate(archive_record)+"\n")
  cmd = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sdk-root', sdk, '--build-root', build, '--compiler', compiler, '--ar', ar, '--nm', nm, '--receipt', File.join(dir, 'receipt.json'), '--profile', profile]
  run = -> { Open3.capture3(*cmd) }
  _, err, status = run.call
  abort "valid relocated receipt rejected: #{err}" unless status.success?
  bytes = File.binread(archive)
  abort 'unexpected archive index' unless bytes.byteslice(68, 12).include?('SYMDEF')
  bad = bytes.dup; bad.setbyte(88, bad.getbyte(88) ^ 1); File.binwrite(archive, bad)
  _, err, status = run.call
  abort "index tamper not rejected: #{err}" if status.success? || !err.include?('canonical archive mismatch')
  File.binwrite(archive, bytes)
  object = File.join(dir, 'except.o'); sidecar = object + '.provenance.json'
  original_sidecar = File.read(sidecar); original_archive_record = File.read(ap)
  {
    'argv mismatch' => ->(j) { j['argv'][1] = '--target=bogus' },
    'compiler mismatch' => ->(j) { j['compiler']['sha256'] = '0' * 64 },
    'input mismatch' => ->(j) { j['inputs'][j['inputs'].keys.first] = '0' * 64 },
    'object mismatch' => ->(j) { j['object_sha256'] = '0' * 64 }
  }.each do |expected, mutate|
    record = JSON.parse(original_sidecar); mutate.call(record); File.write(sidecar, JSON.pretty_generate(record)+"\n")
    archive_record = JSON.parse(original_archive_record)
    archive_record['inputs'][sidecar] = Digest::SHA256.file(sidecar).hexdigest
    File.write(ap, JSON.pretty_generate(archive_record)+"\n")
    _, err, status = run.call
    abort "#{expected} not rejected: #{err}" if status.success? || !err.include?(expected)
  end
  File.write(sidecar, original_sidecar); File.write(ap, original_archive_record)
  record = JSON.parse(original_archive_record); record['tool']['sha256'] = '0' * 64
  File.write(ap, JSON.pretty_generate(record)+"\n")
  _, err, status = run.call
  abort "archive producer mismatch not rejected: #{err}" if status.success? || !err.include?('archive provenance mismatch')
end
puts 'runtime tail archive index and provenance mutations rejected'
