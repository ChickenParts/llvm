#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Synthetic path-safety fixtures for build-original.rb. Every helper run is
# generate-only and uses disposable placeholder source/SDK/toolchain inputs.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# All disposable fixtures stay outside the source and SDK trees.
FIXTURE_ROOT = '/mnt/build/llvm/nextstep-helper-tests'
FileUtils.mkdir_p(FIXTURE_ROOT)
HELPER = File.join(__dir__, 'build-original.rb')
failures = []

def with_fixture
  Dir.mktmpdir('synthetic NeXT inputs ', FIXTURE_ROOT) do |root|
    source_root = File.join(root, 'read-only source with spaces')
    sysroot = File.join(root, 'read-only SDK with spaces')
    toolchain = File.join(root, 'toolchain with spaces')

    {
      'cmds-42/bin/echo/echo.c' => 'int main(void) { return 0; }\n',
      'cmds-42/usr.ucb/wc/wc.c' => 'int main(void) { return 0; }\n'
    }.each do |relative, contents|
      path = File.join(source_root, relative)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, contents)
    end

    %w[stdio.h stdlib.h string.h].each do |header|
      path = File.join(sysroot, 'usr/include/ansi', header)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "/* synthetic #{header} */\n")
    end
    library_dir = File.join(sysroot, 'usr/lib')
    FileUtils.mkdir_p(library_dir)
    File.write(File.join(library_dir, 'crt0.o'), 'synthetic startup\n')
    File.write(File.join(library_dir, 'libsys_s.a'), 'synthetic runtime\n')

    %w[clang ld64.lld].each do |binary|
      path = File.join(toolchain, 'bin', binary)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "#!/bin/sh\nexit 0\n")
      File.chmod(0o755, path)
    end

    yield root, source_root, sysroot, toolchain
  end
end

def invoke(source_root, sysroot, toolchain, work_dir)
  Open3.capture3(RbConfig.ruby, HELPER,
                 '--source-root', source_root,
                 '--sysroot', sysroot,
                 '--toolchain', toolchain,
                 '--work-dir', work_dir,
                 '--target', 'echo',
                 '--generate-only')
end

def check_guard(name, source_root, sysroot, toolchain, work_dir,
                expected_error, failures)
  stdout, stderr, status = invoke(source_root, sysroot, toolchain, work_dir)
  if status.success? || !stderr.include?(expected_error)
    failures << "#{name}: expected #{expected_error.inspect}; status=#{status.exitstatus.inspect}, stderr=#{stderr.inspect}, stdout=#{stdout.inspect}"
  else
    puts "PASS #{name}"
  end
end

with_fixture do |root, source_root, sysroot, toolchain|
  work_dir = File.join(source_root, 'unsafe generated output')
  check_guard('work directory under source root', source_root, sysroot,
              toolchain, work_dir,
              'output work directory overlaps read-only input root', failures)
end

with_fixture do |root, source_root, sysroot, toolchain|
  work_dir = File.join(sysroot, 'unsafe generated output')
  check_guard('work directory under SDK root', source_root, sysroot,
              toolchain, work_dir,
              'output work directory overlaps read-only input root', failures)
end

with_fixture do |root, source_root, sysroot, toolchain|
  work_dir = File.join(root, 'work dir symlinked into source')
  File.symlink(source_root, work_dir)
  check_guard('work directory symlinked into source root', source_root,
              sysroot, toolchain, work_dir,
              'output work directory overlaps read-only input root', failures)
end

with_fixture do |root, source_root, sysroot, toolchain|
  work_dir = File.join(root, 'work dir symlinked into SDK')
  File.symlink(sysroot, work_dir)
  check_guard('work directory symlinked into SDK root', source_root,
              sysroot, toolchain, work_dir,
              'output work directory overlaps read-only input root', failures)
end

