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
end.parse!

manifest = JSON.parse(File.read(options.fetch(:manifest)))
source_root = File.realpath(options.fetch(:source_root))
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
  ["_os_abort", "_abort"],
  ["_os_exit", "_exit"],
  ["_os_bzero", "_bzero"],
  ["_os_bcopy", "_bcopy"],
  ["_os_index", "_index"],
  ["_os_strcat", "_strcat"],
  ["_os_strcmp", "_strcmp"],
  ["_os_strcpy", "_strcpy"],
  ["_os_strncpy", "_strncpy"],
  ["_os_strlen", "_strlen"],
  ["_os_calloc", "_calloc"],
  ["_os_malloc", "_malloc"],
  ["_os_realloc", "_realloc"],
  ["_os_free", "_free"],
  ["_PSYield", "_ContextYield"],
  ["_FGEnterMonitor", "_DevNoOp"],
  ["_FGExitMonitor", "_DevNoOp"],
  ["_os_atan2", "_atan2"],
  ["_os_atof", "_atof"],
  ["_os_ceil", "_ceil"],
  ["_os_cos", "_cos"],
  ["_os_ecvt", "_ecvt"],
  ["_os_exp", "_exp"],
  ["_os_fcvt", "_fcvt"],
  ["_os_floor", "_floor"],
  ["_os_frexp", "_frexp"],
  ["_os_ldexp", "_ldexp"],
  ["_os_log", "_log"],
  ["_os_log10", "_log10"],
  ["_os_modf", "_modf"],
  ["_os_pow", "_pow"],
  ["_os_sin", "_sin"],
  ["_os_sqrt", "_sqrt"],
  ["_setjmp", "__setjmp"],
  ["_longjmp", "__longjmp"]
]
actual_aliases = plan.fetch("old_to_new_aliases").map do |pair|
  [pair.fetch("old"), pair.fetch("new")]
end
abort "old-to-new alias list or order differs from the reviewed product recipe" unless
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

command = NextstepWindowServerLink.build_link_command(
  linker: "/toolchain/bin/ld64.lld",
  output: "/build/DEVELOP-mc68020/PS.partial",
  map: "/build/link/PS.map",
  plan: plan,
  startup: "/original/csu/pscrt0.o",
  archives: expected_archive_order.map { |name| "/build/lib/libnextstep-windowserver-#{name}.a" },
  compiler_rt: "/toolchain/lib/compiler-rt.a",
  syslib: "/sdk/usr/lib/libsys_s.a"
)
abort "LLD alias arguments do not preserve the reviewed old-to-new mapping" unless
  command.each_cons(3).any? { |args| args == ["-alias", "_NXRenderInBounds", "_LRenderInBounds"] } &&
  command.each_cons(3).any? { |args| args == ["-alias", "_ContextYield", "_PSYield"] }
startup_index = command.index("/original/csu/pscrt0.o")
first_archive_index = command.index("/build/lib/libnextstep-windowserver-product.a")
segment_index = command.index("-seglinkedit")
runtime_index = command.index("/toolchain/lib/compiler-rt.a")
syslib_index = command.index("/sdk/usr/lib/libsys_s.a")
abort "link input order does not match the original startup/archive/system sequence" unless
  startup_index < first_archive_index && first_archive_index < segment_index &&
  segment_index < runtime_index && runtime_index < syslib_index

begin
  NextstepWindowServerLink.parse_product_link_plan(
    source_root: source_root, manifest: manifest, stage: "EXPORT"
  )
  abort "PS link planner accepted the non-DEVELOP profile"
rescue NextstepWindowServerLink::LinkError => error
  raise unless error.message.include?("only supports the original DEVELOP link")
end

Dir.mktmpdir("nextstep-ps-link-pin-test-") do |directory|
  altered_root = File.join(directory, "source")
  product_directory = File.join(altered_root, "product")
  FileUtils.mkdir_p(product_directory)
  original_makefile = File.join(source_root, "product/Makefile")
  altered_makefile = File.join(product_directory, "Makefile")
  File.binwrite(altered_makefile, File.binread(original_makefile) + "\n# changed test bytes\n")
  begin
    NextstepWindowServerLink.parse_product_link_plan(
      source_root: altered_root, manifest: manifest, stage: "DEVELOP"
    )
    abort "PS link planner accepted a changed pinned product Makefile"
  rescue NextstepWindowServerLink::LinkError => error
    raise unless error.message.include?("product Makefile hash changed")
  end
end

puts "PS link-plan tests pass: pinned DEVELOP profile, 18 archives, 10 forced symbols, and 36 reviewed old-to-new aliases"
