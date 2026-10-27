#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'open3'
require 'json'
require 'digest'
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
              "--compiler", ENV.fetch("NEXT_CLANG"), "--ar", ar,
              "--nm", File.join(toolchain, "bin/llvm-nm"), "--receipt", File.join(dir, "receipt.json")]
      resource = ENV.fetch("NEXT_RUNTIME_RESOURCE_DIR_FLAG")
      args.concat(["--resource-flag", resource]) unless resource.empty?
      File.open(File.join(dir, "acosh.o"), "ab") { |f| f.write("tamper") }
      _, err, status = Open3.capture3(*args)
      refute status.success?
      assert_includes err, "archive object differs"
      FileUtils.cp(File.join(original, "libm-providers/acosh.o"), dir)
      # Add one member byte and the required ar alignment byte directly. The
      # old checker accepted any small run of newline bytes as padding.
      bytes = File.binread(archive)
      # Locate the member by its BSD extended-name payload instead of assuming
      # the archive's symbol table size.
      member_name = bytes.index("acosh.o" + 0.chr)
      header = member_name - 60
      size = bytes.byteslice(header + 48, 10).to_i
      finish = header + 60 + size
      bytes[header + 48, 10] = (size + 1).to_s.ljust(10)
      bytes.insert(finish, "\n\n")
      File.binwrite(archive, bytes)
      _, err, status = Open3.capture3(*args)
      refute status.success?
      assert_includes err, 'archive object differs'
      FileUtils.cp(File.join(original, "libm-providers/libnext-original-libm-providers.a"), archive)

      assert Open3.capture3(ar, "d", archive, "acosh.o").last.success?
      _, err, status = Open3.capture3(*args)
      refute status.success?
      assert_includes err, "archive members differ"
    end
  end
  def test_receipt_records_actual_compile_provenance
    build = ENV.fetch('NEXT_LIBM_BUILD')
    dir = File.join(build, 'libm-providers')
    receipt = JSON.parse(File.read(File.join(dir, 'receipt.json')))
    provenance = JSON.parse(File.read(File.join(dir, 'acosh.o.provenance.json')))
    assert_equal provenance, receipt.fetch('objects').fetch(File.join(dir, 'acosh.o'))
    assert_equal File.realpath(ENV.fetch('NEXT_CLANG')), provenance.fetch('compiler').fetch('path')
    resource = ENV.fetch('NEXT_RUNTIME_RESOURCE_DIR_FLAG')
    assert_includes provenance.fetch('argv'), resource unless resource.empty?
    assert_includes provenance.fetch('argv'), '-O0'
    assert provenance.fetch('inputs').keys.any? { |p| p.end_with?('/math.h') }
  end
  def test_rejects_changed_provenance_and_unpinned_dependencies
    build = ENV.fetch('NEXT_LIBM_BUILD')
    dir = File.join(build, 'libm-providers')
    object = File.join(dir, 'acosh.o')
    sidecar = object + '.provenance.json'
    depfile = object + '.d'
    toolchain = ENV.fetch('NEXT_TOOLCHAIN')
    original_record = File.binread(sidecar)
    original_deps = File.binread(depfile)
    args = ['ruby', File.join(__dir__, 'check-libm-providers.rb'),
      '--source-root', ENV.fetch('NEXT_SOURCE_ROOT'), '--sdk', ENV.fetch('NEXT_SYSROOT'),
      '--manifest', File.join(__dir__, 'libm-provider-manifest.json'), '--build-root', build,
      '--archive', File.join(dir, 'libnext-original-libm-providers.a'),
      '--compiler', ENV.fetch('NEXT_CLANG'), '--ar', File.join(toolchain, 'bin/llvm-ar'),
      '--nm', File.join(toolchain, 'bin/llvm-nm'), '--receipt', File.join(dir, 'receipt.json')]
    resource = ENV.fetch('NEXT_RUNTIME_RESOURCE_DIR_FLAG')
    args.concat(['--resource-flag', resource]) unless resource.empty?
    begin
      {'compiler' => 'compiler identity changed', 'argv' => 'compile argv mismatch',
       'inputs' => 'compile input identities mismatch', 'object' => 'compile object identity mismatch'}.each do |kind, error|
        record = JSON.parse(original_record)
        case kind
        when 'compiler' then record['compiler']['sha256'] = '0' * 64
        when 'argv' then record['argv'] << '-pg'
        when 'inputs' then record['inputs'][record['inputs'].keys.first] = '0' * 64
        when 'object' then record['object_sha256'] = '0' * 64
        end
        File.write(sidecar, JSON.generate(record))
        _, stderr, status = Open3.capture3(*args)
        refute status.success?, kind
        assert_includes stderr, error
      end
      Dir.mktmpdir('libm-compiler-') do |tmp|
        fake = File.join(tmp, 'clang')
        File.binwrite(fake, 'compiler before')
        record = JSON.parse(original_record)
        record['compiler'] = {'path' => File.realpath(fake), 'sha256' => Digest::SHA256.file(fake).hexdigest}
        record['argv'][0] = fake
        File.write(sidecar, JSON.generate(record))
        fake_args = args.dup
        fake_args[fake_args.index('--compiler') + 1] = fake
        # Other objects retain the original compiler, so a successful forged
        # first record reaches the second object before detecting the mismatch.
        _, stderr, status = Open3.capture3(*fake_args)
        refute status.success?
        assert_includes stderr, 'asincos.o'
        timestamp = File.mtime(fake)
        File.binwrite(fake, 'compiler after!')
        File.utime(timestamp, timestamp, fake)
        _, stderr, status = Open3.capture3(*fake_args)
        refute status.success?
        assert_includes stderr, 'compiler identity changed'
        assert_includes stderr, 'acosh.o'
      end
      File.binwrite(sidecar, original_record)
      Dir.mktmpdir('libm-header-') do |tmp|
        header = File.join(tmp, 'unexpected.h')
        File.write(header, '/* unpinned header */')
        File.open(depfile, 'ab') { |f| f.write(" #{header}\n") }
        _, stderr, status = Open3.capture3(*args)
        refute status.success?
        assert_includes stderr, 'unpinned dependency'
      end
    ensure
      File.binwrite(sidecar, original_record)
      File.binwrite(depfile, original_deps)
    end
  end

end
