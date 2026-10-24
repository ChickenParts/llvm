#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-stdio-groups.rb --source-root DIR --manifest FILE'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!

abort 'expected --source-root and --manifest' unless
  options[:source_root] && options[:manifest] && ARGV.empty?

source_root = File.realpath(options[:source_root])
libc_root = File.realpath(File.join(source_root, 'libc-34.1', 'libc'))

def read_manifest(path)
  entries = []
  File.foreach(path).with_index(1) do |line, line_number|
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?('#')

    relative, expected_sha = stripped.split(/\s+/, 2)
    unless relative && expected_sha&.match?(/\A[0-9a-f]{64}\z/)
      abort "malformed stdio manifest row #{line_number}: #{line.strip}"
    end
    unless relative.match?(%r{\A(?:stdio|next/stdio)/[A-Za-z0-9_.-]+\.c\z})
      abort "unexpected stdio manifest path at row #{line_number}: #{relative}"
    end
    entries << [relative, expected_sha]
  end
  entries
end

def makefile_cfiles(path, group)
  abort "#{group} Makefile is not a regular file" unless File.file?(path)
  contents = File.read(path)
  match = contents.match(/^CFILES\s*=\s*(.*?)^SFILES\s*=/m)
  abort "#{group} Makefile has no CFILES section ending before SFILES" unless match

  names = match[1].gsub(/\\[ \t]*\n/, ' ').split
  unless names.all? { |name| File.basename(name) == name && name.end_with?('.c') }
    abort "#{group} CFILES must contain only basename .c entries"
  end
  names
end

entries = read_manifest(options[:manifest])
if entries.map(&:first).uniq.length != entries.length
  abort 'stdio manifest contains duplicate source paths'
end

groups = {
  'stdio' => { prefix: 'stdio/', count: 38 },
  'next/stdio' => { prefix: 'next/stdio/', count: 1 }
}
groups.each do |group, config|
  selected = entries.select { |relative, _sha| relative.start_with?(config[:prefix]) }
  if selected.length != config[:count]
    abort "#{group} manifest count mismatch: expected #{config[:count]}, got #{selected.length}"
  end

  makefile = File.join(libc_root, group, 'Makefile')
  makefile_real = File.realpath(makefile)
  unless makefile_real.start_with?(libc_root + File::SEPARATOR)
    abort "#{group} Makefile is outside the original libc tree"
  end
  makefile_names = makefile_cfiles(makefile, group)
  manifest_names = selected.map { |relative, _sha| File.basename(relative) }
  unless manifest_names == makefile_names
    abort "#{group} CFILES mismatch: Makefile=#{makefile_names.join(',')} " \
          "manifest=#{manifest_names.join(',')}"
  end

  selected.each do |relative, expected_sha|
    source = File.realpath(File.join(libc_root, relative))
    unless source.start_with?(libc_root + File::SEPARATOR) && File.file?(source)
      abort "#{group} source is outside original libc tree or is not a file: #{relative}"
    end
    actual_sha = Digest::SHA256.file(source).hexdigest
    unless actual_sha == expected_sha
      abort "source SHA-256 mismatch for #{relative}: expected #{expected_sha}, got #{actual_sha}"
    end
  end
end

puts 'verified 38 original libc/stdio CFILES and 1 original libc/next/stdio CFILE'
