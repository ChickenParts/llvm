#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "shellwords"
require "tmpdir"
require_relative "source_adapters"

def assert(condition, message)
  abort message unless condition
end

options = {}
while ARGV.any?
  option = ARGV.shift
  case option
  when "--source-root"
    options[:source_root] = ARGV.shift
  when "--test-root"
    options[:test_root] = ARGV.shift
  else
    abort "unknown option #{option.inspect}"
  end
end
abort "usage: test_event_abi_diagnostics.rb --source-root PATH [--test-root PATH]" unless
  options[:source_root]

source_root = File.realpath(options.fetch(:source_root))
adapter_root = File.expand_path("../adapters", __dir__)
base_path = File.join(adapter_root, "source-patches.json")
event_path = File.join(adapter_root, "event-abi-diagnostics.json")
startup_path = File.join(adapter_root, "startup-diagnostics.json")
composer_path = File.join(__dir__, "compose_source_adapters.rb")
base_bytes = File.binread(base_path)
event_diagnostics = JSON.parse(File.read(event_path))
startup_diagnostics = JSON.parse(File.read(startup_path))

test_root = File.expand_path(options.fetch(
  :test_root, "/mnt/build/llvm/next98-event-abi-diagnostics-20261013/ruby-tests"))
FileUtils.mkdir_p(test_root)
Dir.mktmpdir("event-abi-diagnostics-", test_root) do |directory|
  event_only_path = File.join(directory, "event-only.json")
  combined_path = File.join(directory, "event-and-startup.json")
  default_path = File.join(directory, "default.json")
  ruby = RbConfig.ruby

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--output", default_path)
  abort "default adapter composition failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
  assert(File.binread(default_path) == base_bytes,
         "disabled diagnostic composition changed the default adapter bytes")

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--diagnostic-patches", event_path,
    "--output", event_only_path)
  abort "event diagnostic composition failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--diagnostic-patches", startup_path,
    "--diagnostic-patches", event_path,
    "--output", combined_path)
  abort "combined event/startup diagnostic composition failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--diagnostic-patches", event_path,
    "--diagnostic-patches", event_path,
    "--output", File.join(directory, "duplicate.json"))
  assert(!status.success? && stdout.include?("duplicate adapter replacement source"),
         "composing duplicate event diagnostics must retain the duplicate-anchor guard")

  event_only = JSON.parse(File.read(event_only_path))
  combined = JSON.parse(File.read(combined_path))
  assert(File.binread(base_path) == base_bytes,
         "default source adapter bytes changed during diagnostic composition")
  assert(event_only.keys.sort == (JSON.parse(base_bytes).keys + event_diagnostics.keys).uniq.sort,
         "event diagnostic composition changed the base source selection")
  assert(combined.fetch("mousekeyboard/routines.c") ==
         event_only.fetch("mousekeyboard/routines.c"),
         "startup diagnostics altered the event adapter")
  assert(combined.fetch("product/event.c").fetch("replacements") ==
         event_only.fetch("product/event.c").fetch("replacements"),
         "startup diagnostics altered the event source replacements")
  startup_diagnostics.each_key do |relative_path|
    assert(combined.key?(relative_path),
           "combined profile omitted existing startup diagnostic #{relative_path}")
  end

  source_hashes = {
    "mousekeyboard/routines.c" => "b31f43925225e3f4b4c47656793075cd9c0ce327f97841dad094baa86aa63e4c",
    "product/event.c" => "fe6e0762548cb573e6bf0819787af4777ce613bad76e5ef0d1d9a8f9448f8e38"
  }
  staged = {}
  source_hashes.each do |relative_path, expected_hash|
    original_path = File.join(source_root, relative_path)
    original = File.binread(original_path)
    assert(Digest::SHA256.hexdigest(original) == expected_hash,
           "#{relative_path} differs from the audited original source")
    adapted, receipt = NextstepWindowServerSourceAdapters.apply(
      relative_path, original, combined)
    assert(receipt && receipt.fetch("input_sha256") == expected_hash,
           "#{relative_path} was not staged through its pinned adapter")
    assert(Digest::SHA256.file(original_path).hexdigest == expected_hash,
           "#{relative_path} original bytes changed during diagnostic staging")
    staged[relative_path] = adapted
  end

  event_source = staged.fetch("product/event.c")
  marker = "write(1, \"EVENT_ABI_DIAG: PSINIT_EVENTS\\n\", " \
           "sizeof(\"EVENT_ABI_DIAG: PSINIT_EVENTS\\n\") - 1);"
  declaration = "    NXDevice *d;\n"
  marker_offset = event_source.index(marker)
  assert(marker_offset && event_source.scan(marker).length == 1 &&
         event_source.index(declaration) < marker_offset &&
         marker_offset < event_source.index("    if (port_allocate(task_self_, &eventPort)", marker_offset),
         "PSInitEvents marker must follow C89 declarations and precede event setup")
  marker_save = event_source.index("eventDiagErrno = errno;", marker_offset - 200)
  marker_restore = event_source.index("errno = eventDiagErrno;", marker_offset)
  assert(event_source.include?("    extern int errno;\n") &&
         marker_save && marker_restore && marker_save < marker_offset &&
         marker_offset < marker_restore &&
         marker_restore < event_source.index("    if (port_allocate(task_self_, &eventPort)", marker_restore),
         "PSInitEvents marker must restore errno before original event setup")

  routines = staged.fetch("mousekeyboard/routines.c")
  function_start = routines.index("int InitMouseEvents(port_t eventPort)\n{")
  function_end = function_start && routines.index("\nint MouseFd()", function_start)
  helper_start = routines.index("extern int errno;\nextern int write(int, const void *, int);")
  helper_end = helper_start && routines.index("\nint evFd = -1;", helper_start)
  assert(function_start && function_end && helper_start && helper_end,
         "staged event ABI diagnostic helper or InitMouseEvents is missing")
  function = routines.byteslice(function_start...function_end)
  helper = routines.byteslice(helper_start...helper_end) +
           "\nint evFd = -1;\nNXCursorInfo nxCursorInfo;\n"

  required = [
    "openErrno = errno;",
    "mapErrno = errno;",
    "portErrno = errno;",
    "EventAbiDiagField(\"EV_OFFSETS_WORD0\", EventAbiDiagReadBE32(raw));",
    "EventAbiDiagField(\"EV_OFFSETS_WORD1\", EventAbiDiagReadBE32(raw + 4));",
    "if (mapResult < 0)",
    "if (mapResult != 0)",
    "EventAbiDiagField(\"MMAP_CONVENTION_UNCONFIRMED\", 1UL);",
    "exit(148);",
    "exit(147);",
    "EventAbiDiagField(\"COMPLETE\", 1UL);"
  ]
  required.each do |fragment|
    assert(function.include?(fragment),
           "staged InitMouseEvents omitted expected diagnostic fragment #{fragment.inspect}")
  end
  assert(helper.include?("static unsigned long EventAbiDiagReadBE32(const unsigned char *bytes)") &&
         helper.include?("((unsigned long)bytes[0] << 24)") &&
         helper.include?("sizeof(unsigned long) * 8") &&
         helper.include?("extern int errno;\nextern int write(int, const void *, int);"),
         "event diagnostic helpers must decode raw big-endian words and report fixed-width fields")
  ["EventAbiDiagField", "EventAbiDiagPointer"].each do |helper_name|
    helper_start = helper.index("static void #{helper_name}(")
    helper_end = helper_start && helper.index("\n}\n", helper_start)
    helper_body = helper_end && helper.byteslice(helper_start...helper_end)
    assert(helper_body && helper_body.index("savedErrno = errno;") &&
           helper_body.index("savedErrno = errno;") < helper_body.index("EventAbiDiagText(") &&
           helper_body.rindex("errno = savedErrno;") &&
           helper_body.rindex("errno = savedErrno;") > helper_body.index("EventAbiDiagText("),
           "#{helper_name} must preserve errno across raw writes")
  end
  assert(function.scan("mmap((char *)evo, size, PROT_READ|PROT_WRITE, MAP_SHARED, evFd, 0)").length == 1 &&
         function.scan("ioctl(evFd, EVIOSEP, &eventPort)").length == 2,
         "event probe changed an original mmap or EVIOSEP request")
  diagnostic_ioctl = function.index("portResult = ioctl(evFd, EVIOSEP, &eventPort);")
  diagnostic_exit = function.index("exit(147);")
  original_ioctl = function.index("if (ioctl(evFd, EVIOSEP, &eventPort) == -1)")
  assert(diagnostic_ioctl && diagnostic_exit && original_ioctl &&
         diagnostic_ioctl < diagnostic_exit && diagnostic_exit < original_ioctl,
         "diagnostic EVIOSEP must precede its dedicated exit and retained original path")
  assert(function.index("exit(147);") < function.index("evp = (EvVars *)") &&
         function.index("exit(147);") < function.index("eventGlobals = (EventGlobals *)"),
         "successful diagnostic must exit before original shared-memory aliases")
  assert(function.index("if (mapResult != 0)") <
         function.index("EV_OFFSETS_WORD0") &&
         function.index("if (mapResult < 0)") <
         function.index("EV_OFFSETS_WORD0"),
         "raw offsets must only be read after a confirmed zero mmap status")
  assert(function.include?("errno = openErrno;\n\tperror(") &&
         function.include?("errno = mapErrno;\n\tperror(") &&
         function.include?("errno = portErrno;\n\tperror("),
         "original error paths must restore captured errno before perror")

  harness_template = File.binread(File.join(__dir__, "event_abi_diagnostic_harness.c.in"))
  helper_placeholder = "/* INSERT_STAGED_EVENT_ABI_HELPERS */"
  function_placeholder = "/* INSERT_STAGED_INIT_MOUSE_EVENTS */"
  assert(harness_template.scan(helper_placeholder).length == 1 &&
         harness_template.scan(function_placeholder).length == 1,
         "host harness needs exactly one placeholder for each staged C fragment")
  harness_path = File.join(directory, "event_abi_diagnostic_harness.c")
  harness = harness_template.sub(helper_placeholder, helper)
  File.binwrite(harness_path, harness.sub(function_placeholder, function))

  host_compiler = Shellwords.split(ENV.fetch("HOST_CC", "cc"))
  abort "HOST_CC must name a compiler" if host_compiler.empty?
  compile_command = Shellwords.join(
    host_compiler + ["-std=c89", "-Wall", "-Wextra", "-Werror",
                     "event_abi_diagnostic_harness.c", "-o",
                     "event_abi_diagnostic_harness"]
  ).gsub("$") { "$$" }
  build_file = <<~NINJA
    rule compile_event_abi_diagnostic
      command = #{compile_command}
      description = Compile the staged event ABI C harness as C89

    rule run_event_abi_diagnostic
      command = ./event_abi_diagnostic_harness && touch event_abi_diagnostic_harness.passed
      description = Run staged event ABI diagnostic vectors
      restat = 1

    build event_abi_diagnostic_harness: compile_event_abi_diagnostic event_abi_diagnostic_harness.c
    build event_abi_diagnostic_harness.passed: run_event_abi_diagnostic event_abi_diagnostic_harness
    build test-event-abi-diagnostic: phony event_abi_diagnostic_harness.passed
    default test-event-abi-diagnostic
  NINJA
  File.write(File.join(directory, "build.ninja"), build_file)

  ninja = Shellwords.split(ENV.fetch("NINJA", "ninja"))
  stdout, status = Open3.capture2e(
    *ninja, "-C", directory, "test-event-abi-diagnostic")
  abort "Ninja event ABI diagnostic target failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
end

puts "event ABI diagnostic tests pass: composition, source hashes, original requests, failure errno, raw offsets, map bounds, and early exit"
