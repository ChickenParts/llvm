#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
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

original = "before\nlegacy_assignment = value;\nafter\n"
spec = {
  "id" => "fixture-lvalue-repair",
  "input_sha256" => Digest::SHA256.hexdigest(original),
  "replacements" => [
    { "before" => "legacy_assignment = value;\n",
      "after" => "modern_assignment = value;\n" }
  ]
}

adapted, receipt = NextstepWindowServerSourceAdapters.apply(
  "fixture/source.c", original, "fixture/source.c" => spec)
assert(adapted == "before\nmodern_assignment = value;\nafter\n",
       "guarded source replacement did not produce the expected output")
assert(receipt.fetch("id") == "fixture-lvalue-repair",
       "source adapter receipt omitted its identifier")
assert(receipt.fetch("input_sha256") == spec.fetch("input_sha256"),
       "source adapter receipt omitted its input hash")

unchanged, no_receipt = NextstepWindowServerSourceAdapters.apply(
  "fixture/other.c", original, "fixture/source.c" => spec)
assert(unchanged == original && no_receipt.nil?,
       "unlisted source was unexpectedly adapted")

assert_rejected("source hash mismatch") do
  NextstepWindowServerSourceAdapters.apply(
    "fixture/source.c", original + "changed\n", "fixture/source.c" => spec)
end

duplicate = spec.merge("replacements" => [
  { "before" => "\n", "after" => "changed\n" }
])
assert_rejected("replacement must match exactly once") do
  NextstepWindowServerSourceAdapters.apply(
    "fixture/source.c", original, "fixture/source.c" => duplicate)
end

source_root = nil
if ARGV.length == 2 && ARGV[0] == "--source-root"
  source_root = ARGV[1]
elsif !ARGV.empty?
  abort "usage: test_source_adapters.rb [--source-root ORIGINAL_SOURCE_ROOT]"
end

