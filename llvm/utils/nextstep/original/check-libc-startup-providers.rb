#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-startup-providers.rb --source-root DIR --kernel-root DIR --mig-dir DIR --release-dir DIR --sysroot DIR --manifest FILE [--archive FILE --ar FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--mig-dir DIR') { |value| options[:mig_dir] = value }
  parser.on('--release-dir DIR') { |value| options[:release_dir] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
end.parse!

required_roots = %i[source_root kernel_root mig_dir release_dir sysroot manifest]
abort 'missing required option' unless required_roots.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:archive)
  abort 'archive validation requires --ar and --nm' unless
    %i[ar nm].all? { |key| options.key?(key) }
else
  abort '--ar/--nm require --archive' if %i[ar nm].any? { |key| options.key?(key) }
end

root_paths = {}
%I[source_root kernel_root mig_dir release_dir sysroot].each do |key|
  path = options.fetch(key)
  abort "#{key} must name a directory: #{path}" unless File.directory?(path)
  root_paths[key] = File.realpath(path)
end
source_root = root_paths.fetch(:source_root)
libc_root = File.realpath(File.join(source_root, 'libc-34.1', 'libc'))
usr_root = File.realpath(File.join(source_root, 'libc-34.1', 'usr.include'))
unless libc_root.start_with?(source_root + File::SEPARATOR) &&
       usr_root.start_with?(source_root + File::SEPARATOR)
  abort 'original libc source trees escape the qualified source root'
end
root_dirs = {
  'libc' => libc_root,
  'usr' => usr_root,
  'kernel' => root_paths.fetch(:kernel_root),
  'mig' => root_paths.fetch(:mig_dir),
  'release' => root_paths.fetch(:release_dir),
  'sysroot' => root_paths.fetch(:sysroot)
}
manifest_path = File.realpath(options.fetch(:manifest))

expected_sources = %w[
  ansi/atexit.c gen/abort.c gen/perror.c gen/isatty.c
  next/gen/ecvt.c next/gen/isinf.c next/gen/isnan.c next/gen/setjmperr.c
  next/gen/strcpy.s next/gen/strlen.s next/ansi/memset.s
  next/sys/close.s next/sys/fstat.s next/sys/getdtablesize.s
  gen/ctype_.c gen/errlst.c ansi/raise.c gen/signal.c
  next/sys/ioctl.s next/sys/sigblock.s next/sys/sigsetmask.s
  next/sys/writev.s next/sys/sigvec.c next/sys/sigcatch.c
  next/sys/sigtramp.s next/sys/syscall.s next/sys/kill.s next/sys/getpid.s
  next/gen/_dbltopdfp.s gen/errstrings.c
].freeze
expected_header_paths = {
  'kernel' => %w[
    machine/signal.h next/syscall_sw.h sys/errno.h sys/ioctl.h sys/signal.h
    sys/ttychars.h sys/ttydev.h sys/types.h sys/uio.h
  ],
  'libc' => %w[
    gen/errlst.h next/sys/SYS.h next/sys/cframe.h next/sys/syscall.h
  ],
  'usr' => %w[
    ctype.h errno.h sgtty.h signal.h stddef.h stdlib.h syscall.h
  ]
}.freeze
expected_makefiles = expected_sources.map { |path| File.dirname(path) }
  .uniq.sort.map { |directory| "#{directory}/Makefile" }

makefiles = {}
sources = []
headers = []
symbols = []
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split(/\s+/)
  kind = fields.shift
  case kind
  when 'MAKEFILE'
    relative, sha = fields
    unless relative && sha&.match?(/\A[0-9a-f]{64}\z/) && fields.length == 2
      abort "malformed startup provider Makefile row #{line_number}: #{stripped}"
    end
    abort "unexpected startup provider Makefile path: #{relative}" unless
      expected_makefiles.include?(relative)
    abort "duplicate startup provider Makefile row: #{relative}" if makefiles.key?(relative)
    makefiles[relative] = sha
  when 'SOURCE'
    relative, sha = fields
    unless relative && sha&.match?(/\A[0-9a-f]{64}\z/) && fields.length == 2 &&
           relative.match?(%r{\A(?:ansi|gen|next/(?:gen|ansi|sys))/[A-Za-z0-9_.-]+\.[cs]\z})
      abort "malformed startup provider source row #{line_number}: #{stripped}"
    end
    sources << [relative, sha]
  when 'HEADER'
    root_name, relative, sha = fields
    unless root_name && relative && sha&.match?(/\A[0-9a-f]{64}\z/) && fields.length == 3 &&
           root_dirs.key?(root_name) && relative.match?(%r{\A[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*\z})
      abort "malformed startup provider header row #{line_number}: #{stripped}"
    end
    headers << [root_name, relative, sha]
  when 'SYMBOL'
    symbol = fields.fetch(0, nil)
    unless symbol && fields.length == 1 && symbol.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)
      abort "malformed startup provider symbol row #{line_number}: #{stripped}"
    end
    symbols << symbol
  else
    abort "unexpected startup provider manifest row #{line_number}: #{stripped}"
  end
