#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require "tmpdir"

options = { host_cc: ENV.fetch("CC", "cc") }
OptionParser.new do |parser|
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
  parser.on("--compat-source PATH") { |value| options[:compat_source] = value }
  parser.on("--sdk-root PATH") { |value| options[:sdk_root] = value }
  parser.on("--clang PATH") { |value| options[:clang] = value }
  parser.on("--sysroot PATH") { |value| options[:sysroot] = value }
  parser.on("--startup-object PATH") { |value| options[:startup_object] = value }
  parser.on("--objdump PATH") { |value| options[:objdump] = value }
  parser.on("--host-cc PATH") { |value| options[:host_cc] = value }
end.parse!

def run(*command)
  output, status = Open3.capture2e(*command)
  abort "command failed (#{status.exitstatus}): #{command.join(" ")}\n#{output}" unless status.success?
  output
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

startup_root = File.realpath(options.fetch(:startup_root))
manifest_path = File.realpath(options.fetch(:manifest))
pinned_manifest_path = File.realpath(options.fetch(:pinned_manifest))
manifest = JSON.parse(File.read(manifest_path))
compat_source = File.realpath(options.fetch(:compat_source))
startup_source = File.join(startup_root, "crt0.s")
startup_hash = manifest.dig("startup_source_manifest", "files", "crt0.s")
abort "fixture manifest does not pin crt0.s" unless startup_hash
abort "pinned startup source changed before the adapter test" unless sha256(startup_source) == startup_hash
original_startup_bytes = File.binread(startup_source)
original_compat_bytes = File.binread(compat_source)
script = File.expand_path("prepare_compat_startup.rb", __dir__)
startup_object = File.realpath(options.fetch(:startup_object))
objdump = File.realpath(options.fetch(:objdump))

Dir.mktmpdir("nextstep-legacy-mach-compat-test-") do |directory|
  output_root = File.join(directory, "adapted")
  output = File.join(output_root, "crt0.S")
  report = File.join(output_root, "crt0.S.receipt.json")
  run(RbConfig.ruby, script,
      "--startup-root", startup_root,
      "--manifest", manifest_path,
      "--pinned-manifest", pinned_manifest_path,
      "--clang", options.fetch(:clang),
      "--sysroot", options.fetch(:sysroot),
      "--output", output,
      "--report", report,
      "--allow-drop-stabs",
      "--allowed-output-root", directory)

  adapted = File.binread(output)
  hook = "\tbsr.l _compat_init"
  abort "startup adapter must insert exactly one compatibility initializer" unless
    adapted.scan(hook).length == 1
  lines = adapted.lines
  indirect_calls = lines.each_index.select do |index|
    lines[index].match?(/\A[ \t]*jsr \(%a0\)\s*\z/)
  end
  hook_offset = lines.index { |line| line.include?(hook) }
  cthread_offset = lines.index { |line| line.match?(/\A[ \t]*tst\.l __cthread_init_routine\s*\z/) }
  main_offset = lines.index { |line| line.match?(/\A[ \t]*bsr\.l _main\s*\z/) }
  abort "compatibility initializer is not immediately after the Mach init callback" unless
    indirect_calls.length == 2 && hook_offset == indirect_calls.first + 1
  abort "compatibility initializer must precede cthread initialization and main" unless
    cthread_offset && main_offset && hook_offset < cthread_offset && hook_offset < main_offset

  receipt = JSON.parse(File.read(report))
  abort "startup receipt lost source identity" unless
    receipt.dig("source", "path") == startup_source &&
    receipt.dig("source", "sha256") == startup_hash
  abort "startup receipt lost adapted output identity" unless
    receipt.dig("output", "path") == output &&
    receipt.dig("output", "sha256") == sha256(output)
  abort "startup receipt does not record the exact hook location" unless
    receipt.dig("adaptation", "anchor_count") == 1 &&
    receipt.dig("adaptation", "inserted_line") == adapted.lines.index { |line| line.include?(hook) } + 1
  abort "startup receipt does not record all explicitly omitted STABS records" unless
    receipt.dig("adaptation", "dropped_debug_records").length == 7 &&
    receipt.dig("adaptation", "syntax_adapter_counts", "stabs_dropped") == 7 &&
    receipt.dig("adaptation", "debug_limit").include?("no equivalent DWARF")
  preprocessor = receipt.fetch("preprocessor")
  expected_clang = File.realpath(options.fetch(:clang))
  expected_sysroot = File.realpath(options.fetch(:sysroot))
  abort "startup receipt does not pin the configured preprocessor" unless
    File.realpath(preprocessor.fetch("path")) == expected_clang &&
    preprocessor.fetch("sha256") == sha256(expected_clang) &&
    preprocessor.fetch("command").include?("--target=m68k-next-nextstep") &&
    preprocessor.fetch("command").include?("--sysroot=#{expected_sysroot}") &&
    preprocessor.fetch("command").include?("-E") &&
    preprocessor.fetch("command").include?("-P")
  abort "startup receipt lost the reviewed null-callback behavior" unless
    receipt.dig("adaptation", "null_callback_behavior") ==
      "branch around mach callback and compatibility initializer together"
  translator_path = File.realpath(File.expand_path("translate_asm.rb", __dir__))
  abort "startup receipt does not pin the assembly translator" unless
    File.realpath(receipt.dig("translator", "path")) == translator_path &&
    receipt.dig("translator", "sha256") == sha256(translator_path)
  abort "startup receipt lost the original long-branch call sites" unless
    receipt.dig("adaptation", "long_branch_targets") == {
      "__init_shlibs" => 1, "_compat_init" => 1, "_main" => 1, "_exit" => 1
    }

  bad_root = File.join(directory, "tampered-startup")
  FileUtils.mkdir_p(bad_root)
  tampered_source = File.join(bad_root, "crt0.s")
  File.binwrite(tampered_source, original_startup_bytes + "\n| unpinned test mutation\n")
  bad_manifest = File.join(directory, "tampered-manifest.json")
  altered_manifest = Marshal.load(Marshal.dump(manifest))
  altered_manifest["startup_source_manifest"]["root"] = bad_root
  File.write(bad_manifest, JSON.pretty_generate(altered_manifest) + "\n")
  rejected_output = File.join(directory, "must-not-exist.S")
  rejected_report = File.join(directory, "must-not-exist.json")
  _output, status = Open3.capture2e(
    RbConfig.ruby, script,
    "--startup-root", bad_root,
    "--manifest", bad_manifest,
    "--pinned-manifest", pinned_manifest_path,
    "--clang", options.fetch(:clang),
    "--sysroot", options.fetch(:sysroot),
    "--output", rejected_output,
    "--report", rejected_report,
    "--allow-drop-stabs",
    "--allowed-output-root", directory
  )
  abort "startup adapter accepted changed pinned source bytes" if status.success?
  abort "startup adapter left partial output after rejecting changed input" if
    File.exist?(rejected_output) || File.exist?(rejected_report)
