#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-ns-des-archive.rb --checker FILE'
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

components = {
  'ns' => {
    sources: %w[ns_addr.c ns_ntoa.c],
    recipe: "CFILES= ns_addr.c ns_ntoa.c\n",
    reordered: "CFILES= ns_ntoa.c ns_addr.c\n"
  },
  'des' => {
    sources: %w[des_crypt.c des_soft.c],
    recipe: ['CFILES= des_crypt.c \\', '  des_soft.c'].join("\n") + "\n",
    reordered: ['CFILES= des_soft.c \\', '  des_crypt.c'].join("\n") + "\n"
  }
}

Dir.mktmpdir('nextstep-libc-ns-des-test-') do |temporary|
  archive = File.join(temporary, 'libcomponent.a')
  fake_ar = File.join(temporary, 'fake-ar')
  File.write(archive, '')
  File.write(fake_ar, <<~'RUBY')
    #!/usr/bin/env ruby
    expected = ['t', ENV.fetch('INERT_ARCHIVE_PATH')]
    abort 'unexpected llvm-ar arguments' unless ARGV == expected
    print ENV.fetch('INERT_AR_MEMBERS')
  RUBY
  File.chmod(0o755, fake_ar)

  run_checker = lambda do |group, members, recipe = nil|
    makefile = File.join(temporary, "#{group}-Makefile")
    File.write(makefile, recipe || components.fetch(group).fetch(:recipe))
    environment = {
      'INERT_ARCHIVE_PATH' => archive,
      'INERT_AR_MEMBERS' => members.join("\n") + "\n"
    }
    Open3.capture3(environment, RbConfig.ruby, options[:checker],
                   '--group', group, '--ar', fake_ar,
                   '--archive', archive, '--makefile', makefile)
  end

  components.each do |group, details|
    members = details.fetch(:sources).map { |source| "#{source}.obj" }
    stdout, stderr, status = run_checker.call(group, members)
    assert(status.success?, "valid #{group} recipe/archive rejected: #{stdout}#{stderr}")
    assert(stdout.include?('units=2'), "valid #{group} archive omits its member count")

    stdout, stderr, status = run_checker.call(group, members.reverse)
    assert(!status.success? && (stdout + stderr).include?('archive members'),
           "reordered #{group} archive members were accepted")

    stdout, stderr, status = run_checker.call(group, members, details.fetch(:reordered))
    assert(!status.success? && (stdout + stderr).include?('CFILES differ'),
           "reordered #{group} Makefile recipe was accepted")
  end

  ns_members = components.fetch('ns').fetch(:sources).map { |source| "#{source}.obj" }
  stdout, stderr, status = run_checker.call(
    'ns', ns_members, "CFILES= ns_addr.c ns_ntoa.c ns_addr.c\n"
  )
  assert(!status.success? && (stdout + stderr).include?('duplicates'),
         'duplicate ns source was accepted')

  des_members = components.fetch('des').fetch(:sources).map { |source| "#{source}.obj" }
  stdout, stderr, status = run_checker.call('des', des_members[0...-1])
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'missing des archive member was accepted')

  stdout, stderr, status = run_checker.call('des', des_members + ['extra.obj'])
  assert(!status.success? && (stdout + stderr).include?('archive members'),
         'unexpected des archive member was accepted')

  stdout, stderr, status = run_checker.call(
    'ns', ns_members, ['CFILES= ns_addr.c \\'].join("\n")
  )
  assert(!status.success? && (stdout + stderr).include?('unterminated'),
         'unterminated ns CFILES continuation was accepted')

  stdout, stderr, status = run_checker.call('des', des_members, "# no CFILES\n")
  assert(!status.success? && (stdout + stderr).include?('one CFILES assignment'),
         'missing des CFILES assignment was accepted')

  makefile = File.join(temporary, 'unknown-Makefile')
  File.write(makefile, components.fetch('ns').fetch(:recipe))
  environment = {
    'INERT_ARCHIVE_PATH' => archive,
    'INERT_AR_MEMBERS' => ns_members.join("\n") + "\n"
  }
  stdout, stderr, status = Open3.capture3(
    environment, RbConfig.ruby, options[:checker], '--group', 'unknown',
    '--ar', fake_ar, '--archive', archive, '--makefile', makefile
  )
  assert(!status.success? && (stdout + stderr).include?('unknown libc component'),
         'unknown component group was accepted')
end

puts "LLVM-NEXTSTEP-LIBC-NS-DES-ARCHIVE-TEST-PASS checks=#{$checks}"
