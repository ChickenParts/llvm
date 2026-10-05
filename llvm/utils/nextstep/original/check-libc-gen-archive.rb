#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'

def makefile_cfiles(makefile)
  lines = makefile.lines
  assignments = lines.each_index.select { |index| lines[index].start_with?('CFILES=') }
  abort "Makefile must have one CFILES assignment, found #{assignments.length}" unless assignments.length == 1
  index = assignments.fetch(0)
  text = +''
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES=/, '') if index == assignments.fetch(0)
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
  parser.banner = 'Usage: check-libc-gen-archive.rb --ar FILE --archive FILE --makefile FILE --receipt FILE'
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
  parser.on('--makefile FILE') { |value| options[:makefile] = value }
  parser.on('--receipt FILE') { |value| options[:receipt] = value }
end.parse!

required = %i[ar archive makefile receipt]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

cfiles = makefile_cfiles(File.binread(options.fetch(:makefile)))
abort "libc/gen Makefile has #{cfiles.length} CFILES, expected 71" unless cfiles.length == 71
abort 'libc/gen Makefile has duplicate CFILES' unless cfiles.uniq == cfiles
receipt = JSON.parse(File.binread(options.fetch(:receipt)))
abort 'wrong libc/gen adapter receipt schema' unless
  receipt.fetch('schema') == 'llvm-nextstep-libc-gen-adapter-v1'
abort 'adapter receipt no longer matches the Makefile CFILES list' unless
  receipt.fetch('makefile_cfiles') == cfiles

stdout, stderr, status = Open3.capture3(options.fetch(:ar), 't', options.fetch(:archive))
abort "llvm-ar could not list archive: #{stderr}#{stdout}" unless status.success?
members = stdout.lines.map(&:strip).reject(&:empty?)
abort 'archive contains duplicate members' unless members.uniq == members
expected_by_extension = %w[obj o].map do |extension|
  cfiles.map { |name| "#{name}.#{extension}" }
end
expected = expected_by_extension.find { |candidate| candidate.sort == members.sort }
unless expected && expected.length == members.length
  missing_obj = expected_by_extension.first - members
  extra = members - expected_by_extension.first
  abort "archive members do not match all 71 Makefile units (missing=#{missing_obj.join(',')} extra=#{extra.join(',')})"
end

puts "Verified original libc/gen archive: #{members.length} members match all #{cfiles.length} Makefile CFILES"