end

abort "startup adapter modified its read-only source" unless File.binread(startup_source) == original_startup_bytes
abort "compatibility test modified the original compat.c" unless File.binread(compat_source) == original_compat_bytes

startup_symbols = run(objdump, "--macho", "--syms", startup_object)
unless startup_symbols.lines.any? { |line| line.match?(/\sl\s+F __TEXT,__text eprol\s*\z/) }
  abort "adapted startup object did not preserve the original local eprol text symbol (-X behavior)"
end
unless startup_symbols.lines.any? { |line| line.match?(/\bg\s+F __TEXT,__text __init_shlibs\s*\z/) } &&
       startup_symbols.lines.any? { |line| line.match?(/\*UND\* _compat_init\s*\z/) }
  abort "adapted startup object lost original init_shlibs or the compatibility call reference"
end

Dir.mktmpdir("nextstep-legacy-mach-compat-semantics-") do |directory|
  sdk_root = File.realpath(options.fetch(:sdk_root))
  port_header = File.read(File.join(sdk_root, "usr/include/mach/port.h"))
  type_header = File.read(File.join(sdk_root, "usr/include/mach/mach_types.h"))
  return_header = File.read(File.join(sdk_root, "usr/include/mach/kern_return.h"))
  m68k_return_header = File.read(File.join(sdk_root, "usr/include/mach/m68k/kern_return.h"))
  unless port_header.match?(/^typedef\s+int\s+port_name_t;/) &&
         port_header.match?(/^typedef\s+port_name_t\s+port_set_name_t;/) &&
         type_header.match?(/^typedef\s+port_t\s+task_t;/) &&
         m68k_return_header.match?(/^typedef\s+int\s+kern_return_t;/) &&
         return_header.match?(/^#define\s+KERN_SUCCESS\s+0\s*$/) &&
         return_header.match?(/^#define\s+KERN_NOT_IN_SET\s+12\s*$/)
    abort "SDK Mach port or return-code declarations differ from the audited NeXTSTEP 3.1 ABI"
  end
  include_dir = File.join(directory, "include")
  FileUtils.mkdir_p(include_dir)
  File.write(File.join(include_dir, "mach.h"), <<~HEADER)
    typedef int port_name_t;
    typedef port_name_t port_set_name_t;
    typedef port_set_name_t port_t;
    typedef port_t task_t;
    typedef int kern_return_t;
    #define PORT_NULL ((port_name_t) 0)
    #define KERN_SUCCESS 0
    #define KERN_INVALID_ARGUMENT 4
    #define KERN_NOT_IN_SET 12
    extern task_t task_self_;
    #define task_self() task_self_
    kern_return_t port_set_allocate(task_t, port_set_name_t *);
    kern_return_t port_set_add(task_t, port_set_name_t, port_name_t);
    kern_return_t port_set_remove(task_t, port_name_t);
  HEADER

  fixture = File.expand_path("test_legacy_mach_compat_semantics.c", __dir__)
  state_source = File.expand_path("../adapters/legacy_mach_port_state.c", __dir__)
  executable = File.join(directory, "compat-semantics")
  run(options.fetch(:host_cc), "-std=gnu89", "-Wall", "-Werror",
      "-I", include_dir, compat_source, state_source, fixture, "-o", executable)
  run(executable)
end

puts "legacy Mach compatibility source, startup adapter, and behavior checks passed"
