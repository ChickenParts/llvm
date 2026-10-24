#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'optparse'
require 'pathname'

EXPECTED_INPUTS = {
  'source' => %w[
    cc-31.1/misc/ar.c
    cc-31.1/misc/ranlib.c
    cc-31.1/misc/indr.c
    cc-31.1/misc/nm.c
    cc-31.1/misc/mlist.c
    cc-31.1/misc/getobjcseg.c
    sgcmds-18/usr.bin/tsort/tsort.c
    libc-34.1/libc/ANSI_TEST.c
  ],
  'header' => %w[cc-31.1/misc/mlist.h],
  'makefile' => %w[
    cc-31.1/misc/Makefile
    sgcmds-18/usr.bin/tsort/Makefile
    libc-34.1/libc/Makefile
    libc-34.1/libc/ansi/Makefile
    sgcmds-18/usr.bin/lorder/Makefile
    sgcmds-18/usr.bin/vers_string/Makefile
  ],
  'script' => %w[
    sgcmds-18/usr.bin/lorder/lorder.sh
    sgcmds-18/usr.bin/vers_string/vers_string.csh
  ]
}.freeze

def fail(message)
  abort message
end

def load_manifest(path)
  records = {}
  File.readlines(path, chomp: true).each_with_index do |line, index|
    next if line.empty? || line.start_with?('#')
    fields = line.split('|', -1)
    fail "invalid archive-tools identity record at line #{index + 1}" unless fields.length == 3
    kind, relative, sha = fields
    fail "unknown archive-tools input kind #{kind.inspect} at line #{index + 1}" unless
      EXPECTED_INPUTS.key?(kind)
    relative_path = Pathname.new(relative)
    fail "invalid archive-tools input path at line #{index + 1}" if
      relative.empty? || relative_path.absolute? || relative.split('/').include?('..')
    fail "invalid SHA-256 for archive-tools input #{relative}" unless
      sha.match?(/\A[0-9a-f]{64}\z/)
    fail "duplicate archive-tools input: #{relative}" if records.key?(relative)
    records[relative] = { kind: kind, sha: sha }
  end
  records
end

def verify_archive_tools_inputs(source_root, manifest)
  fail "source root must be an absolute directory: #{source_root}" unless
    Pathname.new(source_root).absolute? && File.directory?(source_root)
  fail "missing archive-tools identity manifest: #{manifest}" unless File.file?(manifest)

  records = load_manifest(manifest)
  expected = EXPECTED_INPUTS.flat_map do |kind, paths|
    paths.map { |relative| [relative, kind] }
  end.to_h
  actual = records.to_h { |relative, record| [relative, record.fetch(:kind)] }
  missing = expected.keys - actual.keys
  unexpected = actual.keys - expected.keys
  fail "archive-tools identity manifest is missing inputs: #{missing.join(', ')}" unless missing.empty?
  fail "archive-tools identity manifest has unexpected inputs: #{unexpected.join(', ')}" unless unexpected.empty?
  wrong_kind = expected.keys.select { |relative| expected.fetch(relative) != actual.fetch(relative) }
  fail "archive-tools identity input kinds differ: #{wrong_kind.join(', ')}" unless wrong_kind.empty?

  records.each do |relative, record|
    path = File.join(source_root, relative)
    fail "missing pinned original archive-tools input: #{path}" unless File.file?(path)
    actual_sha = Digest::SHA256.file(path).hexdigest
    fail "#{record.fetch(:kind)} SHA-256 differs from pinned original input: #{relative}" unless
      actual_sha == record.fetch(:sha)
  end

  puts "Verified #{records.length} original archive/order tool source and recipe inputs"
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
fail 'expected --source-root and --manifest, with no extra arguments' unless
  options[:source_root] && options[:manifest] && ARGV.empty?
verify_archive_tools_inputs(options.fetch(:source_root), options.fetch(:manifest))
