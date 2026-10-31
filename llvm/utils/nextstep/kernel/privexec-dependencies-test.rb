#!/usr/bin/env ruby
require 'shellwords'
build, source, mode = ARGV
abort 'usage: privexec-dependencies-test.rb BUILD SOURCE on|off' unless %w[on off].include?(mode)
original_header = File.join(source, 'sys/proc.h')
overlay_header = File.join(build, 'source-fixes/privexec/sys/proc.h')
expected_header = mode == 'on' ? overlay_header : original_header
objects = %w[init_main kern_fork kern_prot]
objects << 'ipc_tt' if mode == 'on'
objects.each do |object|
  depfile = File.join(build, 'kernel', "#{object}.o.d")
  deps = Shellwords.split(File.read(depfile).gsub(/\\\r?\n/, ' ').split(':', 2).fetch(1))
  raise "#{object}: missing selected proc header" unless deps.include?(expected_header)
  other = mode == 'on' ? original_header : overlay_header
  raise "#{object}: unexpected other proc header" if deps.include?(other)
end
if mode == 'on'
  Dir.glob(File.join(build, 'kernel/*.o.d')).each do |depfile|
    deps = Shellwords.split(File.read(depfile).gsub(/\\\r?\n/, ' ').split(':', 2).fetch(1))
    raise "#{depfile}: archived header bypassed overlay" if deps.include?(original_header)
  end
end
puts "privexec #{mode} header dependencies verified"
