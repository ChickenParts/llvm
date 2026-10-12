#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "fileutils"
require "digest"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require "stringio"
require "tmpdir"
require_relative "link_server"

options = {}
OptionParser.new do |parser|
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
  parser.on("--compat-source PATH") { |value| options[:compat_source] = value }
  parser.on("--compat-pin PATH") { |value| options[:compat_pin] = value }
  parser.on("--clang PATH") { |value| options[:clang] = value }
  parser.on("--sysroot PATH") { |value| options[:sysroot] = value }
  parser.on("--provenance PATH") { |value| options[:provenance] = value }
  parser.on("--expected-provenance-fingerprint SHA256") do |value|
    options[:expected_provenance_fingerprint] = value
  end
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
  startup: "/build/generated/legacy-mach/pscrt0.compat.o",
  compat_archive: "/build/lib/libnextstep-windowserver-legacy-mach-compat.a",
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
abort "LLD alias arguments do not preserve the reviewed old-to-new mapping" unless
  command.each_cons(3).any? { |args| args == ["-alias", "_NXRenderInBounds", "_LRenderInBounds"] } &&
  command.each_cons(3).any? { |args| args == ["-alias", "_ContextYield", "_PSYield"] }
startup_index = command.index("/build/generated/legacy-mach/pscrt0.compat.o")
compat_index = command.index("/build/lib/libnextstep-windowserver-legacy-mach-compat.a")
first_archive_index = command.index("/build/lib/libnextstep-windowserver-product.a")
segment_index = command.index("-seglinkedit")
runtime_index = command.index("/toolchain/lib/compiler-rt.a")
syslib_index = command.index("/sdk/usr/lib/libsys_s.a")
abort "link input order does not match the original startup/archive/system sequence" unless
  startup_index < compat_index && compat_index < first_archive_index && first_archive_index < segment_index &&
  segment_index < runtime_index && runtime_index < syslib_index

Dir.mktmpdir("nextstep-tool-driver-test-") do |directory|
  generic_driver = File.join(directory, "lld")
  alias_driver = File.join(directory, "ld64.lld")
  File.write(generic_driver, "#!/usr/bin/env ruby\nputs File.basename($0)\n")
  FileUtils.chmod(0o755, generic_driver)
  FileUtils.ln_s(generic_driver, alias_driver)
  tool_record = {
    "path" => alias_driver,
    "sha256" => NextstepWindowServerLink.sha256(alias_driver)
  }
  invocation_path = NextstepWindowServerLink.pinned_tool_invocation_path!(
    path: alias_driver, tool: tool_record, name: "ld64.lld"
  )
  abort "pinned linker invocation lost its ld64.lld symlink basename" unless
    invocation_path == alias_driver
  transcript = []
  driver_name = NextstepWindowServerLink.run_command(
    [invocation_path], transcript, label: "check symlink driver dispatch"
  )
  abort "symlink invocation did not dispatch as ld64.lld: #{driver_name.inspect}" unless
    driver_name.strip == "ld64.lld"
end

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

tool_commands = []
tool_guard = Module.new do
  define_method(:run_command) do |command, _transcript, label:, chdir: nil|
    tool_commands << [command, label, chdir]
    raise "link preflight regression invoked an external tool"
  end
end
NextstepWindowServerLink.singleton_class.prepend(tool_guard)

def run_link_preflight(options)
  original_stderr = $stderr
  $stderr = StringIO.new
  status = NextstepWindowServerLink.execute(options)
  receipt = JSON.parse(File.read(options.fetch(:receipt)))
  [status, receipt]
ensure
  $stderr = original_stderr
end

def assert_link_preflight_rejects!(options, expected_failure)
  status, receipt = run_link_preflight(options)
  failure = receipt.fetch("failure", "")
  unless status == 1 && failure.include?(expected_failure)
    abort "link preflight expected #{expected_failure.inspect}, got status #{status}: #{failure}"
  end
end

