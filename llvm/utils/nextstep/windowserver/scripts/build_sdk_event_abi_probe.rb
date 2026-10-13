#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"

options = {}
OptionParser.new do |parser|
  parser.banner = "Usage: build_sdk_event_abi_probe.rb --clang PATH --source PATH --sdk-include-root PATH --expected-header-sha256 SHA --output-dir PATH"
  parser.on("--clang PATH") { |value| options[:clang] = value }
  parser.on("--source PATH") { |value| options[:source] = value }
  parser.on("--sdk-include-root PATH") { |value| options[:sdk_include_root] = value }
  parser.on("--expected-header-sha256 SHA") do |value|
    options[:expected_header_sha256] = value
  end
  parser.on("--output-dir PATH") { |value| options[:output_dir] = value }
end.parse!

required = %i[clang source sdk_include_root expected_header_sha256 output_dir]
missing = required.reject { |name| options[name] }
abort "missing required option(s): #{missing.join(', ')}" unless missing.empty?

def run_checked(*command)
  stdout, stderr, status = Open3.capture3(*command)
  abort "command failed (#{status.exitstatus}): #{command.join(' ')}\n#{stdout}#{stderr}" unless
    status.success?
  [stdout, stderr]
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def within?(path, root)
  path == root || path.start_with?(root + File::SEPARATOR)
end

allowed_output_root = File.realpath("/mnt/build/llvm")
output_dir = File.expand_path(options.fetch(:output_dir))
unless within?(output_dir, allowed_output_root)
  abort "ABI probe outputs must stay under /mnt/build/llvm: #{output_dir}"
end

# Resolve the nearest existing ancestor before mkdir so an existing symlink
# cannot redirect even directory creation outside the permitted build root.
existing_ancestor = output_dir
until File.exist?(existing_ancestor) || File.symlink?(existing_ancestor)
  parent = File.dirname(existing_ancestor)
  abort "cannot resolve ABI probe output directory: #{output_dir}" if parent == existing_ancestor
  existing_ancestor = parent
end
unless within?(File.realpath(existing_ancestor), allowed_output_root)
  abort "ABI probe output path resolves outside /mnt/build/llvm: #{output_dir}"
end

FileUtils.mkdir_p(output_dir)
output_dir = File.realpath(output_dir)
unless within?(output_dir, allowed_output_root)
  abort "ABI probe output path resolves outside /mnt/build/llvm: #{output_dir}"
end

object = File.join(output_dir, "sdk-event-abi-probe.o")
depfile = File.join(output_dir, "sdk-event-abi-probe.d")
include_trace = File.join(output_dir, "sdk-event-abi-include-trace.log")
receipt = File.join(output_dir, "sdk-event-abi-receipt.json")
published_paths = [object, depfile, include_trace, receipt]
temporary_paths = published_paths.map { |path| "#{path}.tmp-#{Process.pid}" }
temporary_object, temporary_depfile, temporary_trace, temporary_receipt = temporary_paths
FileUtils.rm_f(published_paths + temporary_paths)
published = false

