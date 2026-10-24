#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

checker = File.expand_path('check-libc-startup-providers.rb', __dir__)
source_manifest = File.expand_path('libc-startup-provider-manifest.txt', __dir__)

def assert(condition, message)
  abort message unless condition
end

def read_rows(path)
  File.readlines(path, chomp: true).filter_map do |line|
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?('#')

    stripped.split(/\s+/)
  end
end

def root_paths(root)
  {
    'libc' => File.join(root, 'original', 'libc-34.1', 'libc'),
    'usr' => File.join(root, 'original', 'libc-34.1', 'usr.include'),
    'kernel' => File.join(root, 'kernel'),
    'mig' => File.join(root, 'mig'),
    'release' => File.join(root, 'release'),
    'sysroot' => File.join(root, 'sysroot')
  }
end

def path_for_row(row, roots)
  kind, *fields = row
  case kind
  when 'MAKEFILE', 'SOURCE'
    File.join(roots.fetch('libc'), fields.fetch(0))
  when 'HEADER'
    File.join(roots.fetch(fields.fetch(0)), fields.fetch(1))
  end
end

def fixture_manifest_rows(rows, roots)
  rows.map do |row|
    if row.first == 'SYMBOL'
      row.join(' ')
    else
      fields = row.dup
      fields[-1] = Digest::SHA256.file(path_for_row(row, roots)).hexdigest
      fields.join(' ')
    end
  end
end

def create_fixture(root, rows)
  roots = root_paths(root)
  roots.each_value { |path| FileUtils.mkdir_p(path) }

  source_rows = rows.select { |row| row.first == 'SOURCE' }
  source_rows.each do |row|
    path = path_for_row(row, roots)
    FileUtils.mkdir_p(File.dirname(path))
    content = path.end_with?('.c') ? 'int fixture_source(void) { return 0; }\n' : ".text\n"
    File.write(path, content)
  end

  makefile_rows = rows.select { |row| row.first == 'MAKEFILE' }
  makefile_rows.each do |row|
    path = path_for_row(row, roots)
    directory = File.dirname(row.fetch(1))
    sources = source_rows.select { |source| File.dirname(source.fetch(1)) == directory }
    cfiles = sources.select { |source| source.fetch(1).end_with?('.c') }
      .map { |source| File.basename(source.fetch(1)) }
    sfiles = sources.select { |source| source.fetch(1).end_with?('.s') }
      .map { |source| File.basename(source.fetch(1)) }
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "CFILES= #{cfiles.join(' ')}\nSFILES= #{sfiles.join(' ')}\nDERIVED=\n")
  end

  rows.select { |row| row.first == 'HEADER' }.each do |row|
    path = path_for_row(row, roots)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "fixture header #{row.fetch(1)}\n")
  end

  manifest = File.join(root, 'provider-manifest.txt')
  File.write(manifest, "# fixture identity profile\n#{fixture_manifest_rows(rows, roots).join("\n")}\n")
  [roots, manifest]
end

def checker_args(root, roots, manifest)
  [
    '--source-root', File.join(root, 'original'),
    '--kernel-root', roots.fetch('kernel'),
    '--mig-dir', roots.fetch('mig'),
    '--release-dir', roots.fetch('release'),
    '--sysroot', roots.fetch('sysroot'),
    '--manifest', manifest
  ]
end

def run_checker(checker, root, roots, manifest, extra = [], env = {})
  stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, checker,
    *checker_args(root, roots, manifest), *extra)
  [status.success?, stdout + stderr]
end

rows = read_rows(source_manifest)
assert(rows.count { |row| row.first == 'SOURCE' } == 30,
  'checked-in startup provider profile must contain exactly 30 sources')
assert(rows.count { |row| row.first == 'SYMBOL' } == 116,
  'checked-in startup provider profile must contain exactly 116 global definitions')

