#!/usr/bin/env ruby
# Generate NeXT's original kernel version source in an owned RELEASE directory.
require 'fileutils'
require 'open3'

def fail_version(message)
  warn "kernel version generation failed: #{message}"
  exit 1
end

def require_version(condition, message)
  fail_version(message) unless condition
end

def generate_version(arguments)
  require_version(arguments.length == 8,
                  'usage: kernel-version.rb BUILD_ROOT RELEASE_DIR NEWVERS EDIT MAJOR MINOR VARIANT REVISION')
  build_root, release_dir, script, edit_path, major_path, minor_path, variant_path, revision = arguments
  build_root = File.realpath(build_root)
  release_dir = File.expand_path(release_dir, build_root)
  require_version(File.directory?(release_dir), "owned RELEASE directory is missing: #{release_dir}")
  release_real = File.realpath(release_dir)
  require_version(release_real == release_dir && !File.symlink?(release_dir),
                  "RELEASE working directory must be a real directory: #{release_dir}")
  require_version(release_real.start_with?(build_root + File::SEPARATOR),
                  "RELEASE working directory is outside build root: #{release_real}")
  require_version(File.basename(release_real) == 'RELEASE',
                  "original newvers.sh must run in an owned RELEASE cwd: #{release_real}")
  require_version(revision.match?(/\A[0-9a-f]{40}\z/),
                  'Git revision must be a full 40-character lowercase hash')

  script = File.realpath(script)
  inputs = [edit_path, major_path, minor_path, variant_path].map do |path|
    require_version(File.file?(path), "original version input is missing: #{path}")
    File.read(path).strip
  end
  _stdout, stderr, status = Open3.capture3('/bin/sh', script, *inputs, chdir: release_real)
  require_version(status.success?, "original #{script} failed: #{stderr.strip}")

  source_path = File.join(release_real, 'vers.c')
  require_version(File.file?(source_path), "original script did not produce #{source_path}")
  source = File.binread(source_path)
  declaration = /(char\s+version\[128\]\s*=\s*")((?:\\.|[^"\\])*)("\s*;)/m
  matches = []
  source.to_enum(:scan, declaration).each { matches << Regexp.last_match }
  require_version(matches.length == 1,
                  'original newvers.sh output must contain one char version[128] initializer')

  match = matches.first
  literal = match[2]
  require_version(literal.end_with?('\\n'),
                  'original version initializer must end with its newline escape')
  require_version(literal.scan(/\\n|[^\\]/m).join == literal,
                  'original version initializer contains an unsupported C escape')
  suffix = "+#{revision[0, 12]}"
  updated_literal = literal.sub(/\\n\z/, "#{suffix}\\n")
  content_bytes = updated_literal.gsub('\\n', "\n").bytesize
  required_bytes = content_bytes + 1
  require_version(required_bytes <= 128,
                  "version string at #{release_real} requires #{required_bytes} bytes including NUL; char version[128] allows 128")

  updated = source.sub(match[0], "#{match[1]}#{updated_literal}#{match[3]}")
  File.binwrite(source_path, updated)
  require_version(File.file?(File.join(release_real, 'vers.suffix')),
                  "original script did not produce #{File.join(release_real, 'vers.suffix')}")
  puts "Generated #{source_path} (#{required_bytes}/128 bytes, Git suffix #{revision[0, 12]})"
end

begin
  generate_version(ARGV)
rescue ArgumentError, Errno::ENOENT, Errno::EACCES => error
  fail_version(error.message)
end
