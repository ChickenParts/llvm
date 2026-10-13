#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
require "open3"
require "rbconfig"
require "shellwords"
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

def test_child_abort_report(staged, script_dir, test_dir)
  branch = if staged.include?("  if (startupExecResult) {\n")
             "  if (startupExecResult) {\n"
           else
             "  if (psExecute(ctx->kernel->startup)) {\n"
           end
  branch_offset = staged.index(branch)
  abort_offset = branch_offset && staged.index("    char abortLine[]", branch_offset)
  assert(branch_offset && abort_offset,
         "staged child-abort diagnostic block is missing")
  assert(staged.index("    Assert(GetAbort() == PS_TERMINATE);\n" +
                     "    StmCtxDestroy();", abort_offset),
         "child-abort diagnostic must preserve the assertion and cleanup")
  abort_end = staged.index("    Assert(GetAbort() == PS_TERMINATE);", abort_offset)
  abort_block = staged.byteslice(abort_offset...abort_end)

  primary_write = "    abortWriteResult = write(1, abortLine, sizeof(abortLine) - 1);\n"
  errno_capture = "    abortWriteErrno = errno;\n"
  assert(abort_block.include?(primary_write + errno_capture),
         "capture errno immediately after the original fd-1 write")
  report_offset = abort_block.index("    static const char abortReportPrefix[]")
  assert(report_offset,
         "child-abort status report must use static literal storage")
  report_block = abort_block.byteslice(report_offset..)
  assert(report_block.include?("static const char abortReportDigits[] = " +
                               "\"0123456789ABCDEF\";"),
         "child-abort status report needs a static hexadecimal digit table")
  report_arguments = report_block.scan(/write\(2,\s*([^,]+)/).flatten.map(&:strip)
  static_report_arguments = %w[abortReportPrefix abortReportWriteField
                               abortReportErrnoField abortReportNewline]
  assert(report_arguments.any? && report_arguments.all? { |argument|
           static_report_arguments.include?(argument) ||
             argument.start_with?("&abortReportDigits[")
         },
         "child-abort status fields must be emitted to fd 2 from static bytes")
  ["abortReportPrefix", "abortReportWriteField", "abortReportErrnoField",
   "abortReportNewline", "abortReportDigits"].each do |name|
    assert(report_block.include?("static const char #{name}[]"),
           "#{name} must have static storage duration")
  end
  assert(!report_block.include?("memcpy"),
         "child-abort status report must not depend on memcpy")

  template_path = File.join(script_dir, "startup_abort_report_harness.c.in")
  template = File.binread(template_path)
  helper_start = staged.index("static void StartupDiagContextReport(")
  helper_end = helper_start && staged.index("private procedure DoQuit()", helper_start)
  assert(helper_start && helper_end,
         "staged context lifecycle formatter is missing")
  context_helper = staged.byteslice(helper_start...helper_end)
  assert(context_helper.include?("static const char contextReportDigits[] = " +
                                "\"0123456789ABCDEF\";") &&
         context_helper.include?("write(2,") &&
         !context_helper.include?("write(1,") &&
         !context_helper.include?("memcpy") &&
         !context_helper.include?("char contextReportBuffer["),
         "context lifecycle formatter must use static fd-2 bytes without a stack buffer")
  helper_placeholder = "/* INSERT_STAGED_CONTEXT_REPORT_HELPER */"
  assert(template.scan(helper_placeholder).length == 1,
         "host harness needs exactly one staged context formatter placeholder")
  placeholder = "/* INSERT_STAGED_CHILD_ABORT_BLOCK */"
  assert(template.scan(placeholder).length == 1,
         "host harness needs exactly one staged C block placeholder")
  harness_path = File.join(test_dir, "startup_abort_report_harness.c")
  harness = template.sub(helper_placeholder, context_helper)
  File.binwrite(harness_path, harness.sub(placeholder, abort_block))

  host_compiler = Shellwords.split(ENV.fetch("HOST_CC", "cc"))
  abort "HOST_CC must name a compiler" if host_compiler.empty?
  compile_command = Shellwords.join(
    host_compiler + ["-std=c89", "-Wall", "-Wextra", "-Werror",
                     "startup_abort_report_harness.c", "-o",
                     "startup_abort_report_harness"]
  ).gsub("$") { "$$" }
  build_file = <<~NINJA
    rule compile_child_abort_report
      command = #{compile_command}
      description = Compile staged child-abort host harness as C89

    rule run_child_abort_report
      command = ./startup_abort_report_harness && touch startup_abort_report_harness.passed
      description = Run staged child-abort host vectors
      restat = 1

    build startup_abort_report_harness: compile_child_abort_report startup_abort_report_harness.c
    build startup_abort_report_harness.passed: run_child_abort_report startup_abort_report_harness
    build test-child-abort-report: phony startup_abort_report_harness.passed
    default test-child-abort-report
  NINJA
  File.write(File.join(test_dir, "build.ninja"), build_file)

  ninja = Shellwords.split(ENV.fetch("NINJA", "ninja"))
  stdout, status = Open3.capture2e(
    *ninja, "-C", test_dir, "test-child-abort-report"
  )
  abort "Ninja child-abort host target failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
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
assert(diagnostics.key?("graphics/gstates.c"),
       "startup diagnostics omit pinned graphics/gstates.c GStackCopy anchors")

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
  ],
  "graphics/gstates.c" => [
    "STARTUP_DIAG: GSCOPY_ENTER\n",
    "STARTUP_DIAG: GSCOPY_CHILD_DRAIN_BEFORE_RESTORE\n",
    "STARTUP_DIAG: GSCOPY_CHILD_DRAIN_AFTER_RESTORE\n",
    "STARTUP_DIAG: GSCOPY_CHILD_DRAIN_COMPLETE\n",
    "STARTUP_DIAG: GSCOPY_STATE_ALLOC_BEFORE\n",
    "STARTUP_DIAG: GSCOPY_STATE_ALLOC_AFTER\n",
    "STARTUP_DIAG: GSCOPY_STATE_COPY_BEFORE\n",
    "STARTUP_DIAG: GSCOPY_STATE_COPY_AFTER\n",
    "STARTUP_DIAG: GSCOPY_ADD_REFS_BEFORE\n",
    "STARTUP_DIAG: GSCOPY_ADD_REFS_AFTER\n",
    "STARTUP_DIAG: GSCOPY_PARENT_ADVANCE_BEFORE\n",
    "STARTUP_DIAG: GSCOPY_PARENT_ADVANCE_AFTER\n",
    "STARTUP_DIAG: GSCOPY_FINAL_RETURN\n"
  ]
}
diagnostic_markers = diagnostic_markers_by_source.values.flatten
graphics_copy_anchors = {
  "GSCOPY_ENTER" => "public procedure GStackCopy (original)\n    PGState original;\n{\n  PGState gState, prevGState;\n",
  "GSCOPY_CHILD_DRAIN_BEFORE_RESTORE" => "  while (gs)\n    GStackRestore(true);\n\n",
  "GSCOPY_CHILD_DRAIN_AFTER_RESTORE" => "  while (gs)\n    GStackRestore(true);\n\n",
  "GSCOPY_CHILD_DRAIN_COMPLETE" => "  while (gs)\n    GStackRestore(true);\n\n",
  "GSCOPY_STATE_ALLOC_BEFORE" => "    gState = (PGState)os_newelement(gsStorage);\n",
  "GSCOPY_STATE_ALLOC_AFTER" => "    gState = (PGState)os_newelement(gsStorage);\n",
  "GSCOPY_STATE_COPY_BEFORE" => "    *gState = *original;\n",
  "GSCOPY_STATE_COPY_AFTER" => "    *gState = *original;\n",
  "GSCOPY_ADD_REFS_BEFORE" => "    GSAddRefs(gState);\n",
  "GSCOPY_ADD_REFS_AFTER" => "    GSAddRefs(gState);\n",
  "GSCOPY_PARENT_ADVANCE_BEFORE" => "    original = original->previous;\n",
  "GSCOPY_PARENT_ADVANCE_AFTER" => "    original = original->previous;\n",
  "GSCOPY_FINAL_RETURN" => "  gstack->gss = gs;\n"
}
graphics_copy_marker_order = graphics_copy_anchors.keys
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
child_abort_anchor = "  if (psExecute(ctx->kernel->startup)) {\n"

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
      assert(original.scan(child_abort_anchor).length == 1,
             "#{relative_path} needs one unique child abort source anchor")
    elsif relative_path == "graphics/gstates.c"
      graphics_copy_anchors.each do |marker, anchor|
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
      errno_declaration = "extern int errno;"
      errno_declaration_offset = staged.index(errno_declaration)
      assert(staged.scan(errno_declaration).length == 1 &&
             errno_declaration_offset &&
             errno_declaration_offset < staged.index("private procedure PSCoProc"),
             "context diagnostics need one file-scope errno declaration")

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

      abort_marker = "STARTUP_DIAG: CHILD_ABORT=0x00000000\n"
      assert(!base_only.first.include?("STARTUP_DIAG: CHILD_ABORT="),
             "default adapters unexpectedly contain the child abort diagnostic")
      abort_formatter_fragments = [
        "    char abortLine[] = #{abort_marker.inspect};\n",
        "    const char abortDigits[] = \"0123456789ABCDEF\";\n",
        "    unsigned long abortBits = (unsigned long)GetAbort();\n",
        "    int abortIndex;\n",
        "    for (abortIndex = 0; abortIndex < 8; abortIndex++)\n",
        "      abortLine[sizeof(\"STARTUP_DIAG: CHILD_ABORT=0x\") - 1 + abortIndex] =\n",
        "          abortDigits[(abortBits >> (28 - 4 * abortIndex)) & 0xf];\n"
      ]
      abort_branch_anchor = "  if (startupExecResult) {\n"
      abort_branch_offset = staged.index(abort_branch_anchor)
      abort_formatter_offsets = abort_formatter_fragments.map do |fragment|
        staged.index(fragment, abort_branch_offset)
      end
      assert(abort_formatter_offsets.all? &&
             abort_formatter_offsets == abort_formatter_offsets.sort,
             "child abort formatter must retain its original nibble conversion")
      assert(staged.include?("    Assert(GetAbort() == PS_TERMINATE);\n" +
                            "    StmCtxDestroy();"),
             "child abort diagnostic must leave the assertion and cleanup unchanged")
      abort_assertion_offset = staged.index("    Assert(GetAbort() == PS_TERMINATE);",
                                            abort_branch_offset)
      abort_block = staged.byteslice(abort_branch_offset...abort_assertion_offset)
      assert(abort_block.scan("GetAbort()").length == 1,
             "child abort value must be captured exactly once before the assertion")
      assert(abort_block.include?("    abortWriteResult = write(1, abortLine, " +
                                  "sizeof(abortLine) - 1);\n"),
             "child abort line must retain its original 37-byte fd-1 write")
      lifecycle_labels = ["PS_EXEC_ENTER", "PS_EXEC_RETURN",
                          "DETACHED_CLOSE_BEFORE", "DETACHED_CLOSE_AFTER",
                          "DOQUIT_ENTER"]
      lifecycle_labels.each do |label|
        call = "StartupDiagContextReport(\"#{label}\","
        assert(!base_only.first.include?(call),
               "default adapters unexpectedly contain #{call}")
        assert(staged.scan(call).length == 1,
               "diagnostic staging must emit one #{label} report")
      end

      context_id_declaration = "unsigned long startupContextID;"
      result_declaration = "int startupExecResult;"
      context_id_capture = "startupContextID = " +
                           "(unsigned long)ctx->kernel->id.stamp;"
      execute_capture = "startupExecResult = psExecute(ctx->kernel->startup);"
      entry_report = "StartupDiagContextReport(\"PS_EXEC_ENTER\", " +
                     "startupContextID, 0, 0UL);"
      result_report = "StartupDiagContextReport(\"PS_EXEC_RETURN\", " +
                      "startupContextID, 1, (unsigned long)startupExecResult);"
      execute_marker = "write(1, \"STARTUP_DIAG: PS_COPROC_PS_EXECUTE\\n\", " +
                       "sizeof(\"STARTUP_DIAG: PS_COPROC_PS_EXECUTE\\n\") - 1);"
      result_branch = "if (startupExecResult) {"
      [context_id_declaration, result_declaration, context_id_capture,
       entry_report, execute_marker, execute_capture, result_report,
       result_branch].each do |fragment|
        assert(staged.scan(fragment).length == 1,
               "context lifecycle diagnostic must contain exactly one #{fragment.inspect}")
      end
      assert(staged.index(context_id_capture) < staged.index(entry_report) &&
             staged.index(entry_report) < staged.index(execute_marker) &&
             staged.index(execute_marker) < staged.index(execute_capture) &&
             staged.index(execute_capture) < staged.index(result_report) &&
             staged.index(result_report) < staged.index(result_branch),
             "context ID and psExecute result must be reported at entry/return before the original branch")

      detached_branch = "  else if (ctx->kernel->detached) {\n"
      close_before = "StartupDiagContextReport(\"DETACHED_CLOSE_BEFORE\", " +
                     "startupContextID, 0, 0UL);"
      destroy_call = "    StmCtxDestroy();\n"
      close_after = "StartupDiagContextReport(\"DETACHED_CLOSE_AFTER\", " +
                    "startupContextID, 0, 0UL);"
      detached_offset = staged.index(detached_branch)
      before_offset = staged.index(close_before, detached_offset)
      destroy_offset = staged.index(destroy_call, before_offset)
      after_offset = staged.index(close_after, destroy_offset)
      assert(detached_offset && before_offset && destroy_offset && after_offset &&
             detached_offset < before_offset && before_offset < destroy_offset &&
             destroy_offset < after_offset,
             "detached context reports must bracket StmCtxDestroy in order")
      assert(close_after.include?("startupContextID") &&
             !staged.byteslice(after_offset...staged.index("DoQuit();", after_offset)).include?("ctx->kernel->id"),
             "post-destroy reports must use captured identity before DoQuit")

      quit_anchor = "private procedure DoQuit() {\n  PSContext ctx = currentPSContext;\n"
      quit_report = "StartupDiagContextReport(\"DOQUIT_ENTER\", " +
                    "(unsigned long)ctx->kernel->id.stamp, 0, 0UL);"
      assert(staged.scan(quit_anchor).length == 1 &&
             staged.include?(quit_anchor + "  " + quit_report + "\n"),
             "DoQuit must report the live context ID at its entry")
      assert(staged.index(quit_report) < staged.index("  PSYield(yield_terminate,"),
             "DoQuit diagnostic must precede the nonreturning scheduler transfer")
      test_child_abort_report(staged, __dir__, directory)
    elsif relative_path == "graphics/gstates.c"
      declaration = "extern int write(int, const void *, int);"
      declaration_offset = staged.index(declaration)
      assert(staged.scan(declaration).length == 1 && declaration_offset &&
             declaration_offset < staged.index("public procedure GStackCopy (original)"),
             "graphics diagnostics need one file-scope write declaration before GStackCopy")

      call_offsets = graphics_copy_marker_order.map do |marker|
        marker_literal = "STARTUP_DIAG: #{marker}\n".inspect
        call = "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
        offset = staged.index(call)
        assert(offset, "#{relative_path} omitted the #{marker} call")
        offset
      end
      assert(call_offsets == call_offsets.sort,
             "#{relative_path} reordered the GStackCopy phase markers")

      drain_markers = graphics_copy_marker_order[1, 3].map do |marker|
        marker_literal = "STARTUP_DIAG: #{marker}\n".inspect
        "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
      end
      drain = "  while (gs) {\n    #{drain_markers[0]}\n    GStackRestore(true);\n    #{drain_markers[1]}\n  }\n  #{drain_markers[2]}\n"
      assert(staged.include?(drain),
             "#{relative_path} must bracket every child GStackRestore and mark drain completion")

      operation_markers = {
        "GSCOPY_STATE_ALLOC_BEFORE" => "    gState = (PGState)os_newelement(gsStorage);\n",
        "GSCOPY_STATE_COPY_BEFORE" => "    *gState = *original;\n",
        "GSCOPY_ADD_REFS_BEFORE" => "    GSAddRefs(gState);\n",
        "GSCOPY_PARENT_ADVANCE_BEFORE" => "    original = original->previous;\n"
      }
      operation_markers.each do |marker, operation|
        marker_literal = "STARTUP_DIAG: #{marker}\n".inspect
        call = "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
        assert(staged.include?("    #{call}\n#{operation}"),
               "#{relative_path} misplaced #{marker}")
      end
      operation_afters = {
        "GSCOPY_STATE_ALLOC_AFTER" => "    gState = (PGState)os_newelement(gsStorage);",
        "GSCOPY_STATE_COPY_AFTER" => "    *gState = *original;",
        "GSCOPY_ADD_REFS_AFTER" => "    GSAddRefs(gState);",
        "GSCOPY_PARENT_ADVANCE_AFTER" => "    original = original->previous;"
      }
      operation_afters.each do |marker, operation|
        marker_literal = "STARTUP_DIAG: #{marker}\n".inspect
        call = "write(1, #{marker_literal}, sizeof(#{marker_literal}) - 1);"
        assert(staged.include?("#{operation}\n    #{call}"),
               "#{relative_path} misplaced #{marker}")
      end
      copy_before = "STARTUP_DIAG: GSCOPY_STATE_COPY_BEFORE\n".inspect
      copy_after = "STARTUP_DIAG: GSCOPY_STATE_COPY_AFTER\n".inspect
      assert(staged.include?("    *gState = *original;\n"),
             "#{relative_path} dropped the original GState structure copy")
      assert(staged.index(copy_before) < staged.index("    *gState = *original;\n") &&
             staged.index("    *gState = *original;\n") < staged.index(copy_after),
             "#{relative_path} must bracket the original GState structure copy")
      final_marker = "STARTUP_DIAG: GSCOPY_FINAL_RETURN\n".inspect
      assert(staged.include?("  gstack->gss = gs;\n" +
                            "  write(1, #{final_marker}, sizeof(#{final_marker}) - 1);\n"),
             "#{relative_path} must mark the final gstack assignment/return boundary")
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
