#!/usr/bin/env ruby
require 'json'
require 'open3'
require 'tempfile'
checker, manifest, source, kernel, sdk = ARGV
abort 'missing test inputs' unless sdk
args = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sdk-root', sdk]
_, err, st = Open3.capture3(*args)
abort "valid inputs rejected: #{err}" unless st.success?
j = JSON.parse(File.read(manifest)); j['inputs'][0]['sha256'] = '0' * 64
Tempfile.create(['tail-pin', '.json']) do |f|
  f.write(JSON.generate(j)); f.flush
  bad = args.dup; bad[bad.index(manifest)] = f.path
  _, err, st = Open3.capture3(*bad)
  abort "changed pin was accepted: #{err}" if st.success? || !err.include?('changed or missing input')
end
puts 'runtime tail input tests passed'
