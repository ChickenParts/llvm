#!/usr/bin/env ruby
require 'json'
require 'open3'
require 'tempfile'
checker, manifest, source, kernel, streams, sdk = ARGV
abort 'usage: checker manifest source kernel streams sdk' unless sdk
base = ['ruby', checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--streams-root', streams, '--sdk-root', sdk]
out, err, status = Open3.capture3(*base)
abort "valid inputs rejected: #{out} #{err}" unless status.success?
json = JSON.parse(File.read(manifest))
json['inputs'][0]['sha256'] = '0' * 64
Tempfile.create(['streams-bad', '.json']) do |file|
  file.write(JSON.generate(json)); file.flush
  bad = base.dup; bad[bad.index(manifest)] = file.path
  _, err, status = Open3.capture3(*bad)
  abort 'changed pin was accepted' if status.success?
  abort "incorrect failure: #{err}" unless err.include?('changed or missing input')
end
puts 'streams input identity tests passed'
