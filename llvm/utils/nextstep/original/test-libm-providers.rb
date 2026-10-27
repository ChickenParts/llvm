#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'open3'
require 'json'
require 'tmpdir'
require 'fileutils'

class LibmProvidersTest < Minitest::Test
  def test_pins_reject_source_and_recipe_tampering
    source = ENV.fetch('NEXT_SOURCE_ROOT')
    sdk = ENV.fetch('NEXT_SYSROOT')
    manifest = File.join(__dir__, 'libm-provider-manifest.json')
    checker = File.join(__dir__, 'check-libm-providers.rb')
    data = JSON.parse(File.read(manifest))
    Dir.mktmpdir('libm-check-') do |copy|
      data.fetch('files').each do |file|
        path = file.fetch('path')
        FileUtils.mkdir_p(File.dirname(File.join(copy, file.fetch('root'), path)))
        FileUtils.cp(File.join(file.fetch('root') == 'source' ? source : sdk, path), File.join(copy, file.fetch('root'), path))
      end
      run = -> { Open3.capture3('ruby', checker, '--source-root', File.join(copy, 'source'), '--sdk', File.join(copy, 'sdk'), '--manifest', manifest) }
      assert run.call.last.success?, 'original inputs must be accepted'
      %w[libm-11/acosh.c libm-11/Makefile libc-34.1/usr.include/math.h].each do |path|
        File.open(File.join(copy, 'source', path), 'ab') { |f| f.write("\n tamper") }
        refute run.call.last.success?, "tampering #{path} must be rejected"
        FileUtils.cp(File.join(source, path), File.join(copy, 'source', path))
      end
    end
  end
  def test_archive_members_and_object_bytes_are_checked
    source = ENV.fetch("NEXT_SOURCE_ROOT")
    sdk = ENV.fetch("NEXT_SYSROOT")
    original = ENV.fetch("NEXT_LIBM_BUILD")
    toolchain = ENV.fetch("NEXT_TOOLCHAIN")
    checker = File.join(__dir__, "check-libm-providers.rb")
    manifest = File.join(__dir__, "libm-provider-manifest.json")
    Dir.mktmpdir("libm-output-") do |build|
      FileUtils.cp_r(File.join(original, "libm-providers"), build)
      dir = File.join(build, "libm-providers")
      archive = File.join(dir, "libnext-original-libm-providers.a")
      ar = File.join(toolchain, "bin/llvm-ar")
      args = ["ruby", checker, "--source-root", source, "--sdk", sdk,
              "--manifest", manifest, "--build-root", build, "--archive", archive,
              "--compiler", File.join(toolchain, "bin/clang"), "--ar", ar,
              "--nm", File.join(toolchain, "bin/llvm-nm"), "--receipt", File.join(dir, "receipt.json")]
      File.open(File.join(dir, "acosh.o"), "ab") { |f| f.write("tamper") }
      _, err, status = Open3.capture3(*args)
      refute status.success?
      assert_includes err, "archive object differs"
      FileUtils.cp(File.join(original, "libm-providers/acosh.o"), dir)
      assert Open3.capture3(ar, "d", archive, "acosh.o").last.success?
      _, err, status = Open3.capture3(*args)
      refute status.success?
      assert_includes err, "archive members differ"
    end
  end

end
