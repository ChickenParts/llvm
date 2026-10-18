#!/usr/bin/env ruby

require 'digest'
require 'fileutils'
require 'find'
require 'json'
require 'tempfile'

SA = %w[
  bindec.sa binstr.sa decbin.sa do_func.sa gen_except.sa get_op.sa
  kernel_ex.sa res_func.sa sacos.sa sasin.sa satan.sa satanh.sa scosh.sa
  setox.sa sint.sa skeleton.sa slog2.sa slogn.sa srem_mod.sa ssin.sa
  ssinh.sa stan.sa stanh.sa sto_res.sa stwotox.sa tbldo.sa util.sa
  x_bsun.sa x_fline.sa x_operr.sa x_ovfl.sa x_snan.sa x_store.sa
  x_unfl.sa x_unimp.sa x_unsupp.sa
].freeze

SOURCE_FORMAT = 'next-original-fpsp-source-v1'.freeze
RESULT_FORMAT = 'next-original-fpsp-execution-v1'.freeze
OUTPUT_NAMES = ['fpsp.h', *SA.map { |name| name.sub(/\.sa\z/, '.s') }].freeze
MANIFEST_NAMES = ['Makefile', 'conv.c', 'fpsp.sa', *SA].freeze

def reject_symlink_components(path, allow_missing: false)
  absolute = File.expand_path(path)
  current = File::SEPARATOR
  missing = false

  absolute.split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next if missing

    begin
      stat = File.lstat(current)
    rescue Errno::ENOENT
      raise "missing path component: #{current}" unless allow_missing

      missing = true
      next
    end
    raise "symlink path component: #{current}" if stat.symlink?
  end
  absolute
end

def checked_file(path, label)
  absolute = reject_symlink_components(path)
  stat = File.lstat(absolute)
  raise "#{label} is not a regular file: #{absolute}" unless stat.file?

  File.realpath(absolute)
end

def checked_directory(path, label)
  absolute = reject_symlink_components(path)
  stat = File.lstat(absolute)
  raise "#{label} is not a directory: #{absolute}" unless stat.directory?

  File.realpath(absolute)
end

def path_inside?(path, directory)
  path == directory || path.start_with?(directory + File::SEPARATOR)
end

def paths_overlap?(left, right)
  path_inside?(left, right) || path_inside?(right, left)
end

def canonical_future_path(path)
  absolute = reject_symlink_components(path, allow_missing: true)
  parts = absolute.split(File::SEPARATOR).reject(&:empty?)
  existing = File::SEPARATOR
  missing_parts = []

  parts.each do |part|
    candidate = File.join(existing, part)
    if missing_parts.empty? && File.exist?(candidate)
      existing = candidate
    else
      missing_parts << part
    end
  end

  base = File.realpath(existing)
  File.expand_path(File.join(base, *missing_parts))
end

def reject_symlinks_in_tree(root)
  Find.find(root) do |path|
    stat = File.lstat(path)
    raise "symlink in verified tree: #{path}" if stat.symlink?

    real = File.realpath(path)
    raise "path escapes verified tree: #{path}" unless path_inside?(real, root)
  end
end

def sha256(bytes)
  Digest::SHA256.hexdigest(bytes)
end

def require_digest(value, label)
  raise "invalid SHA-256 in #{label}" unless value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)

  value
end

def read_json(path, label)
  JSON.parse(File.binread(path))
rescue JSON::ParserError => error
  raise "invalid #{label}: #{error.message}"
end

def read_verified_file(path, expected_digest, label)
  bytes = File.binread(path)
  actual_digest = sha256(bytes)
  raise "SHA-256 mismatch for #{label}: expected #{expected_digest}, got #{actual_digest}" unless
    actual_digest == expected_digest

  bytes
end

def checked_child(root, relative, label, type: :file)
  raise "unsafe #{label} path: #{relative}" if
    relative.start_with?(File::SEPARATOR) || relative.split(File::SEPARATOR).include?('..')

  path = File.join(root, relative)
  checked = type == :directory ? checked_directory(path, label) : checked_file(path, label)
  raise "#{label} escapes its root: #{path}" unless path_inside?(checked, root)

  checked
end

def expected_statuses
  %w[first repeat compare].flat_map do |phase|
    OUTPUT_NAMES.map { |name| "#{phase}_#{name}:0" }
  end
end

