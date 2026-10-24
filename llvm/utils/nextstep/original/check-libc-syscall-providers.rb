#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-syscall-providers.rb --source-root DIR --manifest FILE [--archive FILE --ar FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
end.parse!

abort 'expected --source-root and --manifest' unless
  options[:source_root] && options[:manifest] && ARGV.empty?
if options.key?(:archive)
  abort 'archive validation requires --ar and --nm' unless
    %i[ar nm].all? { |key| options.key?(key) }
else
  abort '--ar/--nm require --archive' if %i[ar nm].any? { |key| options.key?(key) }
end

source_root = File.realpath(options.fetch(:source_root))
libc_root = File.realpath(File.join(source_root, 'libc-34.1', 'libc'))
sys_root = File.realpath(File.join(libc_root, 'next', 'sys'))
unless libc_root.start_with?(source_root + File::SEPARATOR) &&
       sys_root.start_with?(libc_root + File::SEPARATOR)
  abort 'original next/sys source tree escapes the qualified source root'
end
manifest_path = File.realpath(options.fetch(:manifest))

entries = []
manifest_sha = nil
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  group, name, sha = stripped.split(/\s+/)
  unless group && name && sha&.match?(/\A[0-9a-f]{64}\z/) &&
         stripped.split(/\s+/).length == 3
    abort "malformed syscall provider manifest row #{line_number}: #{line.strip}"
  end
  if group == 'MAKEFILE'
    abort 'syscall provider manifest must pin exactly one next/sys Makefile' if manifest_sha
    abort "unexpected syscall provider Makefile name: #{name}" unless name == 'Makefile'
    manifest_sha = sha
    next
  end
  unless %w[CFILES SFILES].include?(group) &&
         name.match?(/\A[A-Za-z0-9_.-]+\.(?:c|s)\z/) &&
         ((group == 'CFILES' && name.end_with?('.c')) ||
          (group == 'SFILES' && name.end_with?('.s')))
    abort "unexpected syscall provider manifest row #{line_number}: #{stripped}"
  end
  entries << [group, name, sha]
end
abort 'syscall provider manifest is missing its Makefile SHA-256' unless manifest_sha
abort 'syscall provider manifest contains duplicate source paths' unless
  entries.map { |group, name, _sha| [group, name] }.uniq.length == entries.length

expected_sources = {
  'CFILES' => %w[gettimeofday.c],
  'SFILES' => %w[getrlimit.s write.s _exit.s cerror.s]
}
expected_sources.each do |group, expected_names|
  selected = entries.select { |row_group, _name, _sha| row_group == group }
                    .map { |_row_group, name, _sha| name }
  unless selected == expected_names
    abort "#{group} selected membership mismatch: expected=#{expected_names.inspect} actual=#{selected.inspect}"
  end
end
unless entries.map(&:first).sort == (['CFILES'] + ['SFILES'] * 4).sort
  abort 'syscall provider manifest must contain exactly one CFILES and four SFILES'
end

makefile = File.join(sys_root, 'Makefile')
actual_makefile_sha = Digest::SHA256.file(makefile).hexdigest
unless actual_makefile_sha == manifest_sha
  abort "original next/sys Makefile SHA-256 mismatch: expected #{manifest_sha}, got #{actual_makefile_sha}"
end

