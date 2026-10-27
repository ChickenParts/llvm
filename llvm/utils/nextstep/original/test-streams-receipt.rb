#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
checker, manifest, source, kernel, streams, sdk, original, compiler, ar, nm = ARGV
abort 'missing arguments' unless nm
# Archive and sidecar mutation are tested on a private copy, never on the build.
Dir.mktmpdir('streams-receipt-') do |build|
  FileUtils.cp_r(File.join(original, 'streams-providers'), build)
  # Object provenance records intentionally contain absolute original paths;
  # mutate the live test copy's archive and demand failure before argv checking.
  archive = File.join(build, 'streams-providers', 'libnext-original-streams-providers.a')
  object = File.binread(File.join(build, 'streams-providers', 'streams.o'))
  bytes = File.binread(archive)
  offset = bytes.index(object) or abort 'archive lacks object bytes'
  bytes.setbyte(offset + object.bytesize - 1, bytes.getbyte(offset + object.bytesize - 1) ^ 1)
  File.binwrite(archive, bytes)
  cmd = ['ruby', checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--streams-root', streams, '--sdk-root', sdk, '--build-root', build, '--compiler', compiler, '--ar', ar, '--nm', nm, '--receipt', File.join(build, 'streams-providers', 'receipt.json')]
  _, err, status = Open3.capture3(*cmd)
  abort 'corrupt archive accepted' if status.success?
  abort "wrong failure: #{err}" unless err.include?('archive member mismatch')
end
puts 'streams corrupted archive rejected'