def verify(manifest_path, execution_root, converter_path)
  manifest_real = checked_file(manifest_path, 'pinned source manifest')
  execution_real = checked_directory(execution_root, 'FPSP execution root')
  converter_real = checked_file(converter_path, 'current converter')
  raise 'current converter is not executable' unless File.executable?(converter_real)

  result_path = checked_child(execution_real, 'RESULT.json', 'execution receipt')
  guest_root = checked_child(execution_real, 'guest-output', 'guest output root', type: :directory)
  reject_symlinks_in_tree(guest_root)

  manifest_bytes = File.binread(manifest_real)
  source_manifest = JSON.parse(manifest_bytes)
  raise "unexpected source manifest format: #{source_manifest['format'].inspect}" unless
    source_manifest['format'] == SOURCE_FORMAT
  raise 'FPSP SA list differs from the literal original Makefile recipe' unless
    source_manifest['sa'] == SA

  source_hashes = source_manifest['sha256']
  raise 'source manifest SHA keys do not match the original recipe inputs' unless
    source_hashes.is_a?(Hash) && source_hashes.keys == MANIFEST_NAMES
  source_hashes.each { |name, digest| require_digest(digest, "source manifest #{name}") }

  result = read_json(result_path, 'execution receipt')
  raise "unexpected execution receipt format: #{result['format'].inspect}" unless
    result['format'] == RESULT_FORMAT
  raise 'source manifest digest differs from execution receipt' unless
    result['source_manifest_sha256'] == sha256(manifest_bytes)

  expected_names = OUTPUT_NAMES
  receipt_outputs = result['outputs']
  raise 'execution receipt output keys or order differ from the original recipe' unless
    receipt_outputs.is_a?(Hash) && receipt_outputs.keys == expected_names
  receipt_outputs.each { |name, digest| require_digest(digest, "execution receipt #{name}") }

  expected = expected_statuses
  raise 'execution receipt statuses differ from the exact original recipe' unless
    result['statuses'] == expected && result['statuses'].length == 111

  status_path = checked_child(guest_root, 'status.log', 'guest status log')
  status_lines = File.binread(status_path).lines(chomp: true)
  raise 'guest status log differs from the exact original recipe' unless status_lines == expected

  converter_bytes = File.binread(converter_real)
  converter_digest = sha256(converter_bytes)
  require_digest(result['converter_sha256'], 'execution receipt converter')
  raise 'current converter digest differs from execution receipt' unless
    converter_digest == result['converter_sha256']

  guest_converter_path = checked_child(guest_root, 'conv', 'transferred converter')
  guest_converter_bytes = File.binread(guest_converter_path)
  raise 'transferred guest converter differs from current converter' unless
    sha256(guest_converter_bytes) == converter_digest

  MANIFEST_NAMES.each do |name|
    source_path = checked_child(guest_root, name, "transferred source #{name}")
    read_verified_file(source_path, source_hashes.fetch(name), "transferred source #{name}")
  end

  first_root = checked_child(guest_root, 'first', 'first output set', type: :directory)
  repeat_root = checked_child(guest_root, 'repeat', 'repeat output set', type: :directory)
  [first_root, repeat_root].zip(%w[first repeat]).each do |directory, label|
    names = Dir.children(directory)
    raise "#{label} output names differ from the original recipe" unless names.sort == expected_names.sort
  end

  output_bytes = {}
  expected_names.each do |name|
    expected_digest = receipt_outputs.fetch(name)
    first_path = checked_child(first_root, name, "first output #{name}")
    repeat_path = checked_child(repeat_root, name, "repeat output #{name}")
    first_bytes = read_verified_file(first_path, expected_digest, "first output #{name}")
    repeat_bytes = read_verified_file(repeat_path, expected_digest, "repeat output #{name}")
    raise "first and repeat output differ for #{name}" unless first_bytes == repeat_bytes

    output_bytes[name] = first_bytes
  end

  {
    manifest: manifest_real,
    execution_root: execution_real,
    guest_root: guest_root,
    converter: converter_real,
    output_bytes: output_bytes
  }
end

def copy_outputs(verified, destination)
  destination_real = canonical_future_path(destination)
  allowed_output_root = File.realpath('/mnt/build/llvm')
  unless destination_real.start_with?(allowed_output_root + File::SEPARATOR)
    raise 'FPSP generated outputs must be below /mnt/build/llvm'
  end
  protected_inputs = [verified.fetch(:manifest), verified.fetch(:execution_root),
                      verified.fetch(:converter)]
  protected_inputs.each do |input|
    raise "destination overlaps read-only input: #{input}" if paths_overlap?(destination_real, input)
  end

  if File.exist?(destination_real)
    stat = File.lstat(destination_real)
    raise "destination is not a directory: #{destination_real}" unless stat.directory?
    reject_symlinks_in_tree(File.realpath(destination_real))
    existing_names = Dir.children(destination_real)
    unknown = existing_names - OUTPUT_NAMES
    raise "destination contains unexpected entries: #{unknown.join(', ')}" unless unknown.empty?
  end

  FileUtils.mkdir_p(destination_real)
  verified.fetch(:output_bytes).each do |name, bytes|
    path = File.join(destination_real, name)
    if File.exist?(path)
      stat = File.lstat(path)
      raise "destination output is not a regular file: #{path}" unless stat.file?
      next if File.binread(path) == bytes
    elsif File.symlink?(path)
      raise "symlink destination output: #{path}"
    end

    Tempfile.create([".#{name}.", '.tmp'], destination_real) do |temporary|
      temporary.binmode
      temporary.write(bytes)
      temporary.flush
      temporary.close
      File.chmod(0o644, temporary.path)
      File.rename(temporary.path, path)
    end
  end

  expected_names = OUTPUT_NAMES.sort
  actual_names = Dir.children(destination_real).sort
  raise 'destination output set is incomplete after copy' unless actual_names == expected_names
end

def main
  unless (3..4).cover?(ARGV.length)
    warn 'usage: generated-fpsp.rb PINNED_MANIFEST EXECUTION_ROOT CURRENT_CONVERTER [DESTINATION]'
    exit 2
  end

  manifest_path, execution_root, converter_path, destination = ARGV
  verified = verify(manifest_path, execution_root, converter_path)
  if destination
    copy_outputs(verified, destination)
    puts "Verified #{OUTPUT_NAMES.length} unchanged original FPSP outputs; copied to #{destination}"
  else
    puts "Verified #{OUTPUT_NAMES.length} unchanged original FPSP outputs (read-only)"
  end
end

begin
  main
rescue StandardError => error
  warn "generated-fpsp.rb: #{error.message}"
  exit 1
end
