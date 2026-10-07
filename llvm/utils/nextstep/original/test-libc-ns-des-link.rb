#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'
require 'tmpdir'

COMPONENTS = {
  'ns' => {
    'ns_addr' => 'ns_addr.c.obj',
    'ns_ntoa' => 'ns_ntoa.c.obj'
  },
  'des' => {
    'cbc_crypt' => 'des_crypt.c.obj',
    'ecb_crypt' => 'des_crypt.c.obj',
    'des_setparity' => 'des_soft.c.obj'
  }
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-ns-des-link.rb --checker FILE --nm FILE --ns-binary FILE --ns-map FILE --ns-archive FILE --des-binary FILE --des-map FILE --des-archive FILE'
  parser.on('--checker FILE') { |value| options[:checker] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
  %w[ns des].each do |group|
    parser.on("--#{group}-binary FILE") { |value| options["#{group}_binary".to_sym] = value }
    parser.on("--#{group}-map FILE") { |value| options["#{group}_map".to_sym] = value }
    parser.on("--#{group}-archive FILE") { |value| options["#{group}_archive".to_sym] = value }
  end
end.parse!

required = %i[checker nm ns_binary ns_map ns_archive des_binary des_map des_archive]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

$checks = 0
def assert(condition, message)
  raise message unless condition
  $checks += 1
end

def run_checker(checker, group, nm, binary, map, archive)
  Open3.capture3(
    RbConfig.ruby, checker, '--group', group, '--nm', nm,
    '--binary', binary, '--map', map, '--archive', archive
  )
end

COMPONENTS.each_key do |group|
  stdout, stderr, status = run_checker(
    options.fetch(:checker), group, options.fetch(:nm),
    options.fetch("#{group}_binary".to_sym),
    options.fetch("#{group}_map".to_sym),
    options.fetch("#{group}_archive".to_sym)
  )
  assert(status.success? && stdout.include?('LINK-PASS'),
         "current #{group} link map failed attribution check: #{stdout}#{stderr}")
end

Dir.mktmpdir('nextstep-libc-ns-des-link-test-') do |temporary|
  fake_nm = File.join(temporary, 'fake-nm')
  File.write(fake_nm, <<~'RUBY')
    #!/usr/bin/env ruby
    print ENV.fetch('NEXT_NS_DES_TEST_NM_OUTPUT')
  RUBY
  File.chmod(0o755, fake_nm)

  COMPONENTS.each do |group, symbol_members|
    binary = File.join(temporary, "#{group}-fixture")
    archive = File.join(temporary, "lib#{group}-component.a")
    map = File.join(temporary, "#{group}-fixture.map")
    File.write(binary, '')
    File.write(archive, '')
    names = symbol_members.keys
    nm_output = names.map { |name| "#{name} T 00001000 16" }.join("\n") + "\n"
    sources = symbol_members.values.uniq
    source_indices = sources.each_with_index.to_h do |source, index|
      [source, index + 2]
    end
    object_lines = [
      '[  0] linker synthesized',
      '[  1] /sdk/libsys_s.a(imports.obj)'
    ]
    sources.each do |source|
      object_lines << format('[ %2d] %s(%s)', source_indices.fetch(source),
                             File.basename(archive), source)
    end

    write_map = lambda do |owners|
      symbol_lines = names.map do |name|
        format('0x00001000\t0x00000010\t[ %2d] _%s',
               owners.fetch(name), name)
      end
      File.write(map, ([
        '# Object files:', *object_lines, '# Sections:', '# Symbols:',
        *symbol_lines
      ].join("\n") + "\n"))
    end
    expected_owners = symbol_members.transform_values do |source|
      source_indices.fetch(source)
    end
    run_synthetic = lambda do |owners|
      write_map.call(owners)
      Open3.capture3(
        { 'NEXT_NS_DES_TEST_NM_OUTPUT' => nm_output },
        RbConfig.ruby, options.fetch(:checker),
        '--group', group, '--nm', fake_nm, '--binary', binary,
        '--map', map, '--archive', archive
      )
    end

    sdk_owned = expected_owners.dup
    sdk_owned[names.first] = 1
    stdout, stderr, status = run_synthetic.call(sdk_owned)
    assert(!status.success? && (stdout + stderr).include?('expected archive member'),
           "#{group} SDK-owned symbol passed while its archive member was present")

    wrong_member = expected_owners.dup
    expected_source = symbol_members.fetch(names.first)
    wrong_source = sources.find { |source| source != expected_source }
    wrong_member[names.first] = source_indices.fetch(wrong_source)
    stdout, stderr, status = run_synthetic.call(wrong_member)
    assert(!status.success? && (stdout + stderr).include?('expected archive member'),
           "#{group} symbol owned by the wrong archive member passed attribution")
  end
end

puts "LLVM-NEXTSTEP-LIBC-NS-DES-LINK-TEST-PASS checks=#{$checks}"
