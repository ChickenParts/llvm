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
  when "--sdk-root"
    options[:sdk_root] = ARGV.shift
  when "--test-root"
    options[:test_root] = ARGV.shift
  else
    abort "unknown option #{option.inspect}"
  end
end
abort "usage: test_screen_negotiation_diagnostics.rb --source-root PATH --sdk-root PATH [--test-root PATH]" unless
  options[:source_root] && options[:sdk_root]

source_root = File.realpath(options.fetch(:source_root))
sdk_root = File.realpath(options.fetch(:sdk_root))
adapter_root = File.expand_path("../adapters", __dir__)
base_path = File.join(adapter_root, "source-patches.json")
screen_path = File.join(adapter_root, "screen-negotiation-diagnostics.json")
event_path = File.join(adapter_root, "event-abi-diagnostics.json")
startup_path = File.join(adapter_root, "startup-diagnostics.json")
  cmake_path = File.join(File.dirname(adapter_root), "CMakeLists.txt")
composer_path = File.join(__dir__, "compose_source_adapters.rb")
base_bytes = File.binread(base_path)
source_relative = "mousekeyboard/routines.c"
source_sha = "b31f43925225e3f4b4c47656793075cd9c0ce327f97841dad094baa86aa63e4c"
sdk_header = File.join(sdk_root, "usr/include/bsd/dev/m68k/evio.h")
sdk_sha = "334bd9aec4f408bd3fd9a1259c9f448a125e3857b86bcf8d815de5efcebe40ac"

assert(File.file?(screen_path),
       "screen-negotiation diagnostic profile is missing")
screen_diagnostics = JSON.parse(File.binread(screen_path))
startup_diagnostics = JSON.parse(File.binread(startup_path))

test_root = File.expand_path(options.fetch(
  :test_root, "/mnt/build/llvm/next98-screen-negotiation-diag-20261013/ruby-tests"))
