#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
require 'tempfile'
checker, manifest, source, kernel, sound, sdk = ARGV
abort 'missing arguments' unless sdk
base = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sound-root', sound, '--sdk-root', sdk]
out, err, status = Open3.capture3(*base)
abort "valid inputs rejected: #{out} #{err}" unless status.success?
json = JSON.parse(File.read(manifest))
json.fetch('inputs')[0]['sha256'] = '0' * 64
Tempfile.create(['sound-bad', '.json']) do |file|
  file.write(JSON.generate(json)); file.flush
  bad = base.dup; bad[bad.index(manifest)] = file.path
  _, err, status = Open3.capture3(*bad)
  abort "changed input accepted or incorrect failure: #{err}" if status.success? || !err.include?('changed or missing input')
end
puts 'sound input mutation rejected'
