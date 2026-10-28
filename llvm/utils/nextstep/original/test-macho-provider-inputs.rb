#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
checker, manifest, source, kernel, sdk = ARGV
abort 'missing test inputs' unless sdk
Dir.mktmpdir('macho-inputs-') do |tmp|
  roots = {'source'=>source, 'kernel'=>kernel, 'sdk'=>sdk}
  copy = roots.transform_values.with_index { |_, i| File.join(tmp, "root#{i}") }
  copy.each_value { |p| FileUtils.mkdir_p(p) }
  m = JSON.parse(File.read(manifest))
  m.fetch('inputs').each do |entry|
    dest = File.join(copy.fetch(entry.fetch('root')), entry.fetch('path'))
    FileUtils.mkdir_p(File.dirname(dest)); FileUtils.cp(File.join(roots.fetch(entry['root']), entry['path']), dest)
  end
  mf = File.join(tmp, 'manifest.json')
  run = -> { File.write(mf, JSON.generate(m)); Open3.capture3(RbConfig.ruby, checker, '--manifest', mf, '--source-root', copy['source'], '--kernel-root', copy['kernel'], '--sdk-root', copy['sdk']) }
  _, err, status = run.call
  abort "valid inputs rejected: #{err}" unless status.success?
  pin = m.fetch('inputs').first; saved = pin.fetch('sha256'); pin['sha256'] = '0' * 64
  _, err, status = run.call
  abort "changed pin accepted: #{err}" if status.success? || !err.include?('changed or missing input')
  pin['sha256'] = saved
  recipe = m.fetch('inputs').find { |entry| entry['path'].end_with?('/next/gen/Makefile') }
  path = File.join(copy.fetch('source'), recipe.fetch('path'))
  contents = File.read(path).sub('getsegbyname.c', 'missing.c'); File.write(path, contents)
  recipe['sha256'] = Digest::SHA256.file(path).hexdigest
  _, err, status = run.call
  abort "removed CFILES member accepted: #{err}" if status.success? || !err.include?('CFILES')
end
puts 'Mach-O provider input identity and CFILES membership tests passed'
