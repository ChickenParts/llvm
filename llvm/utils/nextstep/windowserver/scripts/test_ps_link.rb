#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "fileutils"
require "json"
require "optparse"
require "tmpdir"
require_relative "link_server"

options = {}
OptionParser.new do |parser|
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
  parser.on("--provenance PATH") { |value| options[:provenance] = value }
  parser.on("--expected-provenance-fingerprint SHA256") do |value|
    options[:expected_provenance_fingerprint] = value
  end
  parser.on("--stage-dir PATH") { |value| options[:stage_dir] = value }
  parser.on("--test-root PATH") { |value| options[:test_root] = value }
end.parse!

manifest = JSON.parse(File.read(options.fetch(:manifest)))
source_root = File.realpath(options.fetch(:source_root))
startup_root = File.realpath(options.fetch(:startup_root))
plan = NextstepWindowServerLink.parse_product_link_plan(
  source_root: source_root, manifest: manifest, stage: "DEVELOP"
)

expected_forced_symbols = %w[
  _PrintSOP _ConstRGBPattern _packageInitProcedure _remapY _wdProcs
  _IniWdDevImpl _ImIdent _ImStretch _mappedStmProcs libsys_s
]
abort "DEVELOP link forced-symbol list differs from the pinned recipe" unless
  plan.fetch("forced_symbols") == expected_forced_symbols

expected_aliases = [
  ["_LRenderInBounds", "_NXRenderInBounds"],
  ["_os_abort", "_abort"], ["_os_exit", "_exit"],
  ["_os_bzero", "_bzero"], ["_os_bcopy", "_bcopy"],
  ["_os_index", "_index"], ["_os_strcat", "_strcat"],
  ["_os_strcmp", "_strcmp"], ["_os_strcpy", "_strcpy"],
  ["_os_strncpy", "_strncpy"], ["_os_strlen", "_strlen"],
  ["_os_calloc", "_calloc"], ["_os_malloc", "_malloc"],
  ["_os_realloc", "_realloc"], ["_os_free", "_free"],
  ["_PSYield", "_ContextYield"], ["_FGEnterMonitor", "_DevNoOp"],
  ["_FGExitMonitor", "_DevNoOp"], ["_os_atan2", "_atan2"],
  ["_os_atof", "_atof"], ["_os_ceil", "_ceil"], ["_os_cos", "_cos"],
  ["_os_ecvt", "_ecvt"], ["_os_exp", "_exp"], ["_os_fcvt", "_fcvt"],
  ["_os_floor", "_floor"], ["_os_frexp", "_frexp"], ["_os_ldexp", "_ldexp"],
  ["_os_log", "_log"], ["_os_log10", "_log10"], ["_os_modf", "_modf"],
  ["_os_pow", "_pow"], ["_os_sin", "_sin"], ["_os_sqrt", "_sqrt"],
  ["_setjmp", "__setjmp"], ["_longjmp", "__longjmp"]
]
actual_aliases = plan.fetch("old_to_new_aliases").map do |pair|
  [pair.fetch("old"), pair.fetch("new")]
end
abort "old-to-new alias list or order differs from original product recipe" unless
  actual_aliases == expected_aliases

expected_archive_order = ["product"] + manifest.dig("configured_profile", "makefile_config", "PACKAGES")
abort "link archive order does not preserve product/Makefile order" unless
  plan.fetch("archive_order") == expected_archive_order
abort "link plan lost the original startup object recipe" unless
  plan.fetch("startup_switch") == "-lpscrt0.o"
abort "link plan lost the original system library recipe" unless
  plan.fetch("system_library_switches") == ["-u", "libsys_s", "-lsys_s"]
abort "link plan lost original link-edit segment flags" unless
  plan.fetch("segment_flags") == ["-seglinkedit", "-segprot", "__LINKEDIT", "rwx", "r"]

startup_object = File.join(startup_root, "pscrt0.o")
startup_hash = manifest.dig("startup_source_manifest", "files", "pscrt0.o")
abort "manifest does not pin the original startup object" unless startup_hash
NextstepWindowServerLink.require_hash!(startup_object, startup_hash, "original pscrt0.o")
provenance = JSON.parse(File.read(options.fetch(:provenance)))
startup_record = provenance.dig("startup_source", "pscrt0_object")
abort "provenance does not select the unmodified startup object" unless
  startup_record == { "path" => startup_object, "sha256" => startup_hash }
abort "provenance still carries adapter/compatibility receipts" if
  provenance.key?("output_only_adapters") || provenance.key?("legacy_mach_compatibility")
NextstepWindowServerLink.validate_pinned_receipts!(
  manifest_path: options.fetch(:manifest), provenance: provenance,
  expected_fingerprint: options.fetch(:expected_provenance_fingerprint)
)