end

source_paths = sources.map(&:first)
unless source_paths == expected_sources
  abort "startup provider source set mismatch: expected=#{expected_sources.inspect} actual=#{source_paths.inspect}"
end
abort 'startup provider source manifest contains duplicate paths' unless
  source_paths.uniq == source_paths
unless makefiles.keys.sort == expected_makefiles
  abort "startup provider Makefile set mismatch: expected=#{expected_makefiles.inspect} actual=#{makefiles.keys.sort.inspect}"
end
unless headers.map { |root_name, relative, _sha| [root_name, relative] }.sort ==
       expected_header_paths.flat_map { |root_name, paths| paths.map { |path| [root_name, path] } }.sort
  abort 'startup provider important-header manifest set mismatch'
end
abort 'startup provider header manifest contains duplicate paths' unless
  headers.map { |root_name, relative, _sha| [root_name, relative] }.uniq.length == headers.length
abort 'startup provider manifest must contain exactly 116 global definitions' unless symbols.length == 116
abort 'startup provider symbol manifest contains duplicates' unless symbols.uniq == symbols

makefiles.each do |relative, expected_sha|
  path = File.realpath(File.join(libc_root, relative))
  unless path.start_with?(libc_root + File::SEPARATOR) && File.file?(path)
    abort "startup provider Makefile escapes original libc tree: #{relative}"
  end
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "original Makefile SHA-256 mismatch for #{relative}: expected #{expected_sha}, got #{actual_sha}"
  end
end

def makefile_group(path, group, next_group)
  contents = File.binread(path)
  match = contents.match(/^#{group}\s*=\s*(.*?)^#{next_group}\s*=/m)
  abort "original Makefile has no #{group} section ending before #{next_group}: #{path}" unless match

  names = match[1].gsub(/\\[ \t]*\n/, ' ').split
  unless names.all? { |name| File.basename(name) == name && name.end_with?(group == 'CFILES' ? '.c' : '.s') }
    abort "original Makefile #{group} has unexpected members: #{path}"
  end
  abort "original Makefile #{group} contains duplicate members: #{path}" unless names.uniq == names
  names
end

makefile_members = {}
makefiles.keys.sort.each do |relative|
  path = File.join(libc_root, relative)
  makefile_members[relative] = {
    'CFILES' => makefile_group(path, 'CFILES', 'SFILES'),
    'SFILES' => makefile_group(path, 'SFILES', 'DERIVED')
  }
end
sources.each do |relative, expected_sha|
  directory = File.dirname(relative)
  group = relative.end_with?('.c') ? 'CFILES' : 'SFILES'
  makefile = "#{directory}/Makefile"
  unless makefile_members.fetch(makefile).fetch(group).include?(File.basename(relative))
    abort "#{group} membership mismatch: #{relative} is absent from original #{makefile}"
  end
  path = File.realpath(File.join(libc_root, relative))
  unless path.start_with?(libc_root + File::SEPARATOR) && File.file?(path)
    abort "startup provider source escapes original libc tree or is missing: #{relative}"
  end
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "source SHA-256 mismatch for #{relative}: expected #{expected_sha}, got #{actual_sha}"
  end
end
headers.each do |root_name, relative, expected_sha|
  root = root_dirs.fetch(root_name)
  path = File.realpath(File.join(root, relative))
  unless path.start_with?(root + File::SEPARATOR) && File.file?(path)
    abort "startup provider header escapes qualified #{root_name} root or is missing: #{relative}"
  end
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "header SHA-256 mismatch for #{root_name}/#{relative}: expected #{expected_sha}, got #{actual_sha}"
  end
end

unless options.key?(:archive)
  puts 'verified 30 original startup provider sources, five Makefiles, and 20 qualified header hashes'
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
abort 'startup provider archive contains duplicate members' unless members.uniq == members
member_stems = members.map do |member|
  File.basename(member).sub(/(?:\.c)?\.(?:obj|o)\z/, '')
end
expected_member_stems = sources.map do |relative, _sha|
  if relative.end_with?('.c')
    File.basename(relative).sub(/\.c\z/, '')
  else
    relative.tr('/', '-').sub(/\.s\z/, '')
  end
end
unless member_stems.sort == expected_member_stems.sort
  abort "archive membership mismatch: expected=#{expected_member_stems.sort.inspect} actual=#{member_stems.sort.inspect}"
end

actual_symbols = run!(options.fetch(:nm), '-g', '--defined-only', options.fetch(:archive))
  .lines.filter_map do |line|
    columns = line.split
    columns[-1] if columns.length >= 2 && columns[-2].match?(/\A[A-Za-z?]\z/)
  end.uniq.sort
unless actual_symbols == symbols.sort
  abort "global definitions mismatch: expected=#{symbols.sort.inspect} actual=#{actual_symbols.inspect}"
end

puts "validated #{members.length} original startup provider members and #{symbols.length} measured global definitions"
