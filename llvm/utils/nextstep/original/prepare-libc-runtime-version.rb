#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

FORMAT = 'nextstep-original-libc-runtime-version-prepared-v1'
RECEIPT_FORMAT = 'nextstep-original-libc-runtime-version-receipt-v1'
PREPARED_MARKER = "Prepared by #{File.basename(__FILE__)}\n"
ORIGINAL_SCRIPT_RELATIVE_PATH = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
RECEIPT_FILES = %w[vers_string.csh libc_vers.raw.c version-results.txt version.stderr].freeze
VERSION_RESULTS = "VERSION-STATUS=0\nVERSION-PASS\n".b.freeze
RAW_C_PATTERN = /\Astatic const char SGS_VERS\[160\] = "((?:[^"\\]|\\.)*)";\n\z/n

def fail_check(message)
  raise RuntimeError, message
end

def sha256_bytes(bytes)
  Digest::SHA256.hexdigest(bytes)
end

def sha256_file(path)
  Digest::SHA256.file(path).hexdigest
end

def absolute_path!(path, label)
  fail_check("#{label} path must be absolute: #{path.inspect}") unless
    path.is_a?(String) && Pathname.new(path).absolute?
  File.expand_path(path)
end

def within?(path, root)
  path == root || path.start_with?("#{root}#{File::SEPARATOR}")
end

def paths_overlap?(left, right)
  within?(left, right) || within?(right, left)
end

def ensure_receipt_files!(receipt_dir)
  RECEIPT_FILES.to_h do |name|
    path = File.join(receipt_dir, name)
    fail_check("version receipt input is missing or not a regular file: #{path}") unless
      File.file?(path) && !File.symlink?(path)
    [name, File.binread(path)]
  end
end

def clang_revision!(clang_path)
  stdout, stderr, status = Open3.capture3(clang_path, '--version')
  fail_check("could not query clang --version: #{stderr}#{stdout}") unless status.success?
  first_line = stdout.lines.first.to_s
  matches = first_line.scan(/\b[0-9a-f]{40}\b/i)
  fail_check('clang --version must contain one 40-hex Git revision on its first line') unless
    matches.length == 1
  matches.first.downcase
end

def validate_inputs!(options)
  source_root = File.realpath(absolute_path!(options.fetch(:source_root), 'original source root'))
  receipt_dir = File.realpath(absolute_path!(options.fetch(:receipt_dir), 'version receipt directory'))
  clang_path = File.realpath(absolute_path!(options.fetch(:clang), 'clang'))
  fail_check("original source root is not a directory: #{source_root}") unless File.directory?(source_root)
  fail_check("version receipt path is not a directory: #{receipt_dir}") unless File.directory?(receipt_dir)
  fail_check("clang is not an executable file: #{clang_path}") unless File.file?(clang_path) && File.executable?(clang_path)
  script_sha = options.fetch(:script_sha256)
  fail_check('original vers_string script SHA-256 pin must be 64 lowercase hex digits') unless
    script_sha.match?(/\A[0-9a-f]{64}\z/)
  overlay_hash = options.fetch(:overlay_git_hash)
  fail_check('overlay Git hash must be exactly 40 hexadecimal digits') unless
    overlay_hash.match?(/\A[0-9a-f]{40}\z/i)

  script_path = File.join(source_root, ORIGINAL_SCRIPT_RELATIVE_PATH)
  fail_check("original vers_string script is missing: #{script_path}") unless File.file?(script_path)
  script_bytes = File.binread(script_path)
  actual_script_sha = sha256_bytes(script_bytes)
  fail_check('original vers_string script SHA-256 differs from the pinned source identity') unless
    actual_script_sha == script_sha
  receipt_files = ensure_receipt_files!(receipt_dir)
  copied_script = receipt_files.fetch('vers_string.csh')
  fail_check('receipt script bytes differ from the pinned original vers_string script') unless
    sha256_bytes(copied_script) == script_sha && copied_script == script_bytes
  results = receipt_files.fetch('version-results.txt')
  fail_check('original vers_string receipt must report VERSION-STATUS=0 and VERSION-PASS') unless
    results == VERSION_RESULTS
  fail_check('original vers_string stderr receipt is not empty') unless
    receipt_files.fetch('version.stderr').empty?
  raw_c = receipt_files.fetch('libc_vers.raw.c')
  match = RAW_C_PATTERN.match(raw_c)
  fail_check('raw libc_vers C must contain exactly one SGS_VERS[160] declaration and no extra C') unless match
  literal = match[1]
  fail_check('raw SGS_VERS initializer does not fit the historical 160-byte array') unless
    literal.bytesize < 160
  llvm_hash = clang_revision!(clang_path)

  {
    source_root: source_root,
    receipt_dir: receipt_dir,
    clang_path: clang_path,
    script_path: script_path,
    script_sha256: actual_script_sha,
    raw_c: raw_c,
    raw_c_sha256: sha256_bytes(raw_c),
    version_results_sha256: sha256_bytes(results),
    generator_status: 0,
    llvm_git_hash: llvm_hash,
    overlay_git_hash: overlay_hash.downcase
  }
