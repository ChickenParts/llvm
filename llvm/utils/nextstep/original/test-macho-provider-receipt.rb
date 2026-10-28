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
  FileUtils.cp_r(File.join(original, 'libc-macho-providers'), build)
  dir = File.join(build, 'libc-macho-providers')
  archive = File.join(dir, 'libnext-original-libc-macho-providers.a')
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
  object = File.join(dir, 'getsegbyname.o'); sidecar = object + '.provenance.json'
  original_sidecar = File.read(sidecar); original_archive_record = File.read(ap)
  abort 'missing compile helper identities' unless JSON.parse(original_sidecar).fetch('helpers', {}).size == 2
  {
    'argv mismatch' => ->(j) { j['argv'][1] = '--target=bogus' },
    'compiler mismatch' => ->(j) { j['compiler']['sha256'] = '0' * 64 },
    'input mismatch' => ->(j) { j['inputs'][j['inputs'].keys.first] = '0' * 64 },
    'object mismatch' => ->(j) { j['object_sha256'] = '0' * 64 },
    'compile helper mismatch' => ->(j) { j['helpers'][j['helpers'].keys.first] = '0' * 64 }
  }.each do |expected, mutate|
    record = JSON.parse(original_sidecar); mutate.call(record); File.write(sidecar, JSON.pretty_generate(record)+"\n")
    archive_record = JSON.parse(original_archive_record)
    archive_record['inputs'][sidecar] = Digest::SHA256.file(sidecar).hexdigest
    File.write(ap, JSON.pretty_generate(archive_record)+"\n")
    _, err, status = run.call
    abort "#{expected} not rejected: #{err}" if status.success? || !err.include?(expected)
  end
  record = JSON.parse(original_sidecar)
  record['helpers'][record['helpers'].keys.last] = '0' * 64
  File.write(sidecar, JSON.pretty_generate(record)+"\n")
  archive_record = JSON.parse(original_archive_record)
  archive_record['inputs'][sidecar] = Digest::SHA256.file(sidecar).hexdigest
  File.write(ap, JSON.pretty_generate(archive_record)+"\n")
  _, err, status = run.call
  abort "compile script mismatch not rejected: #{err}" if status.success? || !err.include?('compile helper mismatch')
  File.write(sidecar, original_sidecar); File.write(ap, original_archive_record)
  record = JSON.parse(original_archive_record); record['tool']['sha256'] = '0' * 64
  File.write(ap, JSON.pretty_generate(record)+"\n")
  _, err, status = run.call
  abort "archive producer mismatch not rejected: #{err}" if status.success? || !err.include?('archive provenance mismatch')
  File.write(ap, original_archive_record)
  asm = File.join(build, 'extra.s'); extra = File.join(build, 'extra.o'); combined = File.join(build, 'combined.o')
  File.write(asm, ".data\n.globl _runtime_tail_unexpected_data\n_runtime_tail_unexpected_data:\n.long 1\n")
  _, err, status = Open3.capture3(compiler, '--target=m68k-next-nextstep', '-c', asm, '-o', extra)
  abort "test assembly failed: #{err}" unless status.success?
  ld = File.join(File.dirname(compiler), 'ld64.lld')
  _, err, status = Open3.capture3(ld, '-arch', 'm68k', '-r', '-o', combined, object, extra)
  abort "test object link failed: #{err}" unless status.success?
  File.rename(combined, object)
  File.unlink(archive)
  members = [object]
  _, err, status = Open3.capture3(ar, 'qc', archive, *members)
  abort "test archive failed: #{err}" unless status.success?
  record = JSON.parse(original_archive_record)
  record['inputs'][object] = Digest::SHA256.file(object).hexdigest
  record['archive_sha256'] = Digest::SHA256.file(archive).hexdigest
  File.write(ap, JSON.pretty_generate(record)+"\n")
  _, err, status = run.call
  abort "unexpected data export not rejected by export check: #{err}" if status.success? || !err.include?('symbols mismatch')
  File.write(asm, ".data\n.globl _getsegbyname\n_getsegbyname:\n.long __mh_execute_header\n.long _strncmp\n")
  _, err, status = Open3.capture3(compiler, '--target=m68k-next-nextstep', '-c', asm, '-o', object)
  abort "test kind mutation failed: #{err}" unless status.success?
  File.unlink(archive)
  _, err, status = Open3.capture3(ar, 'qc', archive, object)
  abort "test archive failed: #{err}" unless status.success?
  record = JSON.parse(original_archive_record)
  record['inputs'][object] = Digest::SHA256.file(object).hexdigest
  record['archive_sha256'] = Digest::SHA256.file(archive).hexdigest
  File.write(ap, JSON.pretty_generate(record)+"\n")
  _, err, status = run.call
  abort "wrong symbol kind not rejected: #{err}" if status.success? || !err.include?('symbols mismatch')
end
puts 'Mach-O archive index, provenance, extra symbol and wrong kind rejected'
