#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
end.parse!

%i[ar nm archive].each do |key|
  abort("missing --#{key}") unless options[key]
  abort("missing #{options[key]}") unless File.file?(options[key])
end

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  unless status.success?
    warn(stderr)
    abort("command failed (#{status}): #{command.join(' ')}")
  end
  stdout
end

expected_members = %w[
  cprocs.o cthreads.o threads_data.o mig_support.o stack.o
  cthreads_sync.o cthreads_time.o sched.o ipc.o unix.o spin.o thread.o
  csw.o lock.o
]
members = run!(options[:ar], 't', options[:archive]).lines.map(&:strip)
unless members.length == expected_members.length && members.sort == expected_members.sort
  missing = expected_members - members
  extra = members - expected_members
  abort("thread archive membership mismatch; missing=#{missing.inspect}, extra=#{extra.inspect}")
end

defined = run!(options[:nm], '-g', '--defined-only', options[:archive])
%w[_spin_lock _spin_unlock _mutex_try_lock].each do |symbol|
  unless defined.lines.any? { |line| line.match?(/(?:^|\s)#{Regexp.escape(symbol)}(?:\s|$)/) }
    abort("original next/lock.s definition is missing from thread archive: #{symbol}")
  end
end

undefined = run!(options[:nm], '-u', options[:archive])
if undefined.match?(/(?:^|\s)_cthread_sp(?:\s|$)/)
  abort('thread archive leaves _cthread_sp unresolved; original compiler-inline handling is required')
end

puts "validated #{members.length} original libc/threads archive members and NeXT lock definitions"