Dir.mktmpdir('next-libc-startup-providers') do |root|
  roots, manifest = create_fixture(root, rows)
  ok, output = run_checker(checker, root, roots, manifest)
  assert(ok, "valid startup provider inputs were rejected:\n#{output}")

  archive = File.join(root, 'libnext-original-libc-startup-providers.a')
  File.write(archive, "synthetic archive fixture\n")
  fake_ar = File.join(root, 'fake-ar.rb')
  File.write(fake_ar, <<~'FAKE_AR')
    #!/usr/bin/env ruby
    abort 'unexpected ar command' unless ARGV.first == 't'
    print ENV.fetch('FAKE_AR_MEMBERS')
  FAKE_AR
  File.chmod(0o755, fake_ar)
  fake_nm = File.join(root, 'fake-nm.rb')
  File.write(fake_nm, <<~'FAKE_NM')
    #!/usr/bin/env ruby
    abort 'unexpected nm command' unless ARGV.include?('--defined-only')
    ENV.fetch('FAKE_NM_DEFINED').each_line do |symbol|
      puts "00000000 T #{symbol.strip}"
    end
  FAKE_NM
  File.chmod(0o755, fake_nm)

  members = rows.select { |row| row.first == 'SOURCE' }.map do |row|
    relative = row.fetch(1)
    if relative.end_with?('.c')
      File.basename(relative) + '.obj'
    else
      relative.tr('/', '-').sub(/\.s\z/, '') + '.o'
    end
  end
  symbols = rows.select { |row| row.first == 'SYMBOL' }.map { |row| row.fetch(1) }
  env = {
    'FAKE_AR_MEMBERS' => members.join("\n") + "\n",
    'FAKE_NM_DEFINED' => symbols.join("\n") + "\n"
  }
  archive_args = ['--archive', archive, '--ar', fake_ar, '--nm', fake_nm]
  ok, output = run_checker(checker, root, roots, manifest, archive_args, env)
  assert(ok, "valid startup provider archive identity was rejected:\n#{output}")

  changed_source = path_for_row(rows.find { |row| row.first == 'SOURCE' }, roots)
  original_source = File.binread(changed_source)
  File.write(changed_source, "changed original bytes\n")
  ok, output = run_checker(checker, root, roots, manifest)
  assert(!ok && output.include?('source SHA-256 mismatch'),
    "changed original source bytes were not rejected:\n#{output}")
  File.binwrite(changed_source, original_source)

  changed_header = path_for_row(rows.find { |row| row.first == 'HEADER' }, roots)
  original_header = File.binread(changed_header)
  File.write(changed_header, "changed header bytes\n")
  ok, output = run_checker(checker, root, roots, manifest)
  assert(!ok && output.include?('header SHA-256 mismatch'),
    "changed important header bytes were not rejected:\n#{output}")
  File.binwrite(changed_header, original_header)

  ansi_makefile = File.join(roots.fetch('libc'), 'ansi', 'Makefile')
  original_makefile = File.binread(ansi_makefile)
  File.write(ansi_makefile, "CFILES= raise.c\nSFILES=\nDERIVED=\n")
  fixture_rows = fixture_manifest_rows(rows, roots)
  File.write(manifest, "# fixture with changed recipe\n#{fixture_rows.join("\n")}\n")
  ok, output = run_checker(checker, root, roots, manifest)
  assert(!ok && output.include?('CFILES membership mismatch'),
    "a missing selected Makefile member was not rejected:\n#{output}")
  File.binwrite(ansi_makefile, original_makefile)
  File.write(manifest, "# fixture identity profile\n#{fixture_manifest_rows(rows, roots).join("\n")}\n")

  bad_members = env.merge(
    'FAKE_AR_MEMBERS' => members.drop(1).join("\n") + "\n")
  ok, output = run_checker(checker, root, roots, manifest, archive_args, bad_members)
  assert(!ok && output.include?('archive membership mismatch'),
    "an omitted startup provider member was not rejected:\n#{output}")

  bad_symbols = env.merge('FAKE_NM_DEFINED' => symbols.drop(1).join("\n") + "\n")
  ok, output = run_checker(checker, root, roots, manifest, archive_args, bad_symbols)
  assert(!ok && output.include?('global definitions mismatch'),
    "a missing provider definition was not rejected:\n#{output}")
end

puts 'original startup provider membership, input hashes, archive members, and definitions passed'
