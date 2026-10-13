#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "source_adapters"

def assert(condition, message)
  abort message unless condition
end

def assert_rejected(message)
  yield
  abort "#{message}: input was accepted"
rescue ArgumentError => error
  abort "#{message}: rejected for the wrong reason: #{error.message}" unless
    error.message.include?(message)
end

source_root = nil
if ARGV.length == 2 && ARGV[0] == "--source-root"
  source_root = File.realpath(ARGV[1])
else
  abort "usage: test_startup_diagnostics.rb --source-root ORIGINAL_SOURCE_ROOT"
end

adapter_root = File.expand_path("../adapters", __dir__)
base_path = File.join(adapter_root, "source-patches.json")
diagnostic_path = File.join(adapter_root, "startup-diagnostics.json")
composer_path = File.join(__dir__, "compose_source_adapters.rb")
base_bytes = File.binread(base_path)
base_sha256 = Digest::SHA256.hexdigest(base_bytes)
diagnostics = JSON.parse(File.read(diagnostic_path))

diagnostic_markers_by_source = {
  "product/nextmain.c" => [
  "STARTUP_DIAG: NEXTCUSTOM_ENTER\n",
  "STARTUP_DIAG: EVENT_INIT_BEFORE\n",
  "STARTUP_DIAG: EVENT_INIT_AFTER\n",
  "STARTUP_DIAG: DRIVER_INIT_BEFORE\n",
  "STARTUP_DIAG: DRIVER_INIT_AFTER\n",
  "STARTUP_DIAG: REGISTER_PACKAGES_SYSTEM_BEFORE\n",
  "STARTUP_DIAG: REGISTER_PACKAGES_SYSTEM_AFTER\n",
  "STARTUP_DIAG: REGISTER_PACKAGES_LOCAL_BEFORE\n",
  "STARTUP_DIAG: REGISTER_PACKAGES_LOCAL_AFTER\n",
  "STARTUP_DIAG: NEXTCUSTOM_RETURN\n",
  "STARTUP_DIAG: INIT_POSTSCRIPT_RETURN\n",
  "STARTUP_DIAG: CREATE_PS_CONTEXT_BEFORE\n",
  "STARTUP_DIAG: CREATE_PS_CONTEXT_AFTER\n"
  ],
  "postscript/contextimpl.c" => [
    "STARTUP_DIAG: PSMAKE_RUNNABLE_BEFORE\n",
    "STARTUP_DIAG: PS_COPROC_PS_EXECUTE\n",
    "STARTUP_DIAG: FORK_ENTER\n",
    "STARTUP_DIAG: FORK_STREAMS_OK\n",
    "STARTUP_DIAG: FORK_CONTEXT_CREATED\n",
    "STARTUP_DIAG: OPSTACK_COPIED\n",
    "STARTUP_DIAG: DICTSTACK_COPIED\n",
    "STARTUP_DIAG: GRAPHICS_COPIED\n",
    "STARTUP_DIAG: HANDLER_ENTER\n",
    "STARTUP_DIAG: NORMAL_RESTORE\n",
    "STARTUP_DIAG: PARENT_RESTORED\n",
    "STARTUP_DIAG: MARK_CLEARED\n",
    "STARTUP_DIAG: CHILD_ID_PUSHED\n",
    "STARTUP_DIAG: FORK_RUNNABLE\n"
  ]
}
diagnostic_markers = diagnostic_markers_by_source.values.flatten
context_fork_anchors = {
  "FORK_ENTER" => "  DebugAssert (currentPSContext != NIL);\n",
  "FORK_STREAMS_OK" => "  if (!PSNewContextStms(&in, &out)) LimitCheck();\n",
  "FORK_CONTEXT_CREATED" => "    ctx = CreateContext(old->space, in, out, forkStartup);\n",
  "OPSTACK_COPIED" => "    CopyStack (old_opStk, opStk, (cardinal)old_opStkSize);\n",
  "DICTSTACK_COPIED" => "    CopyStack (\n      old_dictStk, dictStk, CountStack (old_dictStk, (cardinal)MAXCard16));\n",
  "GRAPHICS_COPIED" => "    GStackCopy (old_gs);\n",
  "HANDLER_ENTER" => "    SetObjFormat(objFormat);\n  } HANDLER {\n",
  "NORMAL_RESTORE" => "    RERAISE;\t/* Assert safe because Exception.{code,message} local */\n  } END_HANDLER;\n",
  "PARENT_RESTORED" => "  Assert(b);\n",
  "MARK_CLEARED" => "  PSClrToMrk();\n",
  "CHILD_ID_PUSHED" => "  PushInteger((integer)ctx->kernel->id.stamp);\n  PSMakeRunnable(ctx);\n",
  "FORK_RUNNABLE" => "  PushInteger((integer)ctx->kernel->id.stamp);\n  PSMakeRunnable(ctx);\n"
}