def makefile_group(path, group, next_group)
  abort "original next/sys Makefile is not a regular file: #{path}" unless File.file?(path)
  contents = File.binread(path)
  match = contents.match(/^#{group}\s*=\s*(.*?)^#{next_group}\s*=/m)
  abort "original next/sys Makefile has no #{group} section ending before #{next_group}" unless match

  names = match[1].gsub(/\\[ \t]*\n/, ' ').split
  unless names.all? { |name| File.basename(name) == name && name.end_with?(group == 'CFILES' ? '.c' : '.s') }
    abort "original next/sys #{group} contains unexpected entries"
  end
  abort "original next/sys #{group} contains duplicate entries" unless names.uniq == names
  names
end

makefile_groups = {
  'CFILES' => makefile_group(makefile, 'CFILES', 'SFILES'),
  'SFILES' => makefile_group(makefile, 'SFILES', 'DERIVED')
}
expected_sources.each do |group, names|
  recipe_names = makefile_groups.fetch(group)
  missing = names - recipe_names
  unless missing.empty?
    abort "#{group} membership mismatch: selected members absent from original Makefile: #{missing.join(',')}"
  end
  recipe_selection = recipe_names.select { |name| names.include?(name) }
  unless recipe_selection == names
    abort "#{group} selected source order mismatch: expected=#{names.inspect} actual=#{recipe_selection.inspect}"
  end
end

entries.each do |group, name, expected_sha|
  source = File.realpath(File.join(sys_root, name))
  unless source.start_with?(sys_root + File::SEPARATOR) && File.file?(source)
    abort "#{group} source is outside the original next/sys tree or is not a file: #{name}"
  end
  actual_sha = Digest::SHA256.file(source).hexdigest
  unless actual_sha == expected_sha
    abort "source SHA-256 mismatch for next/sys/#{name}: expected #{expected_sha}, got #{actual_sha}"
  end
end

unless options.key?(:archive)
  puts 'verified original next/sys selected CFILES/SFILES membership and source SHA-256'
  exit 0
end

%i[archive ar nm].each do |key|
  path = options.fetch(key)
  abort "missing #{key}: #{path}" unless File.file?(path)
end

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  unless status.success?
    warn(stderr)
    abort "command failed (#{status}): #{command.join(' ')}"
  end
  stdout
end

members = run!(options.fetch(:ar), 't', options.fetch(:archive)).lines
  .map(&:strip).reject(&:empty?)
abort 'syscall provider archive contains duplicate members' unless members.uniq == members
member_stems = members.map do |member|
  File.basename(member).sub(/(?:\.c)?\.(?:obj|o)\z/, '')
end
expected_member_stems = %w[gettimeofday getrlimit write _exit cerror]
unless member_stems.sort == expected_member_stems.sort
  abort "archive membership mismatch: expected=#{expected_member_stems.sort.inspect} actual=#{member_stems.sort.inspect}"
end

symbols_from = lambda do |text|
  text.lines.filter_map do |line|
    columns = line.split
    next unless columns.length >= 2 && columns[-2].match?(/\A[A-Za-z?]\z/)
    { type: columns[-2], name: columns[-1] }
  end
end
defined = symbols_from.call(run!(options.fetch(:nm), '-g', '--defined-only', options.fetch(:archive)))
undefined_text = run!(options.fetch(:nm), '-g', '--undefined-only', options.fetch(:archive))
undefined = undefined_text.lines.filter_map do |line|
  columns = line.split
  next if columns.empty? || (columns.length == 1 && columns.first.end_with?(':'))

  if columns.length == 1
    { type: 'U', name: columns.first }
  elsif columns[-2] == 'U'
    { type: 'U', name: columns.last }
  end
end
expected_defined = %w[__exit _getrlimit _write cerror _gettimeofday]
actual_defined = defined.map { |symbol| symbol.fetch(:name) }.uniq.sort
unless actual_defined == expected_defined.sort
  abort "provider definitions mismatch: expected=#{expected_defined.sort.inspect} actual=#{actual_defined.inspect}"
end
expected_undefined = %w[cerror _cthread_set_errno_self _errno _localtime _syscall]
actual_undefined = undefined.map { |symbol| symbol.fetch(:name) }.uniq.sort
unless actual_undefined == expected_undefined.sort
  abort "provider unresolved-symbol contract mismatch: expected=#{expected_undefined.sort.inspect} actual=#{actual_undefined.inspect}"
end

puts "validated #{members.length} original next/sys provider archive members, #{expected_defined.length} definitions, and #{expected_undefined.length} unresolved providers"
