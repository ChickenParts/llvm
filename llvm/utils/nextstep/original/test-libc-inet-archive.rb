#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-inet-archive.rb --checker FILE'
  parser.on('--checker FILE') { |value| options[:checker] = value }
end.parse!

abort 'missing --checker' unless options[:checker]
abort 'unexpected arguments' unless ARGV.empty?
abort "missing archive checker: #{options[:checker]}" unless File.file?(options[:checker])

$checks = 0
def assert(condition, message)
  raise message unless condition
  $checks += 1
end

expected_sources = %w[
  inet_addr.c inet_network.c inet_netof.c inet_ntoa.c inet_lnaof.c inet_makeaddr.c
]
expected_members = expected_sources.map { |source| "#{source}.obj" }

Dir.mktmpdir('nextstep-libc-inet-test-') do |temporary|
  makefile = File.join(temporary, 'Makefile')
  archive = File.join(temporary, 'libinet.a')
  fake_ar = File.join(temporary, 'fake-ar')
  File.write(makefile, <<~MAKEFILE)
    CFILES= inet_addr.c inet_network.c inet_netof.c inet_ntoa.c \\
      inet_lnaof.c inet_makeaddr.c
  MAKEFILE
  File.write(archive, '')
  File.write(fake_ar, <<~'RUBY')
    #!/usr/bin/env ruby
    abort 'expected ar t <archive>' unless ARGV.length == 2 && ARGV.first == 't'
    print ENV.fetch('INERT_AR_MEMBERS')
  RUBY
  File.chmod(0o755, fake_ar)

  run_checker = lambda do |members, recipe = nil|
    File.write(makefile, recipe) if recipe
    environment = { 'INERT_AR_MEMBERS' => members.join("\n") + "\n" }
    Open3.capture3(environment, RbConfig.ruby, options[:checker],
                   '--ar', fake_ar, '--archive', archive,
                   '--makefile', makefile)
  end

  stdout, stderr, status = run_checker.call(expected_members)
  assert(status.success?, "valid recipe/archive rejected: #{stdout}#{stderr}")
  assert(stdout.include?('units=6'), 'valid archive result omits six-unit count')

  stdout, stderr, status = run_checker.call(expected_members.reverse)
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'reordered archive members were accepted')

  stdout, stderr, status = run_checker.call(expected_members[0...-1])
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'missing archive member was accepted')

  stdout, stderr, status = run_checker.call(expected_members + ['unexpected.obj'])
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'unexpected archive member was accepted')

  reordered_recipe = <<~MAKEFILE
    CFILES= inet_network.c inet_addr.c inet_netof.c inet_ntoa.c \\
      inet_lnaof.c inet_makeaddr.c
  MAKEFILE
  stdout, stderr, status = run_checker.call(expected_members, reordered_recipe)
  assert(!status.success? && (stdout + stderr).include?('CFILES differ'),
         'reordered historical source recipe was accepted')

  extra_recipe = <<~MAKEFILE
    CFILES= inet_addr.c inet_network.c inet_netof.c inet_ntoa.c \\
      inet_lnaof.c inet_makeaddr.c unrelated.c
  MAKEFILE
  stdout, stderr, status = run_checker.call(expected_members, extra_recipe)
  assert(!status.success? && (stdout + stderr).include?('CFILES differ'),
         'unexpected source unit was accepted')

  duplicate_recipe = <<~MAKEFILE
    CFILES= inet_addr.c inet_network.c inet_netof.c inet_ntoa.c \\
      inet_lnaof.c inet_makeaddr.c inet_addr.c
  MAKEFILE
  stdout, stderr, status = run_checker.call(expected_members, duplicate_recipe)
  assert(!status.success? && (stdout + stderr).include?('duplicate CFILES'),
         'duplicate source unit was accepted')

  truncated_recipe = "CFILES= inet_addr.c inet_network.c \\\n"
  stdout, stderr, status = run_checker.call(expected_members, truncated_recipe)
  assert(!status.success? && (stdout + stderr).include?('unterminated'),
         'unterminated CFILES continuation was accepted')

  missing_recipe = "# no source list\n"
  stdout, stderr, status = run_checker.call(expected_members, missing_recipe)
  assert(!status.success? && (stdout + stderr).include?('one CFILES assignment'),
         'missing CFILES assignment was accepted')
end

puts "LLVM-NEXTSTEP-LIBC-INET-ARCHIVE-TEST-PASS checks=#{$checks}"
