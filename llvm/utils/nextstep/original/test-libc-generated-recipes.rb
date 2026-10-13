#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--recipe-manifest FILE') { |value| options[:recipe_manifest] = value }
  parser.on('--input-manifest FILE') { |value| options[:input_manifest] = value }
end.parse!
abort 'missing source root or generator manifests' unless
  %i[source_root sysroot recipe_manifest input_manifest].all? { |key| options[key] }
options.each { |key, value| options[key] = File.expand_path(value) }

class OriginalLibcGeneratedRecipesTest < Minitest::Test
  def setup
    @options = $original_libc_generated_recipe_options
    @checker = File.join(__dir__, 'check-libc-generated-recipe.rb')
    @args = [RbConfig.ruby, @checker, '--verify-original-generator-recipes',
      '--source-root', @options.fetch(:source_root),
      '--sysroot', @options.fetch(:sysroot),
      '--recipe-manifest', @options.fetch(:recipe_manifest),
      '--input-manifest', @options.fetch(:input_manifest)]
  end

  def test_pinned_original_makefiles_and_generator_sources_are_verified_without_running_them
    stdout, stderr, status = Open3.capture3(*@args)

    assert status.success?, stderr
    assert_match(/Verified original generator recipes:.*mach.*netinfo.*usr\.include/m, stdout)
    assert_match(/rpcgen.*mig.*make interface/m, stdout)
    refute_match(/generated outputs|output hashes/i, stdout)
  end

  def test_mutated_makefile_pin_is_rejected
    Dir.mktmpdir('nextstep-generated-recipe-', '/mnt/build/llvm') do |directory|
      manifest = File.join(directory, 'recipes.txt')
      lines = File.readlines(@options.fetch(:recipe_manifest))
      fields = lines.find { |line| line.start_with?('mach|') }.chomp.split('|', 3)
      fields[1] = fields[1].sub(/\A./) { |digit| digit == '0' ? '1' : '0' }
      lines[lines.index { |line| line.start_with?('mach|') }] = fields.join('|') + "\n"
      File.write(manifest, lines.join)

      args = @args.dup
      args[args.index('--recipe-manifest') + 1] = manifest
      stdout, stderr, status = Open3.capture3(*args)

      refute status.success?
      assert_match(/Makefile SHA-256 differs from pinned generated recipe/, stderr + stdout)
    end
  end

  def test_generated_sources_fail_closed_without_pinned_original_generators
    stdout, stderr, status = Open3.capture3(*@args, '--require-original-generators')

    refute status.success?
    assert_match(/original rpcgen and mig executables are not pinned/, stderr + stdout)
  end
end

$original_libc_generated_recipe_options = options
