#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "fileutils"
require "digest"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

manifest_script = File.expand_path("manifest.rb", __dir__)

def write(path, contents = "fixture\n")
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, contents)
end

def invoke(script, source_root, startup_root, *extra)
  Open3.capture3(RbConfig.ruby, script,
                 "--source-root", source_root,
                 "--startup-root", startup_root, *extra)
end

Dir.mktmpdir("nextstep-windowserver-manifest-") do |temporary_root|
  source_root = File.join(temporary_root, "source")
  libc_root = File.join(temporary_root, "libc")
  startup_root = File.join(libc_root, "next", "csu")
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
    INIT_FILES = $(SOURCES)/declared.ps
  MAKE
  template = <<~PS
    (registernames.ps) run
    (/SOURCES/alw.ps)Run
    (/INIT/internalfont.ps) Run
    (%font%) (/SOURCES/nextfindfont.ps)Run
    % (/SOURCES/commented.ps) Run
    % (/INIT/commented.ps)Run
  PS
  write(File.join(source_root, "product/makevm.ps"), template)
  write(File.join(source_root, "product/declared.ps"))
  write(File.join(source_root, "product/registernames.ps"))
  write(File.join(source_root, "product/alw.ps"))
  write(File.join(source_root, "product/nextfindfont.ps"))
  write(File.join(source_root, "init/internalfont.ps"))
  write(File.join(source_root, "include/package_specs.h"))
  write(File.join(source_root, "include/copyright.h"))
  write(File.join(source_root, "sample/Makefile"), <<~MAKE)
    ROOT = ..
    LIBRARY = sample
    SRCS = main.c helper.c
    ASRCS =
    HDRS =
    MISC = Makefile
  MAKE
  write(File.join(source_root, "sample/main.c"), "int main(void) { return 0; }\n")
  write(File.join(source_root, "sample/helper.c"), "int helper(void) { return 1; }\n")
  write(File.join(startup_root, "Makefile"))
  write(File.join(startup_root, "crt0.s"))
  write(File.join(startup_root, "init_shlibs.c"))
  write(File.join(startup_root, "pscrt0.o"))
  write(File.join(libc_root, "IND_LIST"), "_fixture_symbol\n")

  expected = File.join(temporary_root, "expected.json")
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--write", expected)
  abort "fixture manifest generation failed: #{stdout}#{stderr}" unless status.success?
  expected_data = JSON.parse(File.read(expected))
  abort "fixture did not capture both original source units" unless
    expected_data.dig("packages", 0, "sources", "DEVELOP") == %w[main.c helper.c]
  expected_template_inputs = %w[
    product/registernames.ps
    product/alw.ps
    init/internalfont.ps
    product/nextfindfont.ps
  ]
  actual_template_inputs = expected_data.dig("psvm", "template_inputs") || []
  abort "active PostScript template references were not extracted exactly: #{actual_template_inputs.inspect}" unless
    actual_template_inputs == expected_template_inputs
  psvm_inputs = expected_data.dig("psvm", "inputs")
  abort "manifest dropped declared or active PS.VM inputs" unless
    (expected_template_inputs + %w[product/declared.ps]).all? { |path| psvm_inputs.include?(path) }
  abort "commented PostScript references were included as PS.VM inputs" if
    psvm_inputs.any? { |path| path.end_with?("commented.ps") }
  expected_template_inputs.each do |relative|
    expected_hash = Digest::SHA256.file(File.join(source_root, relative)).hexdigest
    unless expected_data.dig("tracked_inputs", relative) == expected_hash
      abort "active template input hash was omitted or incorrect: #{relative}"
    end
  end

  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "unchanged fixture did not verify: #{stdout}#{stderr}" unless status.success?

  active_alw = File.join(source_root, "product/alw.ps")
  active_alw_bytes = File.binread(active_alw)
  FileUtils.rm(active_alw)
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "missing active template input was accepted" if status.success?
  abort "missing template input failed for the wrong reason: #{stdout}#{stderr}" unless
    "#{stdout}#{stderr}".include?("missing package manifest input(s): product/alw.ps")
  File.binwrite(active_alw, active_alw_bytes)

  File.binwrite(active_alw, active_alw_bytes + "changed\n")
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "changed active template input hash was accepted" if status.success?
  abort "template hash mismatch failed for the wrong reason: #{stdout}#{stderr}" unless
    "#{stdout}#{stderr}".include?("source manifest mismatch: product/alw.ps")
  File.binwrite(active_alw, active_alw_bytes)

  makefile = File.join(source_root, "sample/Makefile")
  File.write(makefile, File.read(makefile).sub("main.c helper.c", "main.c"))
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "manifest omission was accepted" if status.success?
  abort "manifest omission failed for the wrong reason: #{stdout}#{stderr}" unless
    "#{stdout}#{stderr}".include?("source manifest mismatch")

  File.write(makefile, File.read(makefile).sub("SRCS = main.c\n", "SRCS = main.c helper.c\n"))
  FileUtils.rm(File.join(source_root, "sample/helper.c"))
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "missing declared source was accepted" if status.success?
  abort "missing source failed for the wrong reason: #{stdout}#{stderr}" unless
    "#{stdout}#{stderr}".include?("missing package manifest input(s): sample/helper.c")

  File.write(makefile, File.read(makefile).sub("SRCS = main.c helper.c", "SRCS = ../../outside.c"))
  write(File.join(temporary_root, "outside.c"))
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "manifest path escape was accepted" if status.success?
  abort "path escape failed for the wrong reason: #{stdout}#{stderr}" unless
    "#{stdout}#{stderr}".include?("escapes NEXT_SOURCE_ROOT")

  # Restore the package fixture so the following checks isolate template
  # reference validation rather than the earlier Makefile path failure.
  File.write(makefile, <<~MAKE)
    ROOT = ..
    LIBRARY = sample
    SRCS = main.c helper.c
    ASRCS =
    HDRS =
    MISC = Makefile
  MAKE
  write(File.join(source_root, "sample/helper.c"), "int helper(void) { return 1; }\n")

  template_path = File.join(source_root, "product/makevm.ps")
  invalid_template_refs = {
    "unresolved" => "(/SOURCES/$(MISSING).ps) run\n",
    "escaping" => "(/SOURCES/../outside.ps) Run\n",
    "unsupported prefix" => "(/OTHER/file.ps) run\n",
    "computed operand" => "current-input run\n"
  }
  invalid_template_refs.each do |kind, reference|
    File.write(template_path, template + reference)
    stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--print")
    abort "#{kind} template reference was accepted" if status.success?
    unless "#{stdout}#{stderr}".match?(/unsupported, unresolved, or escaping PS\.VM template run input|unsupported or unresolved PS\.VM template run operand/)
      abort "#{kind} template reference failed for the wrong reason: #{stdout}#{stderr}"
    end
  end

  File.write(template_path, "run (/INIT/internalfont.ps)\n")
  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--print")
  abort "leading computed run operand was accepted" if status.success?
  unless "#{stdout}#{stderr}".include?("unsupported or unresolved PS.VM template run operand")
    abort "leading computed run operand failed for the wrong reason: #{stdout}#{stderr}"
  end
end

puts "manifest tests pass: active/commented template inputs, hashes, omissions, missing units, and escapes"
