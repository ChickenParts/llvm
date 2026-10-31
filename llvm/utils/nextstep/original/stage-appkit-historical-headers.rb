#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'fileutils'
source, dps, build, manifest = ARGV
abort 'expected source, DPS, build and manifest' unless ARGV.size == 4
build = File.realpath(build)
stage = File.join(build, 'appkit-historical-headers')
abort 'refusing symlinked header stage' if File.symlink?(stage)
FileUtils.mkdir_p(stage)
expected = JSON.parse(File.read(manifest))
roots = {'objc' => File.join(source, 'objc-34'), 'dpsclient' => File.join(dps, 'dpsclient-49')}
links = {}
roots.each do |namespace, root|
  expected.fetch(namespace).each do |name, hash|
    abort "invalid header name #{name}" unless File.basename(name) == name
    path = File.realpath(File.join(root, name))
    abort "header mismatch: #{path}" unless Digest::SHA256.file(path).hexdigest == hash
    links[File.join(namespace, name)] = path
  end
end
zone = File.realpath(File.join(source, 'libc-34.1/usr.include/zone.h'))
rect = File.join(source, 'appkit-105.2/rect.m')
abort 'zone mismatch' unless Digest::SHA256.file(zone).hexdigest == expected.fetch('zone_sha256')
abort 'rect source mismatch' unless Digest::SHA256.file(rect).hexdigest == expected.fetch('rect_sha256')
links['objc/zone.h'] = zone
abort 'unexpected staged namespace' unless (Dir.children(stage) - roots.keys).empty?
roots.each_key do |namespace|
  dir = File.join(stage, namespace)
  next unless File.directory?(dir) && !File.symlink?(dir)
  names = links.keys.select { |key| File.dirname(key) == namespace }.map { |key| File.basename(key) }
  abort "unexpected staged header in #{dir}" unless (Dir.children(dir) - names).empty?
end
links.each do |relative, target|
  dir = File.join(stage, File.dirname(relative))
  abort "refusing symlinked namespace: #{dir}" if File.symlink?(dir)
  FileUtils.mkdir_p(dir)
  dest = File.join(stage, relative)
  if File.symlink?(dest)
    abort "wrong staged header: #{dest}" unless File.realpath(dest) == target
  else
    abort "refusing existing staged header: #{dest}" if File.exist?(dest)
    File.symlink(target, dest)
  end
end
puts 'Original AppKit header namespaces verified'
