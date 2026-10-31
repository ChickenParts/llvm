#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'fileutils'
def reject_symlinks(path)
  cursor = '/'
  File.expand_path(path).split('/').reject(&:empty?).each do |part|
    cursor = File.join(cursor, part)
    abort "refusing symlink: #{cursor}" if File.symlink?(cursor)
  end
end
dir, results, source, pswrap, tar, receipt, manifest = ARGV
abort 'expected stage, results, sources, pswrap, tar, receipt and manifest' unless ARGV.size == 7
reject_symlinks(dir)
record = JSON.parse(File.read(manifest))
hash = ->(p) { Digest::SHA256.file(p).hexdigest }
[[pswrap, 'pswrap_sha256'], [tar, 'tar_sha256'], [receipt, 'receipt_sha256'], [File.join(results, 'status.log'), 'status_sha256']].each do |path, key|
  abort "guest proof mismatch: #{path}" unless hash.call(path) == record.fetch(key)
end
outputs = record.fetch('outputs')
outputs.each do |name, info|
  abort 'invalid wrap name' unless File.basename(name) == name && File.basename(info.fetch('source')) == info.fetch('source')
  [[File.join(results, name), info.fetch('sha256')], [File.join(source, info.fetch('source')), info.fetch('source_sha256')]].each do |path, expected|
    abort "wrap input mismatch: #{path}" unless hash.call(path) == expected
  end
  [name, name + '.provenance.json', name + '.provenance.json.sha256'].each do |entry|
    path = File.join(dir, entry)
    reject_symlinks(path)
    abort "unsafe wrap entry: #{path}" if File.exist?(path) && !File.file?(path)
  end
end
FileUtils.mkdir_p(dir)
outputs.each do |name, info|
  output = File.join(dir, name)
  paths = [File.join(results, name), File.join(results, 'status.log'), File.join(source, info.fetch('source')), pswrap, tar, receipt, manifest].map { |p| File.realpath(p) }
  inputs = paths.to_h { |p| [p, hash.call(p)] }
  FileUtils.cp(File.join(results, name), output)
  abort 'wrap input changed during staging' unless inputs.all? { |p, h| hash.call(p) == h }
  File.write(output + '.provenance.json', JSON.pretty_generate('inputs' => inputs, 'output_sha256' => hash.call(output)) + "\n")
  abort 'wrap receipt failed' unless system('ruby', File.join(__dir__, 'check-appkit-receipts.rb'), '--seal', output)
end
