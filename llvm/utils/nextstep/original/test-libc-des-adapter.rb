#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'
require 'tmpdir'

DES_INPUTS = %w[Makefile des.h des_crypt.c des_soft.c softdes.h softdesdata.c].freeze
EXPECTED_INPUT_SHA256 = {
  'Makefile' => '7b45a7a3755e0ee51939f3a881bf390851a43b2fd85653d2508a9954ea502efd',
  'des.h' => 'a4c1c6f192014ab19921608856b994003a6568206c70750e732d9b9a13358197',
  'des_crypt.c' => 'c44420c5b241eddcbe2d1309bbe9e6a24f88952a5c03ecc60d5f99d777d0acfc',
  'des_soft.c' => '5394419263b899767b2ddb794c23b1bf30010c79e0d4d1032392794b1d986189',
  'softdes.h' => 'a7f17bcb3f13b303992fd60e3100a78964e8c0623aacad0dbe9c45eb5cfe6d01',
  'softdesdata.c' => 'a9dc69613c99ed6c06c3ff9068d11b5196b74bb01a3b12c52a299ec81eb75318'
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-des-adapter.rb --source-dir DIR --work-root DIR --helper FILE'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--work-root DIR') { |value| options[:work_root] = value }
  parser.on('--helper FILE') { |value| options[:helper] = value }
end.parse!

required = %i[source_dir work_root helper]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?

source_dir = File.expand_path(options.fetch(:source_dir))
work_root = File.expand_path(options.fetch(:work_root))
helper = File.expand_path(options.fetch(:helper))
abort "missing source directory: #{source_dir}" unless File.directory?(source_dir)
abort "missing work root: #{work_root}" unless File.directory?(work_root)
abort "missing helper: #{helper}" unless File.file?(helper)
DES_INPUTS.each do |name|
  abort "missing original DES input: #{name}" unless File.file?(File.join(source_dir, name))
end
original_hashes = DES_INPUTS.to_h do |name|
  [name, Digest::SHA256.file(File.join(source_dir, name)).hexdigest]
end
abort 'original DES inputs do not match their pinned hashes' unless
  original_hashes == EXPECTED_INPUT_SHA256

$checks = 0
def assert(condition, message)
  abort "FAIL: #{message}" unless condition
  $checks += 1
end

def run_helper(helper, source_dir, work_dir, output_dir)
  Open3.capture3(
    RbConfig.ruby, helper,
    '--source-dir', source_dir,
    '--work-dir', work_dir,
    '--output-dir', output_dir
  )
end