end

def validate_output_dir!(path, build_root, input_paths)
  output = File.expand_path(absolute_path!(path, 'version output directory'))
  root = File.realpath(absolute_path!(build_root, 'build root'))
  parent = File.realpath(File.dirname(output))
  output = File.join(parent, File.basename(output))
  fail_check("version output must be below the owned build root: #{output}") unless
    within?(output, root) && output != root
  input_paths.each do |input|
    fail_check("version output overlaps read-only input: #{input}") if paths_overlap?(output, File.realpath(input))
  end
  return output unless File.exist?(output)
  fail_check("version output cannot be a symlink: #{output}") if File.symlink?(output)
  fail_check("version output is not a directory: #{output}") unless File.directory?(output)
  return output if Dir.empty?(output)
  marker = File.join(output, '.nextstep-runtime-version-owner')
  allowed = %w[libc_vers.c prepared-receipt.json receipt.json .nextstep-runtime-version-owner]
  fail_check("version output is not owned by this helper: #{output}") unless
    File.file?(marker) && !File.symlink?(marker) && File.binread(marker) == PREPARED_MARKER
  unexpected = Dir.children(output) - allowed
  fail_check("version output has unexpected contents: #{unexpected.join(', ')}") unless unexpected.empty?
  allowed.reject { |name| name == '.nextstep-runtime-version-owner' }.each do |name|
    entry = File.join(output, name)
    fail_check("version output contains a symlink: #{entry}") if File.symlink?(entry)
  end
  output
end

def generated_source(raw_c, identity)
  suffix = <<~C.b
    static const char NEXT_LIBC_LLVM_GIT[] = "LLVM_GIT:#{identity.fetch(:llvm_git_hash)}";
    static const char NEXT_LIBC_OVERLAY_GIT[] = "OVERLAY_GIT:#{identity.fetch(:overlay_git_hash)}";
  C
  raw_c + suffix
end

def prepared_receipt(identity, output_dir, generated_c)
  {
    'format' => FORMAT,
    'generator_status' => identity.fetch(:generator_status),
    'original_script_path' => File.join(identity.fetch(:source_root), ORIGINAL_SCRIPT_RELATIVE_PATH),
    'original_script_sha256' => identity.fetch(:script_sha256),
    'receipt_script_sha256' => identity.fetch(:script_sha256),
    'raw_c_path' => File.join(identity.fetch(:receipt_dir), 'libc_vers.raw.c'),
    'raw_c_sha256' => identity.fetch(:raw_c_sha256),
    'version_results_sha256' => identity.fetch(:version_results_sha256),
    'generated_source_path' => File.join(output_dir, 'libc_vers.c'),
    'generated_source_sha256' => sha256_bytes(generated_c),
    'llvm_git_hash' => identity.fetch(:llvm_git_hash),
    'overlay_git_hash' => identity.fetch(:overlay_git_hash),
    'historical_build_metadata_preserved' => true,
    'build_metadata_provenance' => 'preserved from the original vers_string receipt; it is not the current host build time',
    'git_metadata_provenance' => 'LLVM_GIT comes from clang --version; OVERLAY_GIT is the explicit or resolved overlay revision'
  }
end

def write_prepared_output!(output_dir, identity)
  raw_c = identity.fetch(:raw_c)
  generated_c = generated_source(raw_c, identity)
  receipt = prepared_receipt(identity, output_dir, generated_c)
  FileUtils.mkdir_p(File.dirname(output_dir))
  stage = Dir.mktmpdir('.nextstep-runtime-version-', File.dirname(output_dir))
  File.binwrite(File.join(stage, 'libc_vers.c'), generated_c)
  File.write(File.join(stage, 'prepared-receipt.json'), JSON.pretty_generate(receipt) + "\n")
  File.write(File.join(stage, '.nextstep-runtime-version-owner'), PREPARED_MARKER)
  backup = nil
  if File.exist?(output_dir)
    backup = "#{output_dir}.old-#{Process.pid}"
    fail_check("version output backup already exists: #{backup}") if File.exist?(backup)
    File.rename(output_dir, backup)
  end
  begin
    File.rename(stage, output_dir)
    stage = nil
    FileUtils.rm_rf(backup) if backup
  rescue StandardError
    File.rename(backup, output_dir) if backup && File.exist?(backup) && !File.exist?(output_dir)
    raise
  end
