#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require_relative "translate_asm"

class CompatStartupError < StandardError; end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def within?(path, root)
  Pathname.new(path).relative_path_from(Pathname.new(root)).to_s != ".." &&
    !Pathname.new(path).relative_path_from(Pathname.new(root)).to_s.start_with?("../")
rescue ArgumentError
  false
end

def atomic_write(path, contents)
  temporary = "#{path}.tmp-#{Process.pid}"
  File.binwrite(temporary, contents)
  File.rename(temporary, path)
ensure
  FileUtils.rm_f(temporary) if temporary
end

options = {}
OptionParser.new do |parser|
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
  parser.on("--clang PATH") { |value| options[:clang] = value }
  parser.on("--sysroot PATH") { |value| options[:sysroot] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
  parser.on("--report PATH") { |value| options[:report] = value }
  parser.on("--allowed-output-root PATH") { |value| options[:allowed_output_root] = value }
  parser.on("--allow-drop-stabs", "Explicitly omit the seven pinned crt0.s STABS records") do
    options[:allow_drop_stabs] = true
  end
end.parse!

begin
  startup_root = File.realpath(options.fetch(:startup_root))
  manifest_path = File.realpath(options.fetch(:manifest))
  pinned_manifest_path = File.realpath(options.fetch(:pinned_manifest))
  allowed_output_root = File.realpath(options.fetch(:allowed_output_root, "/mnt/build/llvm"))
  manifest = JSON.parse(File.read(manifest_path))
  pinned_manifest = JSON.parse(File.read(pinned_manifest_path))

  live_startup = manifest.fetch("startup_source_manifest")
  pinned_startup = pinned_manifest.fetch("startup_source_manifest")
  unless live_startup == pinned_startup
    raise CompatStartupError, "generated manifest startup pins differ from the checked-in manifest"
  end
  unless File.realpath(live_startup.fetch("root")) == startup_root
    raise CompatStartupError, "startup root differs from the checked-in startup manifest"
  end

  input = File.realpath(File.join(startup_root, "crt0.s"))
  expected_input = File.join(startup_root, "crt0.s")
  unless input == expected_input
    raise CompatStartupError, "crt0.s resolves through an unexpected path"
  end
  expected_sha = pinned_startup.fetch("files").fetch("crt0.s")
  actual_sha = sha256(input)
  unless actual_sha == expected_sha
    raise CompatStartupError,
          "pinned crt0.s hash changed: expected #{expected_sha}, got #{actual_sha}"
  end

  source = File.binread(input)
  if source.include?("_compat_init")
    raise CompatStartupError, "pinned startup source already contains the compatibility hook"
  end
  unless options.fetch(:allow_drop_stabs, false)
    raise CompatStartupError, "startup STABS omission requires explicit --allow-drop-stabs"
  end

  clang = File.realpath(options.fetch(:clang))
  sysroot = File.realpath(options.fetch(:sysroot))
  translator_path = File.realpath(File.join(__dir__, "translate_asm.rb"))
  preprocessor_command = [clang, "--target=m68k-next-nextstep", "--sysroot=#{sysroot}",
                          "-mcpu=M68020", "-m68881", "-DCRT0", "-DPOSTSCRIPT",
                          "-DASSEMBLER", "-E", "-P", "-x", "assembler-with-cpp", input]
  preprocessed_source, preprocessor_stderr, preprocessor_status = Open3.capture3(*preprocessor_command)
  unless preprocessor_status.success?
    raise CompatStartupError,
          "pinned startup preprocessing failed (#{preprocessor_status.exitstatus}): #{preprocessor_stderr}"
  end

  original_stabs = source.lines.each_with_index.filter_map do |line, index|
    record = line.sub(/\|[^\r\n]*/, "").strip
    { "line" => index + 1, "record" => record } if record.match?(/\A\.stabs?\b/i)
  end
  preprocessed_stabs = preprocessed_source.lines.filter_map do |line|
    record = line.sub(/\|[^\r\n]*/, "").strip
    record if record.match?(/\A\.stabs?\b/i)
  end
  unless original_stabs.length == 7 && original_stabs.map { |item| item.fetch("record") } == preprocessed_stabs
    raise CompatStartupError, "preprocessing changed the seven pinned startup STABS records"
  end

  callback = /^(\s*jsr\s+a0@\s*\|\s*\(\*mach_init_routine\)\(\)\s*)$/i
  callback_count = preprocessed_source.lines.count { |line| line.match?(callback) }
  unless callback_count == 1
    raise CompatStartupError, "expected one preprocessed Mach initializer callback, found #{callback_count}"
  end
  hook = "\tjbsr _compat_init | restore original legacy Mach port-set initialization\n"
  inserted_source = preprocessed_source.lines.flat_map do |line|
    line.match?(callback) ? [line, hook] : [line]
  end.join
  raise CompatStartupError, "startup hook insertion did not change source bytes" if inserted_source == preprocessed_source

  translation = NextstepAssemblyTranslation.translate_text(
    inserted_source,
    allow_drop_stabs: true
  )
  translated_dropped_records = translation.dropped_debug_records
  unless translated_dropped_records.length == 7 && translation.adapter_counts.fetch("stabs_dropped", 0) == 7
    raise CompatStartupError,
          "expected exactly seven hash-pinned crt0.s STABS records, found #{translated_dropped_records.length}"
  end
  unless translated_dropped_records.map { |item| item.fetch("record") } ==
         original_stabs.map { |item| item.fetch("record") }
    raise CompatStartupError, "assembly translation did not omit the exact seven source-pinned STABS records"
  end
  dropped_records = original_stabs
  output_contents = translation.output.gsub(
    /^(\s*\.section __TEXT,__fvmlib_init([01]))\s*$/
  ) do
    "#{Regexp.last_match(1)}\n.balign 4"
  end
  section_alignment_count = output_contents.scan(/^\.balign 4$/).length
  unless translation.adapter_counts.fetch("fvmlib_init_sections_normalized", 0) == 2 &&
         section_alignment_count == 2
    raise CompatStartupError, "expected two aligned empty __fvmlib_init boundary sections"
  end
  long_branch_targets = %w[__init_shlibs _compat_init _main _exit]
  long_branch_counts = Hash.new(0)
  output_contents = output_contents.lines.map do |line|
    if (match = line.match(/^(\s*)bsr\.w (#{long_branch_targets.join('|')})\s*$/))
      long_branch_counts[match[2]] += 1
      "#{match[1]}bsr.l #{match[2]}\n"
    else
      line
    end
  end.join
  unless long_branch_counts == long_branch_targets.to_h { |target| [target, 1] }
    raise CompatStartupError, "startup long-branch sites differ from the four source-pinned jbsr calls"
  end
  translated_lines = output_contents.lines
  translated_callback = translated_lines.index { |line| line.match?(/\A[ \t]*jsr \(%a0\)/) }
  translated_hook = translated_lines.index { |line| line.match?(/\A[ \t]*bsr\.l _compat_init\s*\z/) }
  translated_cthread = translated_lines.index do |line|
    line.match?(/\A[ \t]*tst\.l __cthread_init_routine\s*\z/)
  end
  translated_main = translated_lines.index { |line| line.match?(/\A[ \t]*bsr\.l _main\s*\z/) }
  unless translated_callback && translated_hook && translated_cthread && translated_main &&
         translated_callback < translated_hook && translated_hook < translated_cthread &&
         translated_hook < translated_main
    raise CompatStartupError, "translated startup does not preserve the reviewed initializer call order"
  end

  output_path = File.expand_path(options.fetch(:output))
  report_path = File.expand_path(options.fetch(:report))
  [output_path, report_path].each do |path|
    if within?(path, startup_root)
      raise CompatStartupError, "startup adapter output overlaps the read-only source tree"
    end
    unless within?(path, allowed_output_root)
      raise CompatStartupError, "startup adapter output must be below #{allowed_output_root}"
    end
  end
  if output_path == report_path
    raise CompatStartupError, "startup output and receipt paths must differ"
  end

  FileUtils.mkdir_p(File.dirname(output_path))
  FileUtils.mkdir_p(File.dirname(report_path))
  output_parent = File.realpath(File.dirname(output_path))
  report_parent = File.realpath(File.dirname(report_path))
  output_path = File.join(output_parent, File.basename(output_path))
  report_path = File.join(report_parent, File.basename(report_path))
  [output_path, report_path].each do |path|
    unless within?(path, allowed_output_root) && !within?(path, startup_root)
      raise CompatStartupError, "startup adapter output traverses an unsafe path"
    end
  end

  receipt = {
    "format" => "NeXT legacy Mach port startup adapter receipt v1",
    "source" => { "path" => input, "sha256" => actual_sha },
    "manifest" => { "path" => manifest_path, "sha256" => sha256(manifest_path) },
    "pinned_manifest" => {
      "path" => pinned_manifest_path,
      "sha256" => sha256(pinned_manifest_path)
    },
    "translator" => {
      "path" => translator_path,
      "sha256" => sha256(translator_path)
    },
    "adaptation" => {
      "anchor" => "jsr a0@ (*mach_init_routine)()",
      "anchor_count" => callback_count,
      "inserted_instruction" => "jbsr _compat_init",
      "assembled_instruction" => "bsr.l _compat_init",
      "inserted_line" => output_contents.lines.index { |line| line.include?("bsr.l _compat_init") } + 1,
      "ordering" => "after non-null mach_init_routine callback; before cthread initialization and main",
      "null_callback_behavior" => "branch around mach callback and compatibility initializer together",
      "syntax_adapter_counts" => translation.adapter_counts,
      "long_branch_targets" => long_branch_counts,
      "aligned_fvmlib_boundary_sections" => section_alignment_count,
      "dropped_debug_records" => dropped_records,
      "debug_limit" => "seven legacy STABS records were explicitly omitted; no equivalent DWARF type/global records are claimed"
    },
    "preprocessor" => {
      "path" => clang,
      "sha256" => sha256(clang),
      "command" => preprocessor_command,
      "flags" => %w[-DCRT0 -DPOSTSCRIPT -DASSEMBLER],
      "output_sha256" => Digest::SHA256.hexdigest(preprocessed_source),
      "diagnostics" => preprocessor_stderr
    },
    "output" => {
      "path" => output_path,
      "sha256" => Digest::SHA256.hexdigest(output_contents)
    }
  }

  atomic_write(output_path, output_contents)
  atomic_write(report_path, JSON.pretty_generate(receipt) + "\n")
  puts "adapted pinned PS startup source: #{input} -> #{output_path}"
rescue CompatStartupError, KeyError, JSON::ParserError, Errno::ENOENT,
       NextstepAssemblyTranslation::UnsupportedSyntax => error
  warn "legacy Mach startup adaptation rejected: #{error.message}"
  exit 1
end
