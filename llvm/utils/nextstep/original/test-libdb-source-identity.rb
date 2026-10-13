#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

HELPER = File.join(__dir__, 'prepare-libdb.rb')
INPUTS = %w[
  db.c dbInit.c dbError.c dbCat.c defaults.c dbUnlink.c dbLock.c dbPrint.c
  dbData.c dbExists.c dbGlobals.c db.h defaults.h internal.h
].freeze

def check(condition, message)
  abort message unless condition
end

Dir.mktmpdir('nextstep-libdb-identity-', '/mnt/build/llvm') do |root|
  source = File.join(root, 'source')
  stage = File.join(root, 'stage')
  FileUtils.mkdir_p(source)
  INPUTS.each do |relative|
    File.binwrite(File.join(source, relative), "original bytes: #{relative}\0\n")
  end

  output, status = Open3.capture2e(
    RbConfig.ruby, HELPER, '--source-dir', source, '--staging-dir', stage
  )
  check(status.success?, "identity staging failed: #{output}")
  INPUTS.each do |relative|
    original = File.binread(File.join(source, relative))
    staged = File.binread(File.join(stage, relative))
    check(staged == original, "staged #{relative} differs from original bytes")
  end

  stale_options = [
    ['--patch', File.join(__dir__, 'libdb-compat.patch')],
    ['--patch-tool', '/usr/bin/patch']
  ]
  stale_options.each do |arguments|
    before = INPUTS.to_h { |relative| [relative, File.binread(File.join(stage, relative))] }
    output, status = Open3.capture2e(
      RbConfig.ruby, HELPER, '--source-dir', source, '--staging-dir', stage,
      *arguments
    )
    check(!status.success?, "stale #{arguments.first} option was accepted")
    check(INPUTS.all? { |relative| File.binread(File.join(stage, relative)) == before.fetch(relative) },
          "stale #{arguments.first} option changed staged source bytes")
  end

  File.binwrite(File.join(stage, 'internal.h'), 'stale staged bytes')
  output, status = Open3.capture2e(
    RbConfig.ruby, HELPER, '--source-dir', source, '--staging-dir', stage
  )
  check(status.success?, "identity stage did not repair a stale copy: #{output}")
  check(File.binread(File.join(stage, 'internal.h')) == File.binread(File.join(source, 'internal.h')),
        'identity stage did not restore exact original header bytes')
end

puts 'libdb source identity tests passed'
