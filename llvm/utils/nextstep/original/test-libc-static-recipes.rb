#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-static-recipes.rb --checker FILE'
  parser.on('--checker FILE') { |value| options[:checker] = value }
end.parse!

abort 'missing --checker' unless options[:checker]
abort 'unexpected arguments' unless ARGV.empty?

$checks = 0
def assert(condition, message)
  raise message unless condition
  $checks += 1
end

expected = %w[a.c b.c c.c]
expected_members = expected.map { |source| "#{source}.obj" }
valid_makefile = <<~MAKEFILE
  CFILES= a.c b.c \\
    c.c
  OTHER= ignored
MAKEFILE

Dir.mktmpdir('nextstep-libc-static-recipe-') do |temporary|
  libc_root = File.join(temporary, 'libc')
  group_dir = File.join(libc_root, 'fixture')
  FileUtils.mkdir_p(group_dir)
  makefile = File.join(group_dir, 'Makefile')
  manifest = File.join(temporary, 'recipes.txt')
  archive = File.join(temporary, 'libfixture.a')
  fake_ar = File.join(temporary, 'fake-ar')
  File.write(makefile, valid_makefile)
  write_manifest = lambda do
    digest = Digest::SHA256.file(makefile).hexdigest
    File.write(manifest, "fixture|#{digest}|#{expected.join(' ')}\n")
  end
  write_manifest.call
  File.write(archive, '')
  File.write(fake_ar, <<~'RUBY')
    #!/usr/bin/env ruby
    abort 'expected ar t <archive>' unless ARGV.length == 2 && ARGV.first == 't'
    print ENV.fetch('STATIC_RECIPE_AR_MEMBERS')
  RUBY
  File.chmod(0o755, fake_ar)

  run_checker = lambda do |members, cmake_files = expected.join(' '), rewrite = nil,
                         refresh_manifest = false|
    File.write(makefile, rewrite) if rewrite
    write_manifest.call if !rewrite || refresh_manifest
    environment = { 'STATIC_RECIPE_AR_MEMBERS' => members.join("\n") + "\n" }
    Open3.capture3(environment, RbConfig.ruby, options[:checker],
                   '--libc-root', libc_root, '--manifest', manifest,
                   '--group', 'fixture', '--cmake-cfiles', cmake_files,
                   '--ar', fake_ar, '--archive', archive)
  end

  stdout, stderr, status = run_checker.call(expected_members)
  assert(status.success?, "valid CFILES/archive rejected: #{stdout}#{stderr}")
  assert(stdout.include?('ordered CFILES match'), 'valid result omits recipe confirmation')

  stdout, stderr, status = run_checker.call(expected_members.reverse)
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'reordered archive members were accepted')

  stdout, stderr, status = run_checker.call(expected_members, 'b.c a.c c.c')
  assert(!status.success? && (stdout + stderr).include?('CMake source list'),
         'CMake source order differing from the recipe was accepted')

  changed_recipe = "CFILES= a.c c.c b.c\nOTHER= ignored\n"
  stdout, stderr, status = run_checker.call(expected_members, expected.join(' '), changed_recipe)
  assert(!status.success? && (stdout + stderr).include?('Makefile SHA-256'),
         'changed historical Makefile passed the pinned hash gate')

  duplicate_recipe = "CFILES= a.c b.c c.c a.c\n"
  stdout, stderr, status = run_checker.call(expected_members, expected.join(' '), duplicate_recipe, true)
  assert(!status.success? && (stdout + stderr).include?('duplicate CFILES'),
         'duplicate source units were accepted')
end

puts "LLVM-NEXTSTEP-LIBC-STATIC-RECIPE-TEST-PASS checks=#{$checks}"
