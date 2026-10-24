#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

checker = File.expand_path('check-libc-stdio-groups.rb', __dir__)

def run_checker(checker, source_root, manifest)
  stdout, stderr, status = Open3.capture3(
    RbConfig.ruby, checker, '--source-root', source_root,
    '--manifest', manifest)
  [status.success?, stdout + stderr]
end

def assert(condition, message)
  abort message unless condition
end

def stdio_makefile(names)
  slash_and_newline = [92, 10].pack('C*')
  lines = names.each_slice(19).map { |slice| slice.join(' ') }
  "CFILES= #{lines.join(" #{slash_and_newline} ")}\nSFILES=\n"
end

Dir.mktmpdir('next-libc-stdio-groups') do |root|
  libc = File.join(root, 'libc-34.1', 'libc')
  stdio = File.join(libc, 'stdio')
  machine_stdio = File.join(libc, 'next', 'stdio')
  FileUtils.mkdir_p(stdio)
  FileUtils.mkdir_p(machine_stdio)

  stdio_sources = (1..38).to_h do |index|
    relative = format('stdio/file%02d.c', index)
    [relative, "int file#{index}(void) { return #{index}; }\n"]
  end
  sources = stdio_sources.merge(
    'next/stdio/doprnt.c' => 'int doprnt(void) { return 39; }\n')
  sources.each do |relative, contents|
    File.write(File.join(libc, relative), contents)
  end

  names = (1..38).map { |index| format('file%02d.c', index) }
  makefile_contents = stdio_makefile(names)
  File.write(File.join(stdio, 'Makefile'), makefile_contents)
  File.write(File.join(machine_stdio, 'Makefile'),
             "CFILES= doprnt.c\nSFILES=\n")

  manifest = File.join(root, 'stdio-sources.txt')
  File.write(manifest, sources.map do |relative, _contents|
    "#{relative} #{Digest::SHA256.file(File.join(libc, relative)).hexdigest}\n"
  end.join)

  ok, output = run_checker(checker, root, manifest)
  assert(ok, "valid original stdio inputs were rejected:\n#{output}")

  changed_names = ['gamma.c'] + names
  File.write(File.join(stdio, 'Makefile'), stdio_makefile(changed_names))
  ok, output = run_checker(checker, root, manifest)
  assert(!ok && output.include?('stdio CFILES mismatch'),
         "an extra Makefile member was not rejected:\n#{output}")

  File.write(File.join(stdio, 'Makefile'), makefile_contents)
  File.write(File.join(stdio, 'file01.c'),
             'int changed(void) { return 9; }\n')
  ok, output = run_checker(checker, root, manifest)
  assert(!ok && output.include?('source SHA-256 mismatch'),
         "changed original source bytes were not rejected:\n#{output}")
end

puts 'original stdio source membership and identity checks passed'