FileUtils.mkdir_p(test_root)
Dir.mktmpdir("screen-negotiation-diagnostic-", test_root) do |directory|
  screen_only_path = File.join(directory, "screen-only.json")
  combined_path = File.join(directory, "screen-and-startup.json")
  default_path = File.join(directory, "default.json")
  incompatible_path = File.join(directory, "screen-and-old-event.json")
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
    "--diagnostic-patches", screen_path,
    "--output", screen_only_path)
  abort "screen negotiation composition failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--diagnostic-patches", startup_path,
    "--diagnostic-patches", screen_path,
    "--output", combined_path)
  abort "combined startup/screen composition failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?

  stdout, status = Open3.capture2e(
    ruby, composer_path,
    "--base-adapters", base_path,
    "--diagnostic-patches", event_path,
    "--diagnostic-patches", screen_path,
    "--output", incompatible_path)
  assert(!status.success? && stdout.include?("duplicate adapter replacement source"),
         "composer must reject the two diagnostic profiles that replace the same routines.c anchors")

  screen_only = JSON.parse(File.binread(screen_only_path))
  combined = JSON.parse(File.binread(combined_path))
  assert(File.binread(base_path) == base_bytes,
         "default source adapter bytes changed during screen diagnostic composition")
  assert(screen_only.keys.sort == (JSON.parse(base_bytes).keys + screen_diagnostics.keys).uniq.sort,
         "screen diagnostic composition changed the base source selection")
  assert(combined.fetch(source_relative) == screen_only.fetch(source_relative),
         "startup diagnostics altered the screen negotiation adapter")
  startup_diagnostics.each_key do |relative_path|
    assert(combined.key?(relative_path),
           "combined profile omitted startup diagnostic #{relative_path}")
  end

  original_path = File.join(source_root, source_relative)
  original = File.binread(original_path)
  assert(Digest::SHA256.hexdigest(original) == source_sha,
         "original routines.c differs from the reviewed source")
  assert(Digest::SHA256.file(sdk_header).hexdigest == sdk_sha,
         "pinned NeXTSTEP SDK event header hash changed")
  adapted, receipt = NextstepWindowServerSourceAdapters.apply(
    source_relative, original, screen_only)
  assert(receipt && receipt.fetch("input_sha256") == source_sha,
         "screen diagnostic was not staged through its exact source hash")
  assert(Digest::SHA256.file(original_path).hexdigest == source_sha,
         "original routines.c changed during diagnostic staging")

  function_start = adapted.index("int InitMouseEvents(port_t eventPort)\n{")
  function_end = function_start && adapted.index("\nint MouseFd()", function_start)
  helper_start = adapted.index("/* BEGIN_SCREEN_NEGOTIATION_DIAGNOSTIC_HELPERS */")
  helper_end = helper_start && adapted.index("\nint evFd = -1;", helper_start)
  assert(function_start && function_end && helper_start && helper_end,
         "staged screen negotiation helpers or InitMouseEvents are missing")
  function = adapted.byteslice(function_start...function_end)
  helper = adapted.byteslice(helper_start...helper_end)

  required = [
    "deviceCount <= 0",
    "deviceCount > SCREEN_DIAG_MAX_SCREENS",
    "screenIndex < deviceCount",
    "screenListCount != deviceCount",
    "request.totalScreens = deviceCount;",
    "request.screenIndex = screenIndex;",
    "request.screenShmemSize = 0;",
    "request.screenBounds = screen->bounds;",
    "requestResult = ioctl(evFd, (int)SCREEN_DIAG_EVIOSSCR, &request);",
    "requestErrno = errno;",
    "totalSize = request.totalShmemSize;",
    "pageSize = getpagesize();",
    "totalSize > INT_MAX - (pageSize - 1)",
    "evo = (EvOffsets *)valloc((size_t)mapSize);",
    "mapResult = mmap((char *)evo, mapSize, PROT_READ|PROT_WRITE, MAP_SHARED, evFd, 0);",
    "if (mapResult != 0)",
    "ScreenNegotiationDiagField(\"OFFSETS_WORD0\"",
    "ScreenNegotiationDiagField(\"OFFSETS_WORD1\"",
    "exit(149);",
    "exit(150);"
  ]
  required.each do |fragment|
    assert(function.include?(fragment),
           "staged screen negotiation function omitted #{fragment.inspect}")
  end
  ["ScreenNegotiationDiagField", "ScreenNegotiationDiagPointer"].each do |helper_name|
    helper_start = helper.index("static void #{helper_name}(")
    helper_end = helper_start && helper.index("\n}\n", helper_start)
    helper_body = helper_end && helper.byteslice(helper_start...helper_end)
    assert(helper_body && helper_body.index("savedErrno = errno;") &&
           helper_body.rindex("errno = savedErrno;") &&
           helper_body.index("savedErrno = errno;") < helper_body.rindex("errno = savedErrno;"),
           "#{helper_name} must preserve errno across diagnostic writes")
  end
  assert(helper.include?("sizeof(ScreenNegotiationRequest) == 24") &&
         helper.include?("offsetof(ScreenNegotiationRequest, totalShmemSize) == 0") &&
         helper.include?("offsetof(ScreenNegotiationRequest, totalScreens) == 4") &&
         helper.include?("offsetof(ScreenNegotiationRequest, screenIndex) == 8") &&
         helper.include?("offsetof(ScreenNegotiationRequest, screenShmemSize) == 12") &&
         helper.include?("offsetof(ScreenNegotiationRequest, screenBounds) == 16") &&
         helper.include?("SCREEN_DIAG_EVIOSSCR == 0xc0186504UL"),
         "local request layout/ioctl oracle must match the pinned SDK ABI gate")
  assert(function.include?("ScreenNegotiationDiagPointer(\"MAP_REQUEST_START\"") &&
         function.include?("ScreenNegotiationDiagPointer(\"MAP_REQUEST_END\"") &&
         function.index("INVALID_BUFFER_ALIGNMENT") < function.index("mapResult = mmap"),
         "the requested map interval must be logged and page alignment checked before mmap")
  assert(function.index("mapSize < (int)sizeof(EvOffsets)") <
           function.index("evo = (EvOffsets *)valloc"),
         "the map must hold the exact 8-byte header before allocation")
  ["RegisterScreen", "StartCursor", "SetMouseRect", "evp =", "eventGlobals =",
   "nxCursorInfo."].each do |forbidden|
    assert(!function.include?(forbidden),
           "diagnostic function must not reach the runtime alias/registration action #{forbidden.inspect}")
  end
  assert(function.index("EVIOSEP_RESULT") < function.index("exit(149);") &&
         !function.include?("evp = (EvVars *)") &&
         !function.include?("eventGlobals = (EventGlobals *)"),
         "probe must bind the event port then exit before old alias continuation")
  assert(function.index("if (mapResult != 0)") < function.index("OFFSETS_WORD0") &&
         function.index("mapSize < (int)sizeof(EvOffsets)") < function.index("OFFSETS_WORD0"),
         "raw 8-byte header must follow exact mmap success and size bounds")
  cmake = File.binread(cmake_path)
  assert(cmake.include?("option(NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS") &&
         cmake.include?("per-screen event shared-memory negotiation probe\" OFF)") &&
         cmake.include?("NEXT_EVENT_ABI_DIAGNOSTICS AND NEXT_SCREEN_NEGOTIATION_DIAGNOSTICS") &&
         cmake.match?(/add_dependencies\(nextstep-windowserver-stage\s+nextstep-windowserver-sdk-event-abi\)/),
         "screen diagnostic must be opt-in, incompatible with the old routines.c probe, and gated by SDK ABI verification")

  harness_template = File.binread(File.join(__dir__, "screen_negotiation_diagnostic_harness.c.in"))
  helper_placeholder = "/* INSERT_STAGED_SCREEN_NEGOTIATION_HELPERS */"
  function_placeholder = "/* INSERT_STAGED_INIT_MOUSE_EVENTS */"
  assert(harness_template.scan(helper_placeholder).length == 1 &&
         harness_template.scan(function_placeholder).length == 1,
         "host harness needs one placeholder for each staged fragment")
  harness_path = File.join(directory, "screen_negotiation_diagnostic_harness.c")
  harness = harness_template.sub(helper_placeholder, helper)
  File.binwrite(harness_path, harness.sub(function_placeholder, function))

  host_compiler = Shellwords.split(ENV.fetch("HOST_CC", "cc"))
  abort "HOST_CC must name a compiler" if host_compiler.empty?
  compile_command = Shellwords.join(
    host_compiler + ["-std=c89", "-Wall", "-Wextra", "-Werror",
                     "screen_negotiation_diagnostic_harness.c", "-o",
                     "screen_negotiation_diagnostic_harness"]
  ).gsub("$") { "$$" }
  build_file = <<~NINJA
    rule compile_screen_negotiation_diagnostic
      command = #{compile_command}
      description = Compile staged screen negotiation C harness as C89

    rule run_screen_negotiation_diagnostic
      command = ./screen_negotiation_diagnostic_harness && touch screen_negotiation_diagnostic_harness.passed
      description = Run staged screen negotiation diagnostic vectors
      restat = 1

    build screen_negotiation_diagnostic_harness: compile_screen_negotiation_diagnostic screen_negotiation_diagnostic_harness.c
    build screen_negotiation_diagnostic_harness.passed: run_screen_negotiation_diagnostic screen_negotiation_diagnostic_harness
    build test-screen-negotiation-diagnostic: phony screen_negotiation_diagnostic_harness.passed
    default test-screen-negotiation-diagnostic
  NINJA
  File.write(File.join(directory, "build.ninja"), build_file)

  ninja = Shellwords.split(ENV.fetch("NINJA", "ninja"))
  stdout, status = Open3.capture2e(
    *ninja, "-C", directory, "test-screen-negotiation-diagnostic")
  abort "Ninja staged screen diagnostic target failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
end

puts "screen negotiation diagnostic tests pass: source/profile pins, request ordering, count bounds, checked sizing, raw header gating, errno, no aliases, and failure exits"
