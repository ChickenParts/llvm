#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'

EXPECTED_CFILES = %w[
  inet_addr.c inet_network.c inet_netof.c inet_ntoa.c inet_lnaof.c inet_makeaddr.c
].freeze

def makefile_cfiles(makefile)
  lines = File.binread(makefile).lines
  assignments = lines.each_index.select { |index| lines[index].match?(/\ACFILES\s*=/) }
  abort "original inet Makefile must have one CFILES assignment, found #{assignments.length}" unless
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
    abort 'unterminated original inet Makefile CFILES continuation' if index >= lines.length
  end
  text.split
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-inet-archive.rb --ar PATH --archive PATH --makefile PATH'
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--makefile PATH') { |value| options[:makefile] = value }
end.parse!

required = %i[ar archive makefile]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

cfiles = makefile_cfiles(options.fetch(:makefile))
abort 'original inet Makefile contains duplicate CFILES' unless cfiles.uniq == cfiles
unless cfiles == EXPECTED_CFILES
  abort "original inet Makefile CFILES differ from the pinned six-unit recipe (#{cfiles.join(' ')})"
end

stdout, stderr, status = Open3.capture3(options.fetch(:ar), 't', options.fetch(:archive))
abort "llvm-ar could not list original inet archive: #{stderr}#{stdout}" unless status.success?
members = stdout.lines.map(&:strip).reject(&:empty?)
expected_members = EXPECTED_CFILES.map { |source| "#{source}.obj" }
unless members == expected_members
  abort "original inet archive members differ from ordered CFILES (expected=#{expected_members.join(',')} actual=#{members.join(',')})"
end

puts "Verified original libc/inet archive: units=#{members.length} ordered CFILES match"
