#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'

class AppKitReceiptsTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir('appkit-receipts-', '/mnt/build/llvm')
    @header = File.join(@dir, 'header.h')
    @compiler = File.join(@dir, 'clang')
    @object = File.join(@dir, 'object.o')
    [@header, @compiler, @object].each { |p| File.write(p, p) }
    @receipt = @object + '.provenance.json'
    hash = ->(p) { Digest::SHA256.file(p).hexdigest }
    File.write(@receipt, JSON.generate('compiler' => {'path' => @compiler, 'sha256' => hash.call(@compiler)},
                                        'inputs' => {@header => hash.call(@header)},
                                        'object_sha256' => hash.call(@object)))
    assert check('--seal', @object).success?
    checker = File.join(__dir__, 'check-appkit-receipts.rb')
    File.write(File.join(@dir, 'build.ninja'), "rule verify\n  command = ruby #{checker} --check $in\nbuild verify: verify #{@object}\n")
  end

  def teardown
    require 'fileutils'
    FileUtils.remove_entry(@dir)
  end

  def check(*args)
    _out, _err, status = Open3.capture3('ruby', File.join(__dir__, 'check-appkit-receipts.rb'), *args)
    status
  end

  def ninja_check
    _out, _err, status = Open3.capture3('ninja', '-C', @dir, 'verify')
    status
  end

  def test_unmodified_receipt_passes
    assert ninja_check.success?
  end

  def test_changed_header_with_preserved_mtime_fails
    t = File.mtime(@header)
    File.write(@header, 'changed header')
    File.utime(t, t, @header)
    refute ninja_check.success?
  end

  def test_changed_object_fails
    File.write(@object, 'changed object')
    refute ninja_check.success?
  end

  def test_changed_compiler_with_preserved_mtime_fails
    t = File.mtime(@compiler)
    File.write(@compiler, 'changed compiler')
    File.utime(t, t, @compiler)
    refute ninja_check.success?
  end

  def test_changed_receipt_fails
    File.open(@receipt, 'a') { |f| f.puts ' ' }
    refute ninja_check.success?
  end

  def test_bootstrap_checker_rejects_changed_input_with_preserved_mtime
    manifest = File.join(@dir, 'bootstrap.json')
    File.write(manifest, JSON.generate('header.h' => Digest::SHA256.file(@header).hexdigest))
    checker = File.join(__dir__, 'check-appkit-bootstrap.rb')
    _out, _err, status = Open3.capture3('ruby', checker, @dir, manifest)
    assert status.success?
    t = File.mtime(@header)
    File.write(@header, 'changed bootstrap input')
    File.utime(t, t, @header)
    _out, _err, status = Open3.capture3('ruby', checker, @dir, manifest)
    refute status.success?
  end

  def test_staging_rejects_symlinked_outputs_and_ancestors
    sentinel = File.join(@dir, 'sentinel')
    File.write(sentinel, 'unchanged')
    scripts = {
      'stage-appkit-generated.rb' => %w[source lex yacc tar receipt recipe],
      'package-appkit-pswrap.rb' => %w[pswrap appkit runner]
    }
    scripts.each do |script, args|
      ['', '.provenance.json', '.provenance.json.sha256'].each do |suffix|
        output = File.join(@dir, 'staged')
        link = output + suffix
        File.symlink(sentinel, link)
        _out, err, status = Open3.capture3('ruby', File.join(__dir__, script), output, *args)
        refute status.success?, "#{script} accepted #{link}"
        assert_match(/refusing symlink/, err)
        assert_equal 'unchanged', File.read(sentinel)
        File.unlink(link)
      end
      link = File.join(@dir, 'ancestor')
      File.symlink(@dir, link)
      _out, err, status = Open3.capture3('ruby', File.join(__dir__, script), File.join(link, 'staged'), *args)
      refute status.success?, "#{script} accepted symlinked ancestor"
      assert_match(/refusing symlink/, err)
      assert_equal 'unchanged', File.read(sentinel)
      File.unlink(link)
    end
  end
end