ensure
  FileUtils.remove_entry(stage) if stage && File.directory?(stage)
end

def finalize_output!(output_dir, build_root, object_path)
  output = validate_output_dir!(output_dir, build_root, [])
  marker = File.join(output, '.nextstep-runtime-version-owner')
  fail_check("version output is not owned by this helper: #{output}") unless
    File.file?(marker) && File.binread(marker) == PREPARED_MARKER
  prepared_path = File.join(output, 'prepared-receipt.json')
  source_path = File.join(output, 'libc_vers.c')
  fail_check("missing prepared version receipt: #{prepared_path}") unless File.file?(prepared_path)
  fail_check("missing generated libc_vers.c: #{source_path}") unless File.file?(source_path)
  prepared = JSON.parse(File.read(prepared_path))
  fail_check('invalid prepared runtime version receipt') unless prepared['format'] == FORMAT
  fail_check('generated libc_vers.c differs from its preparation receipt') unless
    sha256_file(source_path) == prepared.fetch('generated_source_sha256')
  root = File.realpath(absolute_path!(build_root, 'build root'))
  object = File.realpath(absolute_path!(object_path, 'version object'))
  fail_check("compiled version object is missing: #{object}") unless File.file?(object)
  fail_check("compiled version object is outside the owned build root: #{object}") unless
    within?(object, root)
  final_receipt = prepared.merge(
    'format' => RECEIPT_FORMAT,
    'object_path' => object,
    'object_sha256' => sha256_file(object),
    'object_size_bytes' => File.size(object)
  )
  temp = File.join(output, ".receipt-#{Process.pid}.tmp")
  File.write(temp, JSON.pretty_generate(final_receipt) + "\n")
  File.rename(temp, File.join(output, 'receipt.json'))
  final_receipt
rescue JSON::ParserError => error
  fail_check("invalid prepared runtime version receipt JSON: #{error.message}")
ensure
  FileUtils.rm_f(temp) if defined?(temp) && temp
end

options = {}
begin
  OptionParser.new do |parser|
    parser.banner = 'Usage: prepare-libc-runtime-version.rb --mode MODE --source-root DIR --receipt-dir DIR --clang PATH --script-sha256 SHA --overlay-git-hash HASH [mode options]'
    parser.on('--mode MODE') { |value| options[:mode] = value }
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--receipt-dir DIR') { |value| options[:receipt_dir] = value }
    parser.on('--clang PATH') { |value| options[:clang] = value }
    parser.on('--script-sha256 SHA') { |value| options[:script_sha256] = value }
    parser.on('--overlay-git-hash HASH') { |value| options[:overlay_git_hash] = value }
    parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--object PATH') { |value| options[:object] = value }
  end.parse!
  fail_check('unexpected arguments') unless ARGV.empty?
  mode = options.fetch(:mode)
  fail_check("unsupported helper mode: #{mode}") unless %w[verify-only prepare finalize].include?(mode)
  if mode == 'finalize'
    %i[output_dir build_root object].each do |key|
      fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    result = finalize_output!(options.fetch(:output_dir), options.fetch(:build_root), options.fetch(:object))
    puts "Finalized original libc version object receipt: #{result.fetch('object_sha256')}"
  else
    %i[source_root receipt_dir clang script_sha256 overlay_git_hash].each do |key|
      fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    identity = validate_inputs!(options)
    if mode == 'verify-only'
      puts "Verified original version receipt: script_sha256=#{identity.fetch(:script_sha256)} llvm_git=#{identity.fetch(:llvm_git_hash)} overlay_git=#{identity.fetch(:overlay_git_hash)}"
    else
      %i[output_dir build_root].each do |key|
        fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
      end
      input_paths = [identity.fetch(:source_root), identity.fetch(:receipt_dir),
        identity.fetch(:clang_path), identity.fetch(:script_path)]
      output = validate_output_dir!(options.fetch(:output_dir), options.fetch(:build_root), input_paths)
      write_prepared_output!(output, identity)
      puts "Prepared original libc version source: #{File.join(output, 'libc_vers.c')}"
    end
  end
rescue StandardError => error
  warn "original libc version preparation failed: #{error.message}"
  exit 1
end
