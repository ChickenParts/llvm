#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'

COMPONENT_CFILES = {
  'ns' => %w[ns_addr.c ns_ntoa.c],
  'des' => %w[des_crypt.c des_soft.c]
}.freeze

def makefile_cfiles(makefile)
  lines = File.binread(makefile).lines
  assignments = lines.each_index.select { |index| lines[index].match?(/\ACFILES\s*=/) }
  abort "Makefile must have one CFILES assignment, found #{assignments.length}" unless
    assignments.length == 1

  index = assignments.fetch(0)
  text = +''
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES\s*=\s*/, '') if index == assignments.fetch(0)
    continued = line.match?(/\\\s*\z/)
    text << line.sub(/\\\s*\z/, ' ')
    break unless continued
    index += 1
    abort 'unterminated Makefile CFILES continuation' if index >= lines.length
  end
  text.split
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ns-des-archive.rb --group ns|des --ar PATH --archive PATH --makefile PATH'
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--makefile PATH') { |value| options[:makefile] = value }
end.parse!

abort 'missing required option' unless %i[group ar archive makefile].all? { |key| options.key?(key) }
abort 'unknown libc component group' unless COMPONENT_CFILES.key?(options[:group])
abort 'all paths must be absolute' unless %i[ar archive makefile].all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
%i[ar archive makefile].each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

expected_cfiles = COMPONENT_CFILES.fetch(options.fetch(:group))
cfiles = makefile_cfiles(options.fetch(:makefile))
abort 'Makefile CFILES contains duplicates' unless cfiles.uniq == cfiles
unless cfiles == expected_cfiles
  abort "original libc/#{options[:group]} CFILES differ from the pinned recipe (#{cfiles.join(' ')})"
end

stdout, stderr, status = Open3.capture3(options.fetch(:ar), 't', options.fetch(:archive))
abort "llvm-ar could not list libc/#{options[:group]} archive: #{stderr}#{stdout}" unless
  status.success?
members = stdout.lines.map(&:strip).reject(&:empty?)
expected_members = expected_cfiles.map { |source| "#{source}.obj" }
unless members == expected_members
  abort "libc/#{options[:group]} archive members differ from ordered CFILES (expected=#{expected_members.join(',')} actual=#{members.join(',')})"
end

puts "Verified original libc/#{options[:group]} archive: units=#{members.length} ordered CFILES match"
