#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

extended = ARGV.delete('--extended')
build, ar, nm, manifest, clang, mc, source, kernel = ARGV
abort 'expected build ar nm manifest clang mc source kernel' unless kernel && ARGV.size == 8
finalizer = File.join(__dir__, 'finalize-libc-server-syscalls.rb')
Dir.mktmpdir('server-syscall-artifact-test-', '/mnt/build/llvm') do |tmp|
  origin = File.realpath(build)
  FileUtils.cp_r(Dir.glob(File.join(origin, '*')), tmp)
  objects_json = File.join(tmp, 'objects.json')
  objects = JSON.parse(File.read(objects_json)).fetch('object_paths').map { |p| p.sub(origin, tmp) }
  File.write(objects_json, JSON.pretty_generate('object_paths' => objects))
  objects.each do |object|
    path = "#{object}.json"
    record = JSON.parse(File.read(path))
    record['commands'].each { |argv| argv.map! { |arg| arg.sub(origin, tmp) } }
    File.write(path, JSON.pretty_generate(record))
  end
  archive = File.join(tmp, extended ? 'libnext-original-libc-server-syscalls-extended.a' : 'libnext-original-libc-server-syscalls.a')
  receipt = File.join(tmp, 'receipt.json')
  args = [RbConfig.ruby, finalizer, archive, receipt, ar, nm, objects_json, manifest, clang, mc, source, kernel]
  args << '--extended' if extended
  run = lambda do |expected, *extra|
    out, err, status = Open3.capture3(*args, *extra)
    abort "unexpected finalizer result: #{out}#{err}" unless status.success? == expected
    out + err
  end
  run.call(true)
  run.call(true, '--verify')
# Change only a Darwin member's required newline padding, without changing
# the object or its evidence. The verifier must inspect member bytes itself.
archive_bytes = File.binread(archive)
first_bytes = File.binread(objects.first)
offset = archive_bytes.index(first_bytes)
abort 'could not locate padded object' unless offset && first_bytes.bytesize % 8 != 0
pad_offset = offset + first_bytes.bytesize
abort 'unexpected padding' unless archive_bytes.getbyte(pad_offset) == 10
begin
  changed = archive_bytes.dup
  changed.setbyte(pad_offset, 0)
  File.binwrite(archive, changed)
  output = run.call(false, '--verify')
  abort "padding error not detected: #{output}" unless output.include?('archive member differs')
ensure
  File.binwrite(archive, archive_bytes)
end
[objects.first, archive, receipt].each do |path|
    saved = File.binread(path)
    begin
      File.open(path, 'ab') { |f| f.write("tamper\n") }
      run.call(false, '--verify')
    ensure
      File.binwrite(path, saved)
    end
    run.call(true, '--verify')
  end
  puts 'Verified real object, archive, and receipt tampering are rejected'
end
