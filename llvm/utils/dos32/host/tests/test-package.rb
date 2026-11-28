#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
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

  private

  def build_package(name)
    output = File.join(@temporary_directory, "package-#{name}")
    stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, PACKAGE_SCRIPT,
      '--clang', File.join(@tools, 'CLANG.EXE'),
      '--lld', File.join(@tools, 'LLD.EXE'),
      '--llvm-ar', File.join(@tools, 'LLVM-AR.EXE'),
      '--resource-dir', @resource,
      '--output', output
    )
    assert status.success?, "package.rb failed:\n#{stdout}\n#{stderr}"
    output
  end

  def thread_archive(package)
    File.join(package, 'SDK', 'LIB', 'DOS32', 'THREADED', 'THREADS.A')
  end
end
