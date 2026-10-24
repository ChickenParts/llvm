#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

checker = File.expand_path('check-libc-syscall-providers.rb', __dir__)

EXPECTED_MEMBERS = %w[gettimeofday.o getrlimit.o write.o _exit.o cerror.o].freeze
DEFINED_NM = <<~NM
  00000000 T __exit
  00000000 T _getrlimit
  00000000 T _write
  00000000 T cerror
  00000000 T _gettimeofday
NM
UNDEFINED_NM = <<~NM
  getrlimit.o:
  cerror
  write.o:
  cerror
  _exit.o:
  cerror
  cerror.o:
  _cthread_set_errno_self
  _errno
  gettimeofday.c.obj:
  _localtime
  _syscall
NM

def assert(condition, message)
  abort message unless condition
end

def manifest_rows(libc)
  makefile = File.join(libc, 'next', 'sys', 'Makefile')
  rows = [["MAKEFILE Makefile #{Digest::SHA256.file(makefile).hexdigest}"]]
  rows << "CFILES gettimeofday.c #{Digest::SHA256.file(File.join(libc, 'next', 'sys', 'gettimeofday.c')).hexdigest}"
  %w[getrlimit.s write.s _exit.s cerror.s].each do |name|
    rows << "SFILES #{name} #{Digest::SHA256.file(File.join(libc, 'next', 'sys', name)).hexdigest}"
  end
  rows
end

def write_manifest(path, libc)
  File.write(path, "# group basename SHA-256\n#{manifest_rows(libc).join("\n")}\n")
end

def run_checker(checker, source_root, manifest, extra = [], env = {})
  stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, checker,
    '--source-root', source_root, '--manifest', manifest, *extra)
  [status.success?, stdout, stderr]
end

Dir.mktmpdir('next-libc-syscall-providers') do |root|
  libc = File.join(root, 'libc-34.1', 'libc')
  sys = File.join(libc, 'next', 'sys')
  FileUtils.mkdir_p(sys)
  File.write(File.join(sys, 'Makefile'), <<~MAKEFILE)
    CFILES= gettimeofday.c
    SFILES= getrlimit.s write.s _exit.s cerror.s
    DERIVED=
  MAKEFILE
  {
    'gettimeofday.c' => 'int _gettimeofday(void) { return 0; }\n',
    'getrlimit.s' => '.text\n',
    'write.s' => '.text\n',
    '_exit.s' => '.text\n',
    'cerror.s' => '.text\n'
  }.each { |name, contents| File.write(File.join(sys, name), contents) }

  manifest = File.join(root, 'syscall-provider-manifest.txt')
  write_manifest(manifest, libc)
  ok, out, err = run_checker(checker, root, manifest)
  assert(ok, "valid source membership and identity were rejected:\n#{out}#{err}")

  archive = File.join(root, 'libnext-original-libc-syscall-providers.a')
  File.write(archive, 'synthetic archive fixture\n')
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
    if ARGV.include?('--defined-only')
      print ENV.fetch('FAKE_NM_DEFINED')
    elsif ARGV.include?('--undefined-only')
      print ENV.fetch('FAKE_NM_UNDEFINED')
    else
      abort 'unexpected nm command'
    end
  FAKE_NM
  File.chmod(0o755, fake_nm)
  archive_args = ['--archive', archive, '--ar', fake_ar, '--nm', fake_nm]
  fake_env = {
    'FAKE_AR_MEMBERS' => EXPECTED_MEMBERS.join("\n") + "\n",
    'FAKE_NM_DEFINED' => DEFINED_NM,
    'FAKE_NM_UNDEFINED' => UNDEFINED_NM
  }
  ok, out, err = run_checker(checker, root, manifest, archive_args, fake_env)
  assert(ok, "valid provider archive contract was rejected:\n#{out}#{err}")

  bad_members = fake_env.merge(
    'FAKE_AR_MEMBERS' => (EXPECTED_MEMBERS - ['cerror.o']).join("\n") + "\n")
  ok, out, err = run_checker(checker, root, manifest, archive_args, bad_members)
  assert(!ok && (out + err).include?('archive membership mismatch'),
    "an omitted original provider member was not rejected:\n#{out}#{err}")

  missing_definition = fake_env.merge(
    'FAKE_NM_DEFINED' => DEFINED_NM.lines.reject { |line| line.include?('_gettimeofday') }.join)
  ok, out, err = run_checker(checker, root, manifest, archive_args, missing_definition)
  assert(!ok && (out + err).include?('provider definitions mismatch'),
    "a missing provider definition was not rejected:\n#{out}#{err}")

  changed_makefile = File.join(sys, 'Makefile')
  File.write(changed_makefile,
    "CFILES= other.c\nSFILES= getrlimit.s write.s _exit.s cerror.s\nDERIVED=\n")
  write_manifest(manifest, libc)
  ok, out, err = run_checker(checker, root, manifest)
  assert(!ok && (out + err).include?('CFILES membership mismatch'),
    "a new CFILES member was not rejected:\n#{out}#{err}")

  File.write(changed_makefile,
    "CFILES= gettimeofday.c\nSFILES= getrlimit.s write.s _exit.s cerror.s\nDERIVED=\n")
  write_manifest(manifest, libc)
  File.write(File.join(sys, 'gettimeofday.c'), 'int _gettimeofday(void) { return 1; }\n')
  ok, out, err = run_checker(checker, root, manifest)
  assert(!ok && (out + err).include?('source SHA-256 mismatch'),
    "changed original source bytes were not rejected:\n#{out}#{err}")
end

puts 'original next/sys provider membership, source identity, archive members, and symbols passed'
