#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "fileutils"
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
    INIT_FILES =
  MAKE
  write(File.join(source_root, "product/makevm.ps"))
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

  stdout, stderr, status = invoke(manifest_script, source_root, startup_root, "--verify", expected)
  abort "unchanged fixture did not verify: #{stdout}#{stderr}" unless status.success?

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
end

puts "manifest negative tests pass: omission, missing unit, and source-root escape rejected"