link_attempt_options = lambda do |manifest_path, provenance_path, directory|
  startup_object = File.join(directory, "pscrt0.compat.o")
  startup_report = File.join(directory, "crt0.compat.S.receipt.json")
  adapted_source = File.join(directory, "crt0.compat.S")
  compat_archive = File.join(directory, "liblegacy-mach-compat.a")
  File.binwrite(startup_object, "fixture startup object\n")
  File.binwrite(compat_archive, "fixture compatibility archive\n")
  command = [RbConfig.ruby, File.expand_path("prepare_compat_startup.rb", __dir__),
             "--startup-root", options.fetch(:startup_root),
             "--manifest", manifest_path,
             "--pinned-manifest", options.fetch(:pinned_manifest),
             "--clang", options.fetch(:clang),
             "--sysroot", options.fetch(:sysroot),
             "--output", adapted_source,
             "--report", startup_report,
             "--allow-drop-stabs",
             "--allowed-output-root", directory]
  output, status = Open3.capture2e(*command)
  abort "could not create PS startup fixture (#{status.exitstatus}):\n#{output}" unless status.success?
  {
    manifest: manifest_path,
    source_root: source_root,
    startup_root: File.realpath(options.fetch(:startup_root)),
    pinned_manifest: File.realpath(options.fetch(:pinned_manifest)),
    stage: "DEVELOP",
    adapted_startup_object: startup_object,
    startup_adapter_report: startup_report,
    compat_archive: compat_archive,
    compat_source: File.realpath(options.fetch(:compat_source)),
    compat_pin: File.realpath(options.fetch(:compat_pin)),
    provenance: provenance_path,
    expected_provenance_fingerprint: options.fetch(:expected_provenance_fingerprint),
    output: File.join(directory, "PS"),
    map: File.join(directory, "PS.map"),
    log: File.join(directory, "PS.log"),
    receipt: File.join(directory, "PS.json"),
    normalized_dir: File.join(directory, "normalized")
  }
end

Dir.mktmpdir("nextstep-ps-link-receipt-test-") do |directory|
  configured_manifest = File.join(directory, "configured-source-manifest.json")
  File.binwrite(configured_manifest, File.binread(options.fetch(:manifest)))
  manifest_options = link_attempt_options.call(
    configured_manifest, options.fetch(:provenance), directory
  )
  status, receipt = run_link_preflight(manifest_options)
  unless status == 1 && receipt.fetch("failure", "").include?("key not found: :syslib")
    abort "unchanged configured manifest did not pass receipt preflight: #{receipt["failure"]}"
  end

  startup_report = JSON.parse(File.read(manifest_options.fetch(:startup_adapter_report)))
  startup_report.fetch("translator")["sha256"] = "0" * 64
  File.write(manifest_options.fetch(:startup_adapter_report), JSON.pretty_generate(startup_report) + "\n")
  assert_link_preflight_rejects!(
    manifest_options,
    "adapted PS startup receipt does not use the provenance-pinned assembly translator"
  )

  manifest_options = link_attempt_options.call(
    configured_manifest, options.fetch(:provenance), directory
  )
  startup_report = JSON.parse(File.read(manifest_options.fetch(:startup_adapter_report)))
  startup_report.fetch("preprocessor")["sha256"] = "0" * 64
  File.write(manifest_options.fetch(:startup_adapter_report), JSON.pretty_generate(startup_report) + "\n")
  assert_link_preflight_rejects!(
    manifest_options,
    "adapted PS startup receipt does not use the provenance-pinned NeXT preprocessor configuration"
  )

  manifest_options = link_attempt_options.call(
    configured_manifest, options.fetch(:provenance), directory
  )

  File.binwrite(configured_manifest, File.binread(configured_manifest) + "\n")
  assert_link_preflight_rejects!(
    manifest_options,
    "manifest hash differs from the provenance-pinned source.manifest_sha256"
  )

  tampered_provenance = File.join(directory, "tampered-provenance.json")
  provenance = JSON.parse(File.read(options.fetch(:provenance)))
  provenance.fetch("source")["release"] = "tampered-after-configure"
  File.write(tampered_provenance, JSON.pretty_generate(provenance) + "\n")
  assert_link_preflight_rejects!(
    link_attempt_options.call(options.fetch(:manifest), tampered_provenance, directory),
    "provenance payload fingerprint mismatch"
  )

  rewritten_provenance = File.join(directory, "rewritten-provenance.json")
  provenance = JSON.parse(File.read(options.fetch(:provenance)))
  provenance.fetch("source")["release"] = "rewritten-after-configure"
  payload = provenance.reject { |key, _value| key == "fingerprint_sha256" }
  provenance["fingerprint_sha256"] = Digest::SHA256.hexdigest(JSON.generate(payload))
  File.write(rewritten_provenance, JSON.pretty_generate(provenance) + "\n")
  assert_link_preflight_rejects!(
    link_attempt_options.call(options.fetch(:manifest), rewritten_provenance, directory),
    "provenance fingerprint differs from the configure-time pin"
  )
end

abort "receipt tampering was rejected only after invoking external tools" unless tool_commands.empty?

puts "PS link tests pass: pinned DEVELOP plan, 18 archives, 10 forced symbols, 36 aliases, pre-tool receipt checks, and symlink driver dispatch"