command = NextstepWindowServerLink.build_link_command(
  linker: "/toolchain/bin/ld64.lld",
  output: "/build/DEVELOP-mc68020/PS.partial",
  map: "/build/link/PS.map",
  plan: plan,
  startup: startup_object,
  archives: expected_archive_order.map { |name| "/build/lib/libnextstep-windowserver-#{name}.a" },
  compiler_rt: "/toolchain/lib/compiler-rt.a",
  syslib: "/sdk/usr/lib/libsys_s.a"
)
unless command.each_cons(3).any? { |args| args == ["-arch", "m68k", "-static"] }
  abort "M68k NeXTSTEP executable link omitted LLD's required -static mode"
end
unless command.each_cons(2).any? { |args| args == ["-u", "libsys_s"] } &&
       command.include?("/sdk/usr/lib/libsys_s.a")
  abort "static mode dropped the original fixed-VM system-library input"
end
abort "PS link command must keep LLD's default undefined-symbol errors" if
  command.include?("-undefined")
segment_flags = plan.fetch("segment_flags")
unless command.each_cons(segment_flags.length).any? { |args| args == segment_flags }
  abort "LLD link command did not preserve the original recipe's segment flags"
end
abort "LLD alias arguments do not preserve the original old-to-new mapping" unless
  command.each_cons(3).any? { |args| args == ["-alias", "_NXRenderInBounds", "_LRenderInBounds"] } &&
  command.each_cons(3).any? { |args| args == ["-alias", "_ContextYield", "_PSYield"] }
startup_index = command.index(startup_object)
first_archive_index = command.index("/build/lib/libnextstep-windowserver-product.a")
segment_index = command.index("-seglinkedit")
runtime_index = command.index("/toolchain/lib/compiler-rt.a")
syslib_index = command.index("/sdk/usr/lib/libsys_s.a")
abort "link inputs do not preserve original startup/archive/system order" unless
  startup_index < first_archive_index && first_archive_index < segment_index &&
  segment_index < runtime_index && runtime_index < syslib_index
abort "link command contains a synthetic compatibility archive" if
  command.any? { |argument| argument.match?(/legacy-mach-compat|compat\.a/) }

unless plan.fetch("archive_order").length == 18
  abort "link plan no longer contains the original 18 package archives"
end

stage_dir = File.realpath(options.fetch(:stage_dir))
stage_status_path = File.join(stage_dir, "stage-status.json")
NextstepWindowServerLink.verify_stage_status!(
  stage_status_path, manifest, "DEVELOP", source_root: source_root, stage_dir: stage_dir
)

test_root = options.fetch(:test_root)
FileUtils.mkdir_p(test_root)
Dir.mktmpdir("stage-integrity-", test_root) do |temporary|
  altered_stage = File.join(temporary, "stage")
  FileUtils.mkdir_p(altered_stage)
  status = JSON.parse(File.read(stage_status_path))
  status.fetch("staged_original_inputs").each do |record|
    relative = record.fetch("staged_relative")
    target = File.join(altered_stage, relative)
    FileUtils.mkdir_p(File.dirname(target))
    FileUtils.cp(File.join(stage_dir, relative), target)
  end
  altered_status = File.join(altered_stage, "stage-status.json")
  File.write(altered_status, JSON.generate(status) + "\n")
  NextstepWindowServerLink.verify_stage_status!(
    altered_status, manifest, "DEVELOP", source_root: source_root, stage_dir: altered_stage
  )

  assembly_record = status.fetch("staged_original_inputs").find do |record|
    record.fetch("source_relative").end_with?(".s")
  end
  abort "stage-integrity fixture has no original assembly source" unless assembly_record
  File.binwrite(File.join(altered_stage, assembly_record.fetch("staged_relative")),
                "translated or rewritten assembly\n")
  begin
    NextstepWindowServerLink.verify_stage_status!(
      altered_status, manifest, "DEVELOP", source_root: source_root, stage_dir: altered_stage
    )
    abort "link preflight accepted changed staged assembly bytes"
  rescue NextstepWindowServerLink::LinkError => error
    raise unless error.message.include?("staged source bytes differ from manifest")
  end
end

begin
  NextstepWindowServerLink.parse_product_link_plan(
    source_root: source_root, manifest: manifest, stage: "EXPORT"
  )
  abort "PS link planner accepted the non-DEVELOP profile"
rescue NextstepWindowServerLink::LinkError => error
  raise unless error.message.include?("only supports the original DEVELOP link")
end

puts "PS link tests pass: original startup/archive order, exact source stage hashes, no compatibility archive, and pinned recipe"