Dir.mktmpdir("nextstep-startup-diagnostics-test-") do |directory|
  disabled_output = File.join(directory, "base-adapters.json")
  stdout, status = Open3.capture2e(
    RbConfig.ruby, composer_path,
    "--base-adapters", base_path,
    "--output", disabled_output
  )
  abort "disabled source-adapter composition failed:\n#{stdout}" unless status.success?
  assert(File.binread(disabled_output) == base_bytes,
         "disabled source-adapter composition changed the base map bytes")

  enabled_output = File.join(directory, "startup-diagnostics.json")
  repeated_output = File.join(directory, "startup-diagnostics-repeat.json")
  [enabled_output, repeated_output].each do |output_path|
    stdout, status = Open3.capture2e(
      RbConfig.ruby, composer_path,
      "--base-adapters", base_path,
      "--diagnostic-patches", diagnostic_path,
      "--output", output_path
    )
    abort "enabled source-adapter composition failed:\n#{stdout}" unless status.success?
  end

  enabled_bytes = File.binread(enabled_output)
  assert(enabled_bytes == File.binread(repeated_output),
         "enabled source-adapter composition is not reproducible")
  assert(Digest::SHA256.hexdigest(File.binread(base_path)) == base_sha256,
         "source-adapter composition changed the base map")

  combined = JSON.parse(enabled_bytes)
  base = JSON.parse(base_bytes)
  diagnostics.each do |relative_path, diagnostic_spec|
    original_path = File.join(source_root, relative_path)
    original = File.binread(original_path)
    source_hash = Digest::SHA256.hexdigest(original)
    assert(source_hash == diagnostic_spec.fetch("input_sha256"),
           "#{relative_path} no longer matches the pinned diagnostic input hash")
    combined_spec = combined.fetch(relative_path)
    assert(combined_spec.fetch("input_sha256") == source_hash,
           "#{relative_path} combined adapter changed its original source hash")
    assert(combined_spec.fetch("id").include?(diagnostic_spec.fetch("id")),
           "#{relative_path} composed adapter omitted the diagnostic identifier")

    base_only = NextstepWindowServerSourceAdapters.apply(
      relative_path, original, base)
    expected_markers = diagnostic_markers_by_source.fetch(relative_path)
    if relative_path == "postscript/contextimpl.c"
      context_fork_anchors.each do |marker, anchor|
        assert(original.scan(anchor).length == 1,
               "#{relative_path} needs one unique #{marker} source anchor")
      end
    end
    diagnostic_markers.each do |marker|
      marker_literal = marker.inspect
      assert(!base_only.first.include?(marker_literal),
             "default adapters unexpectedly contain #{marker_literal}")
    end

    staged, receipt = NextstepWindowServerSourceAdapters.apply(
      relative_path, original, combined)
    assert(receipt && receipt.fetch("source") == relative_path,
           "#{relative_path} diagnostic adapter did not produce a staging receipt")
    if relative_path == "postscript/contextimpl.c"
      declaration = "extern int write(int, const void *, int);"
      declaration_offset = staged.index(declaration)
      assert(staged.scan(declaration).length == 1 && declaration_offset &&
             declaration_offset < staged.index("private procedure PSCoProc") &&
             declaration_offset < staged.index("CreatePSContext"),
             "context diagnostics need one file-scope write declaration")

      context_fork_anchors.each do |marker, anchor|
        marker_literal = "STARTUP_DIAG: #{marker}\n".inspect
        call = "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
        expected = case marker
                   when "FORK_ENTER"
                     "  #{call}\n#{anchor}"
                   when "FORK_STREAMS_OK"
                     "#{anchor}  #{call}\n"
                   when "FORK_CONTEXT_CREATED"
                     "#{anchor}    #{call}\n"
                   when "OPSTACK_COPIED", "DICTSTACK_COPIED", "GRAPHICS_COPIED"
                     "#{anchor}    #{call}\n"
                   when "HANDLER_ENTER"
                     "#{anchor}    #{call}\n    if (ctx != NIL) {"
                   when "NORMAL_RESTORE"
                     "#{anchor}\n  #{call}\n\n  b = SwitchPSContext(old);"
                   when "PARENT_RESTORED"
                     "#{anchor}  #{call}\n  \n  PSClrToMrk();"
                   when "MARK_CLEARED"
                     "#{anchor}  #{call}\n\n  PushInteger((integer)ctx->kernel->id.stamp);"
                   when "CHILD_ID_PUSHED"
                     "  PushInteger((integer)ctx->kernel->id.stamp);\n  #{call}\n  PSMakeRunnable(ctx);"
                   when "FORK_RUNNABLE"
                     child_literal = "STARTUP_DIAG: CHILD_ID_PUSHED\n".inspect
                     child_call = "write(1, #{child_literal}, sizeof(#{child_literal}) - 1);"
                     "  PushInteger((integer)ctx->kernel->id.stamp);\n  #{child_call}\n  PSMakeRunnable(ctx);\n  #{call}\n"
                   end
        assert(staged.include?(expected),
               "#{relative_path} placed #{marker} outside its audited PSFork boundary")
      end
    end
    diagnostic_markers.each do |marker|
      marker_literal = marker.inspect
      expected_count = expected_markers.include?(marker) ? 1 : 0
      expected_call = "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
      actual_count = staged.scan(expected_call).length
      assert(actual_count == expected_count,
             "#{relative_path} has #{actual_count} writes of #{marker_literal}, expected #{expected_count}")
    end
    assert(Digest::SHA256.file(original_path).hexdigest == source_hash,
           "#{relative_path} original source changed while staging diagnostics")
    assert_rejected("source hash mismatch") do
      NextstepWindowServerSourceAdapters.apply(
        relative_path, original + "/* changed */\n", combined)
    end
  end

  assert(enabled_bytes != base_bytes,
         "enabled diagnostic composition did not produce a distinct selected adapter map")
  assert(diagnostics.values.all? { |entry| entry.fetch("replacements").all? { |r| r.fetch("before") != r.fetch("after") } },
         "diagnostic adapter contains an empty replacement")
end

puts "startup diagnostic adapter tests pass: default identity, hash guards, unique source patches, repeatable opt-in composition, and raw marker staging"