begin
  expected_header_sha256 = options.fetch(:expected_header_sha256)
  unless expected_header_sha256.match?(/\A[0-9a-f]{64}\z/)
    abort "invalid expected event header SHA-256"
  end

  clang = File.realpath(options.fetch(:clang))
  source = File.realpath(options.fetch(:source))
  sdk_include_root = File.realpath(options.fetch(:sdk_include_root))
  sdk_bsd_include = File.realpath(File.join(sdk_include_root, "bsd"))
  header = File.realpath(File.join(sdk_include_root, "bsd/dev/m68k/evio.h"))
  header_sha256 = sha256(header)
  unless header_sha256 == expected_header_sha256
    abort "SDK event header SHA-256 mismatch: expected #{expected_header_sha256}, got #{header_sha256}"
  end
  source_sha256 = sha256(source)
  compiler_sha256 = sha256(clang)

  resource_dir_output, = run_checked(clang, "-print-resource-dir")
  resource_dir = File.realpath(resource_dir_output.strip)
  resource_include = File.realpath(File.join(resource_dir, "include"))
  unless File.file?(File.join(resource_include, "stddef.h"))
    abort "Clang resource stddef.h is missing from #{resource_include}"
  end

  version, = run_checked(
    clang, "-target", "m68k-next-nextstep", "-mcpu=M68020", "-m68881", "--version")
  target_triple, = run_checked(
    clang, "-target", "m68k-next-nextstep", "-print-target-triple")
  target_triple = target_triple.strip
  unless target_triple == "m68k-next-nextstep"
    abort "unexpected compiler target triple: #{target_triple.inspect}"
  end

  compiler_arguments = [
    "-nostdinc",
    "-target", "m68k-next-nextstep",
    "-mcpu=M68020",
    "-m68881",
    "-std=c89",
    "-isystem", resource_include,
    "-isystem", sdk_bsd_include,
    "-isystem", sdk_include_root,
    "-H",
    "-MD", "-MF", temporary_depfile,
    "-MT", object,
    "-c", source,
    "-o", temporary_object
  ]
  stdout, trace, compile_status = Open3.capture3(clang, *compiler_arguments)
  File.binwrite(temporary_trace, trace)
  unless compile_status.success?
    abort "SDK event ABI compile failed:\n#{stdout}#{trace}"
  end

  included_paths = trace.each_line.filter_map do |line|
    match = line.match(/\A\.+\s+(.+?)\s*\z/)
    File.realpath(match[1]) if match && File.file?(match[1])
  end.uniq
  unless included_paths.include?(header)
    abort "compiler include trace omitted pinned event header #{header}"
  end
  sdk_ioctl_header = File.realpath(File.join(sdk_bsd_include, "sys/ioctl.h"))
  unless included_paths.include?(sdk_ioctl_header)
    abort "compiler include trace omitted SDK bsd/sys/ioctl.h"
  end

  included_paths.each do |path|
    next if within?(path, resource_include) || within?(path, sdk_include_root)
    abort "compiler include escaped Clang resource and SDK roots: #{path}"
  end
  if included_paths.any? { |path| within?(path, "/usr/include") }
    abort "host /usr/include leaked into the SDK event ABI compile"
  end

  unless sha256(header) == expected_header_sha256
    abort "SDK event header changed while the ABI probe was compiling"
  end
  unless sha256(source) == source_sha256 && sha256(clang) == compiler_sha256
    abort "SDK event ABI probe source or compiler changed while compiling"
  end
  unless File.file?(temporary_object) && File.size?(temporary_object)
    abort "SDK event ABI compiler produced no object file"
  end

  included_file_hashes = included_paths.map do |path|
    { "path" => path, "sha256" => sha256(path) }
  end
  receipt_data = {
    "format" => "nextstep-sdk-event-abi-probe-v1",
    "status" => "passed",
    "compiler" => {
      "configured_path" => options.fetch(:clang),
      "realpath" => clang,
      "sha256" => compiler_sha256,
      "version" => version.strip,
      "target_triple" => target_triple
    },
    "target" => {
      "triple" => "m68k-next-nextstep",
      "cpu" => "M68020",
      "fpu" => "68881",
      "language_standard" => "C89",
      "nostdinc" => true,
      "compiler_arguments" => compiler_arguments
    },
    "source" => {
      "path" => source,
      "sha256" => source_sha256
    },
    "sdk" => {
      "usr_include" => sdk_include_root,
      "bsd_include" => sdk_bsd_include,
      "event_header" => header,
      "event_header_sha256" => header_sha256
    },
    "clang_resource_include" => resource_include,
    "include_trace" => {
      "path" => include_trace,
      "sha256" => sha256(temporary_trace),
      "included_paths" => included_paths,
      "included_file_hashes" => included_file_hashes
    },
    "dependency_file" => {
      "path" => depfile,
      "sha256" => sha256(temporary_depfile)
    },
    "object" => {
      "path" => object,
      "sha256" => sha256(temporary_object)
    }
  }
  File.binwrite(temporary_receipt, JSON.pretty_generate(receipt_data) + "\n")

  File.rename(temporary_object, object)
  File.rename(temporary_depfile, depfile)
  File.rename(temporary_trace, include_trace)
  File.rename(temporary_receipt, receipt)
  published = true
  puts "SDK event ABI assertions compiled with pinned inputs: #{receipt}"
ensure
  FileUtils.rm_f(temporary_paths)
  FileUtils.rm_f(published_paths) unless published
end
