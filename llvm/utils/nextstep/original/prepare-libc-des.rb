#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the narrowly scoped repairs needed by the archived software DES source.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'
STAMP = '.prepare-libc-des-fingerprint'
DES_INPUTS = %w[Makefile des.h des_crypt.c des_soft.c softdes.h softdesdata.c].freeze
EXPECTED_INPUT_SHA256 = {
  'Makefile' => '7b45a7a3755e0ee51939f3a881bf390851a43b2fd85653d2508a9954ea502efd',
  'des.h' => 'a4c1c6f192014ab19921608856b994003a6568206c70750e732d9b9a13358197',
  'des_crypt.c' => 'c44420c5b241eddcbe2d1309bbe9e6a24f88952a5c03ecc60d5f99d777d0acfc',
  'des_soft.c' => '5394419263b899767b2ddb794c23b1bf30010c79e0d4d1032392794b1d986189',
  'softdes.h' => 'a7f17bcb3f13b303992fd60e3100a78964e8c0623aacad0dbe9c45eb5cfe6d01',
  'softdesdata.c' => 'a9dc69613c99ed6c06c3ff9068d11b5196b74bb01a3b12c52a299ec81eb75318'
}.freeze
EXPECTED_CFILES = %w[des_crypt.c des_soft.c].freeze

def inside?(path, parent)
  path == parent || path.start_with?(parent + File::SEPARATOR)
end

def reject_symlink_components(path, label)
  current = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next unless File.exist?(current) || File.symlink?(current)
    abort "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
  end
end

def check_stage_entries(path)
  return unless File.exist?(path) || File.symlink?(path)
  abort "staging directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "staging path is not a directory: #{path}" unless File.directory?(path)
  expected = %w[des_soft.c inputs.json] + [STAMP]
  unexpected = Dir.children(path) - expected
  abort "unexpected staging entries: #{unexpected.join(', ')}" unless unexpected.empty?
  Dir.children(path).each do |name|
    entry = File.join(path, name)
    stat = File.lstat(entry)
    abort "staging entry is a symlink: #{entry}" if stat.symlink?
    abort "staging entry is not a regular file: #{entry}" unless stat.file?
  end
end

def write_stage_file(path, content)
  if File.file?(path) && File.binread(path) == content && File.stat(path).nlink == 1
    return
  end

  temporary = Tempfile.new([".#{File.basename(path)}.", '.tmp'], File.dirname(path))
  begin
    temporary.binmode
    temporary.write(content)
    temporary.flush
    temporary.close
    File.chmod(0o644, temporary.path)
    File.rename(temporary.path, path)
  ensure
    temporary.close!
  end
end

def replace_exactly_n(content, before, after, expected, label)
  count = content.scan(Regexp.new(Regexp.escape(before))).length
  abort "#{label} expected #{expected} matches, found #{count}" unless count == expected
  [content.gsub(before, after), count]
end

def replace_regex_exactly_n(content, pattern, expected, label)
  count = content.scan(pattern).length
  abort "#{label} expected #{expected} matches, found #{count}" unless count == expected
  [content.gsub(pattern) { yield(Regexp.last_match) }, count]
end

def makefile_cfiles(makefile)
  lines = makefile.lines
  start = lines.index { |line| line.start_with?('CFILES=') }
  abort 'original DES Makefile has no CFILES assignment' unless start
  text = +''
  index = start
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES=/, '') if index == start
    continued = line.match?(/\\\s*\z/)
    text << line.sub(/\\\s*\z/, ' ')
    break unless continued
    index += 1
    abort 'unterminated original DES Makefile CFILES continuation' if index >= lines.length
  end
  text.split
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-libc-des.rb --source-dir DIR --work-dir DIR --output-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
end.parse!

required = %i[source_dir work_dir output_dir]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch(:source_dir))
work_arg = File.expand_path(options.fetch(:work_dir))
output_arg = File.expand_path(options.fetch(:output_dir))
reject_symlink_components(source_arg, 'source')
reject_symlink_components(work_arg, 'work directory')
reject_symlink_components(File.dirname(output_arg), 'staging parent')
abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
abort "missing staging parent: #{File.dirname(output_arg)}" unless File.directory?(File.dirname(output_arg))

