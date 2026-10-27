#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
verify = ARGV.delete('--verify')
extended = ARGV.delete('--extended')
hostname = ARGV.delete('--hostname')
abort 'choose one syscall profile' if extended && hostname
archive, receipt, ar, nm, objects_json, manifest, clang, mc, source, kernel = ARGV
abort 'expected archive receipt ar nm objects-json manifest clang mc source kernel' unless kernel && ARGV.length == 10
File.unlink(receipt) if !verify && File.exist?(receipt)
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
run = lambda do |*argv|
  out, err, status = Open3.capture3(*argv)
  abort "command failed #{argv.inspect}: #{err}" unless status.success?
  out.b
end
if verify
  checker = File.join(__dir__, 'check-libc-server-syscalls.rb')
  args = [RbConfig.ruby, checker, '--source-root', source, '--kernel-root', kernel,
          '--manifest', manifest, '--objects-json', objects_json, '--nm', nm]
  args << '--extended' if extended
  args << '--hostname' if hostname
  run.call(*args)
end
objects = JSON.parse(File.read(objects_json)).fetch('object_paths')
members = run.call(ar, 't', archive).lines.map(&:strip)
abort 'archive membership mismatch' unless members == objects.map { |p| File.basename(p) }
records = objects.map do |object|
  record = JSON.parse(File.read("#{object}.json"))
  abort "object changed: #{object}" unless record.fetch('object') == hash.call(object)
  pp = object.sub(/\.o\z/, '.pp.s')
  input = File.join(source, 'libc-34.1/libc/next/sys', File.basename(object, '.o') + '.s')
  expected_commands = [
    [clang, '--target=m68k-next-nextstep', '-E', '-x', 'assembler-with-cpp', '-DASSEMBLER', '-D__GNU__=1', '-fgnu-escaped-hash', "-I#{source}/libc-34.1/usr.include", "-I#{kernel}", '-MD', '-MT', object, '-MF', "#{pp}.d", input, '-o', pp],
    [mc, '-triple=m68k-next-nextstep', '-mcpu=M68040', '-m68k-register-prefix-optional', '-filetype=obj', pp, '-o', object]
  ]
  abort "command provenance differs: #{object}" unless record.fetch('commands') == expected_commands
  abort "tool provenance differs: #{object}" unless record.fetch('tools').keys.sort == [File.realpath(clang), File.realpath(mc)].sort
  pinned = File.readlines(manifest).filter_map do |line|
    kind, root, relative = line.strip.split('|')
    next unless kind == 'header' || (kind == 'source' && relative == input.delete_prefix(source + '/'))
    File.realpath(File.join(root == 'source' ? source : kernel, relative))
  end
  abort "dependency provenance differs: #{object}" unless record.fetch('dependencies').keys.sort == pinned.sort
  abort "preprocessed input changed: #{pp}" unless record.fetch('preprocessed') == hash.call(pp)
  %w[tools dependencies].each do |key|
    record.fetch(key).each do |path, digest|
      abort "#{key} changed: #{path}" unless hash.call(path) == digest
    end
  end
  bytes = run.call(ar, 'p', archive, File.basename(object))
  original = File.binread(object)
  # Darwin archives pad member data to eight bytes with newlines.
  valid = bytes == original + ("\n" * ((-original.bytesize) % 8))
  abort "archive member differs: #{object}" unless valid
  record.merge('path' => File.realpath(object), 'evidence' => hash.call("#{object}.json"))
end
if hostname
  # Recreate the complete deterministic Darwin archive, including its index.
  # Comparing only `ar t` and member payloads does not validate the index.
  before_ar = hash.call(ar)
  Dir.mktmpdir('rpc-hostname-canonical-', '/mnt/build/llvm') do |tmp|
    canonical = File.join(tmp, 'canonical.a')
    run.call(ar, 'rcD', canonical, *objects)
    abort 'archiver changed during canonical reconstruction' unless hash.call(ar) == before_ar
    abort 'archive is not canonical, including its index' unless File.binread(archive) == File.binread(canonical)
  end
end
result = { 'archive' => File.realpath(archive), 'archive_sha256' => hash.call(archive),
  'manifest_sha256' => hash.call(manifest), 'ar' => [File.realpath(ar), hash.call(ar)],
  'nm' => [File.realpath(nm), hash.call(nm)], 'objects' => records }
if verify
  abort 'receipt differs from current archive and provenance' unless JSON.parse(File.read(receipt)) == result
else
  File.write(receipt, JSON.pretty_generate(result) + "\n")
end
puts "Verified #{objects.length} original server syscall objects and archive; receipt #{receipt}"
