#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'digest'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class DOS32PackageTest < Minitest::Test
  PACKAGE_SCRIPT = File.expand_path('../package.rb', __dir__)

  def setup
    @temporary_directory = Dir.mktmpdir('dos32-package-test-')
    @resource = File.join(@temporary_directory, 'resource')
    FileUtils.mkdir_p(File.join(@resource, 'include'))
    FileUtils.mkdir_p(File.join(@resource, 'lib', 'dos32', 'include'))
    File.write(File.join(@resource, 'include', 'stdio.h'), "/* host header */\n")
    File.write(File.join(@resource, 'lib', 'dos32', 'include', 'stdint.h'), "/* DOS header */\n")

    lib = File.join(@resource, 'lib', 'dos32')
    %w[DOS32.A I386.A LIBCXX.A LIBCXXAB.A UNWIND.A crt0.o loader.o dos32.ld].each do |name|
      File.binwrite(File.join(lib, name), "#{name}\n")
    end
    File.write(File.join(lib, 'libm.a'), "INPUT ( DOS32.A )\n")

    @tools = File.join(@temporary_directory, 'tools')
    FileUtils.mkdir_p(@tools)
    %w[CLANG.EXE LLD.EXE LLVM-AR.EXE].each do |name|
      File.binwrite(File.join(@tools, name), "MZ\0\0#{name}\n")
    end
    File.binwrite(File.join(@tools, 'IA16BOOT.EXE'), "MZ\0\0IA16BOOT.EXE\n")
  end

  def teardown
    FileUtils.remove_entry(@temporary_directory) if @temporary_directory && File.exist?(@temporary_directory)
  end

  def test_stock_resource_keeps_thread_archive_out_of_package
    package = build_package('stock')

    refute File.exist?(thread_archive(package))
  end

  def test_installed_thread_archive_is_packaged_under_short_opt_in_path
    source = File.join(@resource, 'lib', 'dos32', 'threaded', 'DOS32THREADS.A')
    FileUtils.mkdir_p(File.dirname(source))
    File.binwrite(source, 'scheduler archive')

    package = build_package('threaded')

    assert_equal 'scheduler archive', File.binread(thread_archive(package))
  end

  def test_math_alias_is_packaged_under_its_short_name
    package = build_package('math')

    assert_equal "INPUT ( DOS32.A )\n",
                 File.binread(File.join(package, 'SDK', 'LIB', 'DOS32', 'LIBM.A'))
  end

  def test_c_alias_is_packaged_even_with_an_older_resource_tree
    package = build_package('libc')

    assert_equal "INPUT ( DOS32.A )\n",
                 File.binread(File.join(package, 'SDK', 'LIB', 'DOS32', 'LIBC.A'))
  end

  def test_boot_generator_is_optional_and_staged_under_its_dos_name
    ordinary = build_package('ordinary')
    refute File.exist?(File.join(ordinary, 'IA16BOOT.EXE'))

    package = build_package('boot', ia16_boot: true)

    assert_equal File.binread(File.join(@tools, 'IA16BOOT.EXE')),
                 File.binread(File.join(package, 'IA16BOOT.EXE'))
    assert_match(/IA16BOOT\.EXE SHA-256 #{Digest::SHA256.hexdigest(File.binread(File.join(@tools, 'IA16BOOT.EXE')))}/,
                 @last_stdout)
  end

  def test_boot_generator_must_be_an_mz_executable
    invalid = File.join(@tools, 'NOTBOOT.EXE')
    File.binwrite(invalid, 'not an MZ executable')
    output = File.join(@temporary_directory, 'package-invalid-boot')
    stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, PACKAGE_SCRIPT,
      '--clang', File.join(@tools, 'CLANG.EXE'),
      '--lld', File.join(@tools, 'LLD.EXE'),
      '--llvm-ar', File.join(@tools, 'LLVM-AR.EXE'),
      '--llvm-ia16-boot', invalid,
      '--resource-dir', @resource,
      '--output', output
    )

    refute status.success?
    assert_match(/llvm-ia16-boot is not an MZ executable/, stderr)
    refute File.exist?(output)
  end

  private

  def build_package(name, ia16_boot: false)
    output = File.join(@temporary_directory, "package-#{name}")
    command = [
      RbConfig.ruby, PACKAGE_SCRIPT,
      '--clang', File.join(@tools, 'CLANG.EXE'),
      '--lld', File.join(@tools, 'LLD.EXE'),
      '--llvm-ar', File.join(@tools, 'LLVM-AR.EXE'),
      '--resource-dir', @resource,
      '--output', output
    ]
    command.insert(command.index('--resource-dir'), '--llvm-ia16-boot', File.join(@tools, 'IA16BOOT.EXE')) if ia16_boot
    stdout, stderr, status = Open3.capture3(*command)
    assert status.success?, "package.rb failed:\n#{stdout}\n#{stderr}"
    @last_stdout = stdout
    output
  end

  def thread_archive(package)
    File.join(package, 'SDK', 'LIB', 'DOS32', 'THREADED', 'THREADS.A')
  end
end