if source_root
  specifications = JSON.parse(File.read(
    File.expand_path("../adapters/source-patches.json", __dir__)))
  expected_outputs = {
    "mp/mpconv12.c" => [
      "#if __GNUC__ && ISP == isp_mc68020 && !defined(__clang__)\n",
      "if (_roll_shift != 0)"
    ],
    "bitmap/bm34comp.c" => [
      "#if __GNUC__ && ISP == isp_mc68020 && !defined(__clang__)\n",
      "#define STOREIT(p,v) do { *((unsigned int *)(p)) = (v); (p) += 2; } while (0)\n"
    ],
    "fonts/fontbuild.c" => [
      "fontCtx->fontBuild._freeGlbClr = (string)(result + 1);\n",
      "fontCtx->fontBuild._glbClrLst = (string)g;\n",
      "fontCtx->fontBuild._pGblCntrBuf = (string)&gblClrBuf1;\n",
      "fontCtx->fontBuild._endGlbCntrLst = (string)(freeGlbCntr + pGblCntrBuf->len/sizeof(GlbCntr));\n"
    ],
    "graphics/gstates.c" => [
      "ep = (PNextGSExt)os_newelement(neStorage);\n\tg->extension = (char *)ep;\n"
    ],
    "graphics/pathpriv.c" => [
      "private procedure Trace_OFNP(fixed) FCd fixed; {\n  Cd cd;\n  fixtopflt(fixed.x, &cd.x);\n  fixtopflt(fixed.y, &cd.y);\n  PushPCd(&cd);\n"
    ],
    "graphics/pathreduce.c" => [
      "public procedure AddTrapezoidToPath("
    ],
    "graphics/stroke.c" => [
      "private procedure FillCurveJoin();\t/* forward, but private */\n"
    ],
    "product/pscontext.c" => [
      "public boolean PSNewContextStms(Stm *in, Stm *out)\n{\n",
      "\t*in = StmCreate(&closedStmProcs, 0);\n\tif (*in == NIL) return false;\n\t*out = stm = currentPSContext->out;\n",
      "\tif (stm->procs == &ipcStmProcs) {\n\t    stmRef++;",
      "\treturn true;\n}\n",
      "\textern readonly StmProcs ipcStmProcs;\n",
      "public procedure PSDiscardFailedUnixContextStms(Stm in, Stm out)\n"
    ],
    "postscript/contextimpl.c" => [
      "public procedure PSCleanupFailedUnixContextStms(in, out, parentOut)\n",
      "if (out == NIL || out == parentOut || out->procs != &unixStmProcs) return;\n",
      "sb->stm = NIL;\n        sb->generation++;\n",
      "if (ctx == NIL)\n      PSCleanupFailedUnixContextStms(in, out, old->out);\n"
    ]
  }
  expected_outputs.each do |relative_path, expected_fragments|
    original = File.binread(File.join(source_root, relative_path))
    adapted, receipt = NextstepWindowServerSourceAdapters.apply(
      relative_path, original, specifications)
    assert(receipt, "missing guarded source adapter for #{relative_path}")
    expected_fragments.each do |fragment|
      assert(adapted.include?(fragment),
             "#{relative_path} adapter omitted expected compatibility output: #{fragment.inspect}")
    end
  end

  legacy_forms = {
    "mp/mpconv12.c" => ["#define RollRight(d,n) d = (d RSHIFT n) | (d LSHIFT (32-n))"],
    "bitmap/bm34comp.c" => ["#if __GNUC__ && ISP == isp_mc68020 \n"],
    "fonts/fontbuild.c" => [
      "return freeGlbClr++;",
      "return freeGlbCntr++;",
      "glbClrLst = g;",
      "glbCntrLst = g;",
      "pGblCntrBuf = &gblClrBuf1;"
    ],
    "graphics/gstates.c" => ["(PNextGSExt)g->extension ="],
    "graphics/pathpriv.c" => ["private procedure Trace_OFNP(cd) Cd cd;"],
    "graphics/pathreduce.c" => ["private procedure AddTrapezoidToPath("],
    "graphics/stroke.c" => ["      private procedure FillCurveJoin();\n"],
    "product/pscontext.c" => [
      "public boolean PSNewContextStms(Stm *in, Stm *out)\n{\n\tStm stm;\n\textern StmProcs closedStmProcs, ipcStmProcs;\n\n\t*in = StmCreate(&closedStmProcs, 0);\n\t*out = stm = currentPSContext->out;\n\tif (stm->procs == &ipcStmProcs)\n\t    stmRef++; /* Increment ipcstreams' refcount so it won't\n\t\tclose until both contexts go away */\n}\n"
    ]
  }
  legacy_forms.each do |relative_path, fragments|
    original = File.binread(File.join(source_root, relative_path))
    adapted, = NextstepWindowServerSourceAdapters.apply(
      relative_path, original, specifications)
    fragments.each do |fragment|
      assert(!adapted.include?(fragment),
             "#{relative_path} adapter retained legacy compiler-incompatible form: #{fragment.inspect}")
    end
  end

  pscontext_relative = "product/pscontext.c"
  pscontext_path = File.join(source_root, pscontext_relative)
  pscontext_original = File.binread(pscontext_path)
  pscontext_hash_before = Digest::SHA256.hexdigest(pscontext_original)
  expected_pscontext_hash = specifications.fetch(pscontext_relative).fetch("input_sha256")
  assert(pscontext_hash_before == expected_pscontext_hash,
         "product/pscontext.c original hash differs from its pinned adapter input")
  assert_rejected("source hash mismatch") do
    NextstepWindowServerSourceAdapters.apply(
      pscontext_relative, pscontext_original + "/* changed */\n", specifications)
  end
  pscontext_staged, pscontext_receipt = NextstepWindowServerSourceAdapters.apply(
    pscontext_relative, pscontext_original, specifications)
  repeated_staged, repeated_receipt = NextstepWindowServerSourceAdapters.apply(
    pscontext_relative, pscontext_original, specifications)
  assert(pscontext_receipt && pscontext_receipt == repeated_receipt &&
         pscontext_staged == repeated_staged,
         "product/pscontext.c adapter output is not reproducible")
  assert(pscontext_receipt.fetch("input_sha256") == pscontext_hash_before &&
         Digest::SHA256.hexdigest(pscontext_staged) ==
           pscontext_receipt.fetch("output_sha256"),
         "product/pscontext.c adapter receipt does not match source/output bytes")
  assert(Digest::SHA256.file(pscontext_path).hexdigest == pscontext_hash_before,
         "product/pscontext.c original source changed during adaptation")
end

puts "source adapter tests pass: exact hash, one replacement, unlisted passthrough, and pinned compatibility outputs"
