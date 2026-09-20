#!/usr/bin/env ruby
# Run verification first; publish the package only after all probes pass.
require_relative 'evidence'
require 'json'
require 'fileutils'
root = File.expand_path(ARGV.fetch(0))
install = File.join(root, 'install')
manifest_path = File.join(install, 'MANIFEST.json')
abort 'already sealed; use a new handoff root' if File.exist?(manifest_path)
record = JSON.parse(File.read(File.join(root, 'evidence/verification/results.json')))
checks = record.fetch('checks')
abort 'verification incomplete' unless record['complete'] == true &&
  checks.map { |c| c['name'] }.sort == HandoffEvidence::CHECKS.sort &&
  checks.all? { |c| c['passed'] == true }
abort 'verification used another compiler' unless
  record['compiler_realpath'] == File.realpath(File.join(install, 'bin/clang'))
abort 'package changed since verification' unless record['payload'] == HandoffEvidence.payload(install)
FileUtils.cp(File.join(root, 'build/CMakeCache.txt'), File.join(install, 'BUILD-CMAKE-CACHE.txt'))
files = {}
links = {}
Dir.glob(File.join(install, '**/*'), File::FNM_DOTMATCH).sort.each do |path|
  relative = path.delete_prefix(install + '/')
  if File.symlink?(path)
    links[relative] = File.readlink(path)
  elsif File.file?(path)
    files[relative] = Digest::SHA256.file(path).hexdigest
  end
end
manifest = {
  compiler_version: File.read(File.join(root, 'evidence/compiler-version.txt')).strip,
  runtime_revision: File.read(File.join(root, 'evidence/runtime-revision.txt')).strip,
  target: 'x86_64-unknown-linux-gnu', build_root: root,
  compatibility: 'Validated on this Linux host; uses host libc, libstdc++, zlib and zstd.',
  verification: checks, sha256: files, symlinks: links
}
File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
Dir.glob(File.join(install, '**/*'), File::FNM_DOTMATCH).each do |path|
  next if File.symlink?(path)
  File.chmod(File.stat(path).mode & ~0222, path)
end
File.chmod(File.stat(install).mode & ~0222, install)
puts Digest::SHA256.file(manifest_path).hexdigest
