#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

SETTINGS = { roots: {} }
OptionParser.new do |p|
  p.on('--root NAME=DIR') { |v| name, dir = v.split('=', 2); SETTINGS[:roots][name] = dir }
  %w[manifest build-root profile nm].each do |name|
    p.on("--#{name} VALUE") { |v| SETTINGS[name.tr('-', '_').to_sym] = v }
  end
end.parse!
require 'minitest/autorun'

class PasswdProviderTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir('passwd-provider-test-', SETTINGS.fetch(:build_root))
    @manifest = JSON.parse(File.read(SETTINGS.fetch(:manifest)))
    @roots = SETTINGS.fetch(:roots).dup
    @manifest.fetch('files').each do |input|
      name = input.fetch('root')
      @roots[name] = File.join(@tmp, 'inputs', name)
      dest = File.join(@roots[name], input.fetch('path'))
      FileUtils.mkdir_p(File.dirname(dest))
      FileUtils.cp(File.join(SETTINGS[:roots].fetch(name), input.fetch('path')), dest)
    end
    @manifest_path = File.join(@tmp, 'manifest.json')
    save_manifest
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def save_manifest
    File.write(@manifest_path, JSON.generate(@manifest))
  end

  def check(*extra)
    args = @roots.flat_map { |k, v| ['--root', "#{k}=#{v}"] }
    Open3.capture3(RbConfig.ruby, File.join(__dir__, 'check-libc-passwd-providers.rb'),
                  *args, '--manifest', @manifest_path, *extra)
  end

  def reject_input(pattern)
    out, err, status = check
    refute status.success?, out + err
    assert_match pattern, out + err
  end

  def test_accepted_inputs
    out, err, status = check
    assert status.success?, out + err
    assert_match(/41 original passwd providers/, out)
  end

  def test_changed_original_source
    source = @manifest.fetch('sources').find { |s| s['root'] == 'source' }
    File.open(File.join(@roots.fetch('source'), source.fetch('path')), 'a') { |f| f.puts '/* changed */' }
    reject_input(/changed original input/)
  end

  def test_changed_generated_header
    File.open(File.join(@roots.fetch('netinfo'), 'lookup.h'), 'a') { |f| f.puts '/* changed */' }
    reject_input(/changed original input/)
  end

  def test_missing_generated_input
    File.unlink(File.join(@roots.fetch('netinfo'), '_lu_types.h'))
    reject_input(/missing original input/)
  end

  def test_unsafe_manifest_path
    @manifest.fetch('files').first['path'] = '../outside'
    save_manifest
    reject_input(/unsafe input path/)
  end

  def test_duplicate_input_pin
    @manifest.fetch('files') << @manifest.fetch('files').first.dup
    save_manifest
    reject_input(/duplicate input pin/)
  end

  def test_actual_object_symbols_and_negative_control
    # These depfiles refer to the actual build inputs, not the mutation copies.
    @roots = SETTINGS.fetch(:roots)
    args = ['--objects-json', File.join(SETTINGS[:build_root], 'libc-passwd-providers/objects.json'),
            '--build-root', SETTINGS[:build_root], '--profile', SETTINGS.fetch(:profile),
            '--nm', SETTINGS.fetch(:nm)]
    out, err, status = check(*args)
    assert status.success?, out + err
    @manifest.fetch('sources').first.fetch('symbols') << ['_invented_provider', 'T']
    save_manifest
    out, err, status = check(*args)
    refute status.success?, out + err
    assert_match(/provider symbol mismatch/, out + err)
  end

  def test_compiler_dependency_must_have_a_pin
    @roots = SETTINGS.fetch(:roots)
    @manifest.fetch('files').reject! do |input|
      input['root'] == 'source' && input['path'] == 'libc-34.1/usr.include/pwd.h'
    end
    save_manifest
    out, err, status = check('--objects-json', File.join(SETTINGS[:build_root], 'libc-passwd-providers/objects.json'),
                             '--build-root', SETTINGS[:build_root], '--profile', SETTINGS.fetch(:profile),
                             '--nm', SETTINGS.fetch(:nm))
    refute status.success?, out + err
    assert_match(/unpinned compiler dependency/, out + err)
  end

  %w[objects.json output-guards.json].each do |name|
    %w[symlink hardlink].each do |kind|
      define_method("test_configure_rejects_#{kind}_#{name.tr('.', '_')}") do
        build = File.join(@tmp, 'configure')
        outputs = File.join(build, 'libc-passwd-providers')
        FileUtils.mkdir_p(outputs)
        sentinel = File.join(@tmp, 'sentinel')
        File.write(sentinel, "preserve me\n")
        destination = File.join(outputs, name)
        kind == 'symlink' ? File.symlink(sentinel, destination) : File.link(sentinel, destination)
        vars = {
          'NEXT_SOURCE_ROOT' => SETTINGS[:roots].fetch('source'),
          'NEXT_SYSROOT' => SETTINGS[:roots].fetch('sdk'),
          'NEXT_TOOLCHAIN' => SETTINGS[:roots].fetch('toolchain'),
          'NEXT_LIBC_MACH_KERNEL_ROOT' => SETTINGS[:roots].fetch('kernel'),
          'NEXT_LIBC_PASSWD_MACH_DIR' => SETTINGS[:roots].fetch('mach'),
          'NEXT_LIBC_PASSWD_NETINFO_DIR' => SETTINGS[:roots].fetch('netinfo'),
          'NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS' => 'ON',
          'CMAKE_TOOLCHAIN_FILE' => File.join(__dir__, 'NeXTSTEPToolchain.cmake')
        }
        out, err, status = Open3.capture3('cmake', '-G', 'Ninja', '-S', __dir__, '-B', build,
                                        *vars.map { |k, v| "-D#{k}=#{v}" })
        refute status.success?, out + err
        assert_match(/provider output.*(?:symlink|hard-linked)/, out + err)
        assert_equal "preserve me\n", File.read(sentinel)
        kind == 'symlink' ? assert(File.symlink?(destination)) : assert_equal(2, File.stat(sentinel).nlink)
      end
    end
  end
end
