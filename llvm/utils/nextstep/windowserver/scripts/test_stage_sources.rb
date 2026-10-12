#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

manifest_script = File.expand_path("manifest.rb", __dir__)
stage_script = File.expand_path("stage_sources.rb", __dir__)

def write(path, contents = "fixture\n")
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, contents)
end

def command(*args)
  stdout, stderr, status = Open3.capture3(*args)
  [stdout + stderr, status]
end

Dir.mktmpdir("nextstep-windowserver-stage-tests-") do |temporary_root|
  source_root = File.join(temporary_root, "source")
  libc_root = File.join(temporary_root, "libc")
  startup_root = File.join(libc_root, "next", "csu")
  allowed_root = temporary_root
  FileUtils.mkdir_p(allowed_root)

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
    ASRCS =
    HDRS = sample.h
    MISC = Makefile
  MAKE
  write(File.join(source_root, "sample/main.c"), "int main(void) { return 0; }\n")
  write(File.join(source_root, "sample/sample.h"), "#define SAMPLE 1\n")
  write(File.join(startup_root, "Makefile"))
  write(File.join(startup_root, "crt0.s"))
  write(File.join(startup_root, "init_shlibs.c"))
  write(File.join(startup_root, "pscrt0.o"))
  write(File.join(libc_root, "IND_LIST"), "_fixture_symbol\n")

  pinned_manifest = File.join(temporary_root, "pinned.json")
  source_adapters = File.join(temporary_root, "source-adapters.json")
  sample_header = File.join(source_root, "sample/sample.h")
  File.write(source_adapters, JSON.pretty_generate(
    "sample/sample.h" => {
      "id" => "fixture-header-adapter",
      "input_sha256" => Digest::SHA256.file(sample_header).hexdigest,
      "replacements" => [
        { "before" => "#define SAMPLE 1\n",
          "after" => "#define SAMPLE 2\n" }
      ]
    }
  ) + "\n")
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
    "--source-adapters", source_adapters,
    "--stage", "DEVELOP",
    "--allowed-output-root", allowed_root
  ]
  staged_destination = File.join(allowed_root, "valid-output")
  stdout, status = command(*arguments, "--destination", staged_destination)
  abort "valid fixture staging failed: #{stdout}" unless status.success?
  stage_status = JSON.parse(File.read(File.join(staged_destination, "stage-status.json")))
  abort "staging status mislabels inputs as compiled" if stage_status.key?("compiled_c_sources") ||
    stage_status.key?("compiled_assembly_sources")
  abort "staged source inventory is incomplete" unless
    stage_status.fetch("staged_c_sources") == ["sample/main.c"]
  abort "declared header source adapter was not applied" unless
    File.read(File.join(staged_destination, "sample/sample.h")) == "#define SAMPLE 2\n"
  abort "staging receipt omitted the header adapter" unless
    stage_status.fetch("output_only_source_adapters").map { |item| item.fetch("source") } ==
    ["sample/sample.h"]
  psvm_status = stage_status.fetch("psvm")
  abort "PS.VM status does not reflect the available guest runner" unless
    psvm_status.fetch("guest_runner") == "available"
  abort "PS.VM status claims acceptance without an accepted generated image" unless
    psvm_status.fetch("accepted") == false &&
    psvm_status.fetch("status") == "not-accepted-guest-runner-available"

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
end

puts "staging safety tests pass: verified copy, source overlap, symlink destination, and modified input rejected"
