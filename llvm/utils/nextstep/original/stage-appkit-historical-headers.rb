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
roots = {'objc' => File.join(source, 'objc-34'), 'dpsclient' => File.join(dps, 'dpsclient-49'),
         'windowserver' => File.join(dps, 'ps-45.8/include')}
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
appkit = File.join(source, 'appkit-105.2')
makefile = File.read(File.join(appkit, 'Makefile'))
abort 'AppKit Makefile mismatch' unless Digest::SHA256.hexdigest(makefile) == expected.fetch('makefile_sha256')
expected.fetch('groups').each do |group, files|
  abort "invalid group #{group}" unless %w[PUBLIC_CLASSES LOCAL_CLASSES PRIVATE_CLASSES OTHER_MFILES].include?(group)
  match = makefile.match(/^#{group}\s*=\s*\\\n((?:[^\n]*\\\n)*[^\n]*)/) or abort "missing group #{group}"
  members = match[1].scan(/\b[A-Za-z0-9_]+\.m\b/)
  files.each do |name, record|
    abort "invalid AppKit source #{name}" unless File.basename(name) == name && members.include?(name)
    path = File.join(appkit, name)
    abort "AppKit source mismatch: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == record.fetch('sha256')
  end
end
links['objc/zone.h'] = zone
defaults = File.realpath(File.join(source, 'libdb-25/defaults.h'))
abort 'defaults header mismatch' unless Digest::SHA256.file(defaults).hexdigest == expected.fetch('defaults_sha256')
shlib = File.realpath(File.join(source, 'libNeXT-52.2/shlib.h'))
abort 'shlib header mismatch' unless Digest::SHA256.file(shlib).hexdigest == expected.fetch('shlib_sha256')
links['defaults.h'] = defaults
ldsyms = File.realpath(File.join(source, 'cc-31.1/include/ldsyms.h'))
abort 'ldsyms header mismatch' unless Digest::SHA256.file(ldsyms).hexdigest == expected.fetch('ldsyms_sha256')
links['ldsyms.h'] = ldsyms
libnext_makefile = File.join(source, 'libNeXT-52.2/Makefile')
abort 'libNeXT recipe mismatch' unless Digest::SHA256.file(libnext_makefile).hexdigest == expected.fetch('libnext_makefile_sha256')
minor_version = File.basename(File.dirname(libnext_makefile)).split('-', 2).last
abort 'libNeXT minor version mismatch' unless minor_version == expected.fetch('minor_version_string')
abort 'unexpected staged namespace' unless (Dir.children(stage) - roots.keys - ['defaults.h', 'ldsyms.h']).empty?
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