source_dir = File.realpath(source_arg)
work_dir = File.realpath(work_arg)
output_dir = File.join(File.realpath(File.dirname(output_arg)), File.basename(output_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the output root' if work_dir == output_root
abort 'work directory overlaps original source' if inside?(work_dir, source_dir) || inside?(source_dir, work_dir)
abort "staging output must be below the work directory: #{output_dir}" unless
  output_dir.start_with?(work_dir + File::SEPARATOR)
abort 'staging output overlaps original source' if inside?(output_dir, source_dir) || inside?(source_dir, output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir)

input_bytes = {}
DES_INPUTS.each do |relative|
  path = File.join(source_dir, relative)
  reject_symlink_components(path, 'source input')
  abort "missing original DES input: #{path}" unless File.file?(path)
  input_bytes[relative] = File.binread(path)
end
input_hashes = input_bytes.transform_values { |content| Digest::SHA256.hexdigest(content) }
EXPECTED_INPUT_SHA256.each do |relative, expected|
  actual = input_hashes.fetch(relative)
  abort "unexpected original DES input SHA-256 for #{relative}: #{actual}" unless actual == expected
end

cfiles = makefile_cfiles(input_bytes.fetch('Makefile'))
abort "original DES Makefile CFILES changed: #{cfiles.inspect}" unless cfiles == EXPECTED_CFILES

adapter = input_bytes.fetch('des_soft.c')
adapter, pointer_declarations = replace_exactly_n(
  adapter, 'u_long outR', 'u_long *outR', 4,
  'DES round output parameter declarations')
adapter, cipher_output_declarations = replace_exactly_n(
  adapter, 'u_long outL', 'u_long *outL', 2,
  'cipher output parameter declarations')
adapter, addressable_state = replace_exactly_n(
  adapter, 'register u_long r0, l0, r1, l1;', 'u_long r0, l0, r1, l1;', 1,
  'addressable DES round working values')
adapter, output_assignments = replace_regex_exactly_n(
  adapter, /^([\t ]*)outR =/, 1, 'DES round output assignment') do |match|
  match[1] + '*outR ='
end
cipher_body = /\tdo_F\(iter, inR, outR, kd\);\s*\n\toutR \^= inL;\s*\n\toutL = inR;/
adapter, cipher_output_stores = replace_regex_exactly_n(
  adapter, cipher_body, 1, 'cipher output stores') do
  "\tdo_F(iter, inR, outR, kd);\n\t*outR ^= inL;\n\t*outL = inR;"
end
first_round_calls = /^([\t ]*cipher\([\t ]*\d+,[\t ]*r0,[\t ]*l0,[\t ]*)r1,[\t ]*l1,([\t ]*kd\);)$/
adapter, first_round_count = replace_regex_exactly_n(
  adapter, first_round_calls, 8, 'DES rounds storing r1/l1') do |match|
  match[1] + '&r1, &l1,' + match[2]
end
second_round_calls = /^([\t ]*cipher\([\t ]*\d+,[\t ]*r1,[\t ]*l1,[\t ]*)r0,[\t ]*l0,([\t ]*kd\);)$/
adapter, second_round_count = replace_regex_exactly_n(
  adapter, second_round_calls, 8, 'DES rounds storing r0/l0') do |match|
  match[1] + '&r0, &l0,' + match[2]
end
adapter, expansion_index = replace_exactly_n(
  adapter, 'p = &R_to_ER_tab[2][R.byte0];',
  'p = &R_to_ER_tab[2][R.byte2];', 1, 'R_to_ER byte 2 index')

transform_counts = {
  'output parameter declarations changed from values to pointers' =>
    pointer_declarations + cipher_output_declarations,
  'DES round calls changed to pass output addresses' =>
    first_round_count + second_round_count,
  'DES round output assignments changed to pointer stores' =>
    output_assignments + cipher_output_stores * 2,
  'r0/l0/r1/l1 made addressable for output pointers' => addressable_state,
  'R_to_ER byte 2 uses R.byte2' => expansion_index
}
input_hashes['prepare-libc-des.rb'] = Digest::SHA256.file(File.realpath(__FILE__)).hexdigest
output_hash = Digest::SHA256.hexdigest(adapter)
fingerprint = Digest::SHA256.hexdigest(JSON.generate(input_hashes.sort.to_h))
receipt = {
  'schema' => 'llvm-nextstep-libc-des-adapter-v1',
  'source_dir' => source_dir,
  'inputs' => input_hashes.sort.to_h,
  'makefile_cfiles' => cfiles,
  'outputs' => { 'des_soft.c' => output_hash },
  'transform_counts' => transform_counts
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"
expected_files = { 'des_soft.c' => adapter }

if File.directory?(output_dir)
  expected_names = (expected_files.keys + %w[inputs.json] + [STAMP]).sort
  matches = Dir.children(output_dir).sort == expected_names &&
    File.file?(File.join(output_dir, STAMP)) && File.stat(File.join(output_dir, STAMP)).nlink == 1 &&
    File.read(File.join(output_dir, STAMP)).strip == fingerprint &&
    expected_files.all? do |relative, content|
      File.file?(File.join(output_dir, relative)) &&
        File.stat(File.join(output_dir, relative)).nlink == 1 &&
        Digest::SHA256.file(File.join(output_dir, relative)).hexdigest == Digest::SHA256.hexdigest(content)
    end &&
    File.file?(File.join(output_dir, 'inputs.json')) &&
    File.stat(File.join(output_dir, 'inputs.json')).nlink == 1 &&
    File.binread(File.join(output_dir, 'inputs.json')) == receipt_bytes
  exit 0 if matches
end

FileUtils.mkdir_p(output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir)
expected_files.each do |relative, content|
  write_stage_file(File.join(output_dir, relative), content)
end
write_stage_file(File.join(output_dir, 'inputs.json'), receipt_bytes)
write_stage_file(File.join(output_dir, STAMP), "#{fingerprint}\n")
check_stage_entries(output_dir)
puts "Staged guarded original libc/DES adapter in #{output_dir} (#{transform_counts.values.sum} checked edits)"