{
  'echo.o' => 'read-only source with spaces/cmds-42/bin/echo/echo.c',
  'build.ninja' => 'read-only source with spaces/cmds-42/bin/echo/echo.c',
  '.ninja_log' => 'read-only SDK with spaces/usr/include/ansi/stdio.h',
  '.ninja_deps' => 'read-only source with spaces/cmds-42/bin/echo/echo.c',
  'original-inputs.json' => 'read-only SDK with spaces/usr/include/ansi/stdio.h'
}.each do |output_name, target_relative|
  with_fixture do |root, source_root, sysroot, toolchain|
    work_dir = File.join(root, 'safe output dir with spaces')
    FileUtils.mkdir_p(work_dir)
    source_target = File.join(root, target_relative)
    before_hash = Digest::SHA256.file(source_target).hexdigest
    output_path = File.join(work_dir, output_name)
    File.symlink(source_target, output_path)

    stdout, stderr, status = invoke(source_root, sysroot, toolchain, work_dir)
    after_hash = Digest::SHA256.file(source_target).hexdigest
    unless !status.success? && stderr.include?('refusing generated output symlink') &&
           File.symlink?(output_path) && before_hash == after_hash
      failures << "generated symlink #{output_name}: expected refusal without changing target; status=#{status.exitstatus.inspect}, symlink=#{File.symlink?(output_path)}, target_unchanged=#{before_hash == after_hash}, stderr=#{stderr.inspect}, stdout=#{stdout.inspect}"
    else
      puts "PASS generated symlink #{output_name}"
    end
  end
end

with_fixture do |root, source_root, sysroot, toolchain|
  source = File.join(source_root, 'cmds-42/bin/echo/echo.c')
  File.delete(source)
  stdout, stderr, status = invoke(source_root, sysroot, toolchain,
                                  File.join(root, 'safe output'))
  unless !status.success? && stderr.include?('missing original source for echo:')
    failures << "missing-input diagnostic changed: status=#{status.exitstatus.inspect}, stderr=#{stderr.inspect}, stdout=#{stdout.inspect}"
  else
    puts 'PASS missing-input diagnostic remains clear'
  end
end

with_fixture do |root, source_root, sysroot, toolchain|
  work_dir = File.join(root, 'safe output path with spaces')
  stdout, stderr, status = invoke(source_root, sysroot, toolchain, work_dir)
  unless status.success? && File.file?(File.join(work_dir, 'build.ninja')) &&
         File.file?(File.join(work_dir, 'original-inputs.json'))
    failures << "safe paths with spaces: status=#{status.exitstatus.inspect}, stderr=#{stderr.inspect}, stdout=#{stdout.inspect}"
  else
    puts 'PASS safe paths with spaces remain supported'
    manifest = JSON.parse(File.read(File.join(work_dir, 'original-inputs.json')))
    expected_tools = {
      'generator' => HELPER,
      'format_checker' => File.join(File.dirname(HELPER), 'check-static.rb')
    }
    expected_tools.each do |name, path|
      actual = manifest.dig('build_tools', name)
      unless actual && actual['path'] == path &&
             actual['sha256'] == Digest::SHA256.file(path).hexdigest
        failures << "receipt hash for #{name}: expected SHA-256 of #{path}; got #{actual.inspect}"
      end
    end
  end
end

with_fixture do |root, source_root, sysroot, toolchain|
  stdout, stderr, status = invoke(source_root, sysroot, toolchain, '/proc/self')
  unless !status.success? &&
         stderr.include?('output work directory must be under /mnt/build/llvm')
    failures << "out-of-root work directory: status=#{status.exitstatus.inspect}, stderr=#{stderr.inspect}, stdout=#{stdout.inspect}"
  else
    puts 'PASS work directory is constrained to /mnt/build/llvm'
  end
end

unless failures.empty?
  warn "#{failures.length} path-safety fixture(s) failed:"
  failures.each { |failure| warn "  #{failure}" }
  exit 1
end

puts 'All synthetic path-safety fixtures passed.'
