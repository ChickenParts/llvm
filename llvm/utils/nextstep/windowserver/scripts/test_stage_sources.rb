#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require "tmpdir"

options = {}
OptionParser.new do |parser|
  parser.on("--source-dir PATH") { |value| options[:source_dir] = value }
  parser.on("--cmake PATH") { |value| options[:cmake] = value }
end.parse!

manifest_script = File.expand_path("manifest.rb", __dir__)
stage_script = File.expand_path("stage_sources.rb", __dir__)

def write(path, contents = "fixture\n")
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, contents)
end

def command(*args)
  output, status = Open3.capture2e(*args)
  [output, status]
end

Dir.mktmpdir("nextstep-windowserver-stage-tests-") do |temporary_root|
  source_root = File.join(temporary_root, "source")
  libc_root = File.join(temporary_root, "libc")
  startup_root = File.join(libc_root, "next", "csu")
  allowed_root = temporary_root

  write(File.join(source_root, "GNUmakefile"))
  write(File.join(source_root, "Makefile"))
  write(File.join(source_root, "makefile.common"))
  write(File.join(source_root, "make-config"), <<~MAKE)
    STAGE = DEVELOP
    ISP = mc68020
    OS = mach
    OBJTAG=$(ISP)
    CFLAGS_DEVELOP = -g -m68881
    CFLAGS_EXPORT = -O -g -m68881
    CPP=/lib/cpp
    PACKAGES = sample
  MAKE
  write(File.join(source_root, "config/make-config-mc68020"))
  write(File.join(source_root, "config/Makefile"))
  write(File.join(source_root, "product/Makefile"), <<~MAKE)
    ROOT = ..
    LIBRARY = product
    SRCS =
    INIT_FILES =
  MAKE
  write(File.join(source_root, "product/makevm.ps"))
  write(File.join(source_root, "include/package_specs.h"))
  write(File.join(source_root, "include/copyright.h"))
  write(File.join(source_root, "sample/Makefile"), <<~MAKE)
    ROOT = ..
    LIBRARY = sample
    SRCS = main.c
    ASRCS = code.s
    HDRS = sample.h
    MISC = Makefile
  MAKE
  sources = {
    "sample/main.c" => "int main(void) { return 0; }\n",
    "sample/sample.h" => "#define SAMPLE 1\n",
    "sample/code.s" => "jra done\ndone:\n\trts\n"
  }
  sources.each { |relative, bytes| write(File.join(source_root, relative), bytes) }
  write(File.join(startup_root, "Makefile"))
  write(File.join(startup_root, "crt0.s"))
  write(File.join(startup_root, "init_shlibs.c"))
  write(File.join(startup_root, "pscrt0.o"))
  write(File.join(libc_root, "IND_LIST"), "_fixture_symbol\n")

  pinned_manifest = File.join(temporary_root, "pinned.json")
  stdout, status = command(RbConfig.ruby, manifest_script,
                           "--source-root", source_root,
                           "--startup-root", startup_root,
                           "--write", pinned_manifest)
  abort "fixture manifest generation failed: #{stdout}" unless status.success?

  arguments = [
    RbConfig.ruby, stage_script,
    "--source-root", source_root,
    "--startup-root", startup_root,
    "--manifest", pinned_manifest,
    "--pinned-manifest", pinned_manifest,
    "--stage", "DEVELOP",
    "--allowed-output-root", allowed_root
  ]
  staged_destination = File.join(allowed_root, "valid-output")
  FileUtils.mkdir_p(File.join(staged_destination, "sample"))
  File.binwrite(File.join(staged_destination, "sample/code.S"), "stale translated bytes\n")
  File.binwrite(File.join(staged_destination, "sample/code.S.translation.json"), "stale receipt\n")
  stdout, status = command(*arguments, "--destination", staged_destination)
  abort "byte-preserving staging without adapters failed: #{stdout}" unless status.success?

  stage_status = JSON.parse(File.binread(File.join(staged_destination, "stage-status.json")))
  abort "staging status mislabels inputs as compiled" if stage_status.key?("compiled_c_sources") ||
    stage_status.key?("compiled_assembly_sources")
  abort "staged C source list differs" unless stage_status.fetch("staged_c_sources") == ["sample/main.c"]
  abort "staged assembly source list differs" unless stage_status.fetch("staged_assembly_sources") == ["sample/code.s"]
  abort "staging receipt still advertises source adapters" if
    stage_status.key?("output_only_source_adapters") || stage_status.key?("assembly_translations")
  original_input_records = stage_status.fetch("staged_original_inputs").to_h do |record|
    [record.fetch("source_relative"), record]
  end

  sources.each do |relative, original_bytes|
    staged_relative = relative
    staged_bytes = File.binread(File.join(staged_destination, staged_relative))
    abort "staged source differs from original bytes: #{relative}" unless staged_bytes == original_bytes.b
    expected_hash = Digest::SHA256.hexdigest(original_bytes)
    abort "staged source differs from manifest input hash: #{relative}" unless
      JSON.parse(File.binread(pinned_manifest)).fetch("tracked_inputs").fetch(relative) == expected_hash
    record = original_input_records.fetch(relative)
    abort "source receipt hash differs from original: #{relative}" unless record.fetch("sha256") == expected_hash
    abort "source receipt names the wrong staged path: #{relative}" unless
      record.fetch("staged_relative") == relative
  end
  abort "assembly translator output was created" if
    File.exist?(File.join(staged_destination, "sample/code.S")) ||
    File.exist?(File.join(staged_destination, "sample/code.S.translation.json"))

  psvm_status = stage_status.fetch("psvm")
  abort "PS.VM status does not reflect the available guest runner" unless
    psvm_status.fetch("guest_runner") == "available"
  abort "PS.VM status claims acceptance without an accepted generated image" unless
    psvm_status.fetch("accepted") == false &&
    psvm_status.fetch("status") == "not-accepted-guest-runner-available"

  patch_path = File.join(temporary_root, "nonempty-source-patches.json")
  File.write(patch_path, JSON.generate(
    "sample/sample.h" => { "replacements" => [{ "before" => "SAMPLE 1", "after" => "SAMPLE 2" }] }
  ))
  patched_destination = File.join(allowed_root, "patched-output")
  stdout, status = command(*arguments, "--source-adapters", patch_path,
                           "--destination", patched_destination)
  abort "removed --source-adapters option was accepted" if status.success?
  abort "removed --source-adapters failed for wrong reason: #{stdout}" unless
    stdout.include?("--source-adapters")
  abort "removed --source-adapters created staged output" if File.exist?(patched_destination)

  overlap_destination = File.join(source_root, "staged-inside-source")
  stdout, status = command(*arguments, "--destination", overlap_destination)
  abort "source-contained destination was accepted" if status.success?
  abort "source-contained destination failed for wrong reason: #{stdout}" unless
    stdout.include?("destination overlaps original source tree")
  abort "source-contained destination was created" if File.exist?(overlap_destination)

  symlink_destination = File.join(allowed_root, "source-link")
  File.symlink(source_root, symlink_destination)
  stdout, status = command(*arguments, "--destination", File.join(symlink_destination, "output"))
  abort "symlink destination was accepted" if status.success?
  abort "symlink destination failed for wrong reason: #{stdout}" unless
    stdout.include?("destination traverses a symlink")
  abort "symlink destination output was created" if File.exist?(File.join(source_root, "output"))

  File.write(File.join(source_root, "sample/main.c"), "int main(void) { return 1; }\n")
  modified_destination = File.join(allowed_root, "modified-output")
  stdout, status = command(*arguments, "--destination", modified_destination)
  abort "modified source hash was accepted" if status.success?
  abort "modified source failed for wrong reason: #{stdout}" unless
    stdout.include?("source manifest revalidation failed")
  abort "modified source created staging output" if File.exist?(modified_destination)

  if options[:cmake]
    source_dir = options.fetch(:source_dir)
    %w[NEXT_STARTUP_DIAGNOSTICS NEXT_EVENT_ABI_DIAGNOSTICS
       NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS].each do |option|
      build_dir = File.join(allowed_root, "stale-#{option.downcase}")
      stdout, status = command(options.fetch(:cmake), "-S", source_dir, "-B", build_dir,
                               "-G", "Ninja", "-D#{option}=ON")
      abort "removed cached option #{option} configured successfully" if status.success?
      abort "removed cached option #{option} failed for wrong reason: #{stdout}" unless
        stdout.include?("#{option} is removed")
      abort "removed cached option #{option} created a build graph" if File.exist?(File.join(build_dir, "build.ninja"))
    end
    build_dir = File.join(allowed_root, "unknown-repair")
    stdout, status = command(options.fetch(:cmake), "-S", source_dir, "-B", build_dir,
                             "-G", "Ninja", "-DNEXT_ENABLE_APPROVED_MOUSE_REPAIR=ON")
    abort "unknown source repair option configured successfully" if status.success?
    abort "unknown source repair option failed for wrong reason: #{stdout}" unless
      stdout.include?("Unknown WindowServer source repair option")
    abort "unknown source repair option created a build graph" if File.exist?(File.join(build_dir, "build.ninja"))
    build_dir = File.join(allowed_root, "stale-source-adapters")
    stdout, status = command(options.fetch(:cmake), "-S", source_dir, "-B", build_dir,
                             "-G", "Ninja", "-DNEXT_SOURCE_ADAPTERS=#{patch_path}")
    abort "removed NEXT_SOURCE_ADAPTERS cache configured successfully" if status.success?
    abort "removed NEXT_SOURCE_ADAPTERS cache failed for wrong reason: #{stdout}" unless
      stdout.include?("NEXT_SOURCE_ADAPTERS is removed")
    abort "removed NEXT_SOURCE_ADAPTERS cache created a build graph" if File.exist?(File.join(build_dir, "build.ninja"))
  end
end

puts "source staging tests pass: exact C/header/assembly bytes, changed input rejection, and source transformation options fail closed"
