#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'tmpdir'
require 'rbconfig'

root = File.realpath(ARGV.fetch(0, '/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8'))
helper = File.join(__dir__, 'approved_repairs.rb')
Dir.mktmpdir('windowserver-repairs-', '/mnt/build/llvm') do |tmp|
  source = File.join(tmp, 'source')
  FileUtils.mkdir_p(File.join(source, 'fonts'))
  %w[cacheimpl.c fontshow.c].each { |f| FileUtils.cp(File.join(root, 'fonts', f), File.join(source, 'fonts', f)) }
  fixture_scripts = File.join(tmp, 'fixture', 'scripts')
  fixture_patches = File.join(tmp, 'fixture', 'approved-repairs')
  FileUtils.mkdir_p(fixture_scripts)
  FileUtils.mkdir_p(fixture_patches)
  FileUtils.cp(helper, File.join(fixture_scripts, 'approved_repairs.rb'))
  FileUtils.cp(Dir[File.join(__dir__, '..', 'approved-repairs', '*.patch')], fixture_patches)
  helper = File.join(fixture_scripts, 'approved_repairs.rb')
  output = File.join(tmp, 'derived')
  run = lambda do |profile, mode = '--stage', origin = source, dest = output|
    Open3.capture2e(RbConfig.ruby, helper, '--source-root', origin, '--output-dir', dest, '--profile', profile, mode)
  end
  %w[cacheimpl fontshow].each do |profile|
    text, status = run.call(profile)
    abort "#{profile}: #{text}" unless status.success?
    text, status = run.call(profile, '--verify')
    abort "#{profile} verify: #{text}" unless status.success?
  end
  %w[cacheimpl fontshow].each do |selected|
    other = selected == 'cacheimpl' ? 'fontshow' : 'cacheimpl'
    path = File.join(output, "#{other}.c")
    bytes = File.binread(path)
    File.binwrite(path, 'tampered')
    %w[--verify --stage].each do |mode|
      text, status = run.call(selected, mode)
      abort "#{selected} #{mode} accepted tampered #{other}" if status.success?
    end
    File.binwrite(path, bytes)
    File.unlink(path)
    File.symlink(File.join(source, 'fonts', "#{other}.c"), path)
    text, status = run.call(selected, '--verify')
    abort "#{selected} accepted symlinked #{other}" if status.success?
    File.unlink(path)
    File.binwrite(path, bytes)
  end
  text, status = run.call('unknown')
  abort 'unknown profile accepted' if status.success?
  text, status = run.call('cacheimpl', '--stage', source, File.join(source, 'derived'))
  abort 'overlap accepted' if status.success?
  text, status = run.call('cacheimpl', '--stage', source, fixture_patches)
  abort 'repair-input overlap accepted' if status.success?
  File.symlink(output, File.join(tmp, 'alias'))
  text, status = run.call('cacheimpl', '--verify', source, File.join(tmp, 'alias'))
  abort 'symlink output accepted' if status.success?
  File.write(File.join(output, 'unexpected'), 'unexpected')
  text, status = run.call('cacheimpl', '--verify')
  abort 'unexpected output accepted' if status.success?
  File.unlink(File.join(output, 'unexpected'))
  patch = File.join(fixture_patches, 'cacheimpl.patch')
  File.open(patch, 'ab') { |f| f.write('tampered') }
  text, status = run.call('cacheimpl', '--verify')
  abort 'tampered patch accepted' if status.success?
  FileUtils.cp(File.join(__dir__, '..', 'approved-repairs', 'cacheimpl.patch'), patch)
  File.binwrite(File.join(output, 'cacheimpl.c'), 'tampered')
  text, status = run.call('cacheimpl', '--verify')
  abort 'tampered result accepted' if status.success?
  File.binwrite(File.join(source, 'fonts', 'fontshow.c'), 'tampered')
  text, status = run.call('fontshow', '--verify')
  abort 'tampered original accepted' if status.success?
end
puts 'approved repair tests passed'