Dir.mktmpdir('libc-des-adapter-test-', work_root) do |scratch|
  work_dir = File.join(scratch, 'work')
  output_dir = File.join(work_dir, 'libc-34.1-des-compat')
  FileUtils.mkdir_p(work_dir)

  stdout, stderr, status = run_helper(helper, source_dir, work_dir, output_dir)
  assert(status.success?, "staging helper failed: #{stdout}#{stderr}")
  output_source = File.join(output_dir, 'des_soft.c')
  receipt_path = File.join(output_dir, 'inputs.json')
  assert(File.file?(output_source), 'staged des_soft.c is missing')
  assert(File.file?(receipt_path), 'adapter input receipt is missing')

  adapted = File.binread(output_source)
  receipt = JSON.parse(File.binread(receipt_path))
  assert(receipt.fetch('schema') == 'llvm-nextstep-libc-des-adapter-v1',
         'unexpected adapter receipt schema')
  assert(receipt.fetch('inputs').slice(*EXPECTED_INPUT_SHA256.keys) == EXPECTED_INPUT_SHA256,
         'receipt does not pin all original DES inputs')
  assert(receipt.fetch('outputs').fetch('des_soft.c') == Digest::SHA256.file(output_source).hexdigest,
         'receipt output hash does not match staged source')
  assert(receipt.fetch('transform_counts') == {
           'output parameter declarations changed from values to pointers' => 6,
           'DES round calls changed to pass output addresses' => 16,
           'DES round output assignments changed to pointer stores' => 3,
           'r0/l0/r1/l1 made addressable for output pointers' => 1,
           'R_to_ER byte 2 uses R.byte2' => 1
         }, 'adapter transform receipt does not report the bounded changes')
  assert(adapted.include?('u_long *outR'), 'staged DES output parameter is not a pointer')
  assert(adapted.include?('u_long *outL'), 'staged cipher output parameter is not a pointer')
  assert(adapted.include?('p = &R_to_ER_tab[2][R.byte2];'),
         'staged expansion table does not read R.byte2')
  assert(!adapted.include?('p = &R_to_ER_tab[2][R.byte0];'),
         'staged expansion table retains the archived byte-index typo')
  assert(adapted.scan(/cipher\(\s*\d+,\s*r0,\s*l0,\s*&r1,\s*&l1,/).length == 8,
         'first eight DES rounds do not store both output halves')
  assert(adapted.scan(/cipher\(\s*\d+,\s*r1,\s*l1,\s*&r0,\s*&l0,/).length == 8,
         'last eight DES rounds do not store both output halves')
  assert((Dir.children(output_dir).sort == %w[.prepare-libc-des-fingerprint des_soft.c inputs.json].sort),
         'staging directory contains unexpected files')

  outputs = [output_source, receipt_path,
             File.join(output_dir, '.prepare-libc-des-fingerprint')]
  original_stats = outputs.to_h do |path|
    stat = File.stat(path)
    [path, [stat.ino, stat.mtime.to_r]]
  end
  stdout, stderr, status = run_helper(helper, source_dir, work_dir, output_dir)
  assert(status.success?, "idempotent helper rerun failed: #{stdout}#{stderr}")
  original_stats.each do |path, expected|
    stat = File.stat(path)
    assert([stat.ino, stat.mtime.to_r] == expected,
           "unchanged adapter output was rewritten: #{File.basename(path)}")
  end

  copy_source = lambda do |destination|
    FileUtils.mkdir_p(destination)
    DES_INPUTS.each do |name|
      FileUtils.cp(File.join(source_dir, name), File.join(destination, name))
    end
  end
  tampered_source_dir = File.join(scratch, 'tampered-source')
  copy_source.call(tampered_source_dir)
  tampered_source = File.join(tampered_source_dir, 'des_soft.c')
  source_bytes = File.binread(tampered_source)
  source_bytes.sub!('R.byte0];', 'R.byte1];') || abort('could not mutate the DES source fixture')
  File.binwrite(tampered_source, source_bytes)
  changed_work = File.join(scratch, 'changed-work')
  FileUtils.mkdir_p(changed_work)
  stdout, stderr, status = run_helper(
    helper, tampered_source_dir, changed_work,
    File.join(changed_work, 'libc-34.1-des-compat')
  )
  assert(!status.success?, 'adapter accepted a changed archived DES implementation')
  assert((stdout + stderr).include?('unexpected original DES input SHA-256 for des_soft.c'),
         "changed source rejected for an unrelated reason: #{stdout}#{stderr}")

  tampered_table_dir = File.join(scratch, 'tampered-table')
  copy_source.call(tampered_table_dir)
  tampered_table = File.join(tampered_table_dir, 'softdesdata.c')
  table_bytes = File.binread(tampered_table)
  table_bytes[0] = (table_bytes.getbyte(0) ^ 1).chr
  File.binwrite(tampered_table, table_bytes)
  table_work = File.join(scratch, 'table-work')
  FileUtils.mkdir_p(table_work)
  stdout, stderr, status = run_helper(
    helper, tampered_table_dir, table_work,
    File.join(table_work, 'libc-34.1-des-compat')
  )
  assert(!status.success?, 'adapter accepted changed included DES tables')
  assert((stdout + stderr).include?('unexpected original DES input SHA-256 for softdesdata.c'),
         "changed table rejected for an unrelated reason: #{stdout}#{stderr}")

  escape_work = File.join(scratch, 'escape-work')
  FileUtils.mkdir_p(escape_work)
  stdout, stderr, status = run_helper(
    helper, source_dir, escape_work, File.join(scratch, 'escaped-output')
  )
  assert(!status.success? && (stdout + stderr).include?('staging output must be below'),
         'adapter accepted output outside its work directory')

  symlink_work = File.join(scratch, 'symlink-work')
  symlink_target = File.join(scratch, 'symlink-target')
  FileUtils.mkdir_p(symlink_work)
  FileUtils.mkdir_p(symlink_target)
  File.symlink(symlink_target, File.join(symlink_work, 'libc-34.1-des-compat'))
  stdout, stderr, status = run_helper(
    helper, source_dir, symlink_work,
    File.join(symlink_work, 'libc-34.1-des-compat')
  )
  assert(!status.success? && (stdout + stderr).include?('staging output path contains symlink'),
         'adapter accepted a symlinked staging output')
end

current_hashes = DES_INPUTS.to_h do |name|
  [name, Digest::SHA256.file(File.join(source_dir, name)).hexdigest]
end
assert(current_hashes == original_hashes, 'adapter tests modified original DES inputs')

puts "LLVM-NEXTSTEP-LIBC-DES-ADAPTER-TEST-PASS checks=#{$checks}"
