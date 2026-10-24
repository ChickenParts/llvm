#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-archive-tools-graph.rb --enabled-build DIR --disabled-build DIR'
  parser.on('--enabled-build DIR') { |value| options[:enabled] = value }
  parser.on('--disabled-build DIR') { |value| options[:disabled] = value }
end.parse!

abort 'expected --enabled-build, --disabled-build, and no extra arguments' unless
  options[:enabled] && options[:disabled] && ARGV.empty?

def target_names(build)
  output, status = Open3.capture2('ninja', '-C', build, '-t', 'targets', 'all')
  abort "could not inspect Ninja targets in #{build}: #{output}" unless status.success?
  output.lines.map { |line| line.split(':', 2).first }
end

enabled_build = File.realpath(options.fetch(:enabled))
enabled_targets = target_names(enabled_build)
disabled_build = File.realpath(options.fetch(:disabled))
disabled_targets = target_names(disabled_build)

required = %w[
  nextstep-original-libc-archive-tools
  nextstep-original-libc-archive-tools-source-identity
  nextstep-original-libc-archive-ansi-test
  nextstep-test-original-libc-archive-tools
]
missing = required - enabled_targets
abort "enabled archive-tools configuration lacks Ninja targets: #{missing.join(', ')}" unless
  missing.empty?
tool_dependencies, status = Open3.capture2('ninja', '-C', enabled_build, '-t', 'query',
  'nextstep-original-libc-archive-tools')
abort "could not inspect archive-tools dependencies: #{tool_dependencies}" unless status.success?
if tool_dependencies.include?('next_original_archive_ansi_test')
  abort 'five-tool target must not depend on the separately blocked ANSI declaration object'
end

unexpected = required & disabled_targets
abort "default-off archive-tools configuration exposes targets: #{unexpected.join(', ')}" unless
  unexpected.empty?

cache = File.read(File.join(disabled_build, 'CMakeCache.txt'))
unless cache.match?(/^NEXT_ENABLE_ORIGINAL_LIBC_ARCHIVE_TOOLS:BOOL=OFF$/)
  abort 'NEXT_ENABLE_ORIGINAL_LIBC_ARCHIVE_TOOLS must default to OFF'
end

puts 'original archive-tools Ninja targets are opt-in and default off'
