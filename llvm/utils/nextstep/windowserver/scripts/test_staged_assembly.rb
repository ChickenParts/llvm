#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
require "optparse"
require_relative "translate_asm"

options = {}
OptionParser.new do |parser|
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--stage-dir PATH") { |value| options[:stage_dir] = value }
end.parse!

source_root = File.realpath(options.fetch(:source_root))
manifest = JSON.parse(File.read(options.fetch(:manifest)))
stage_dir = File.realpath(options.fetch(:stage_dir))
stage_status = JSON.parse(File.read(File.join(stage_dir, "stage-status.json")))

expected_units = manifest.fetch("packages").flat_map do |package|
  package.fetch("assembly_sources").map { |name| "#{package.fetch("package")}/#{name}" }
end
expected_staged = expected_units.map { |relative| relative.sub(/\.s\z/, ".S") }
unless stage_status.fetch("staged_assembly_sources") == expected_staged
  abort "stage status does not list the manifest's translated assembly outputs"
end

translations = stage_status.fetch("assembly_translations")
unless translations.map { |item| item.fetch("source_relative") } == expected_units
  abort "stage status does not contain one translation receipt per pinned assembly source"
end

expected_units.each do |source_relative|
  source = File.join(source_root, source_relative)
  staged_relative = source_relative.sub(/\.s\z/, ".S")
  staged = File.join(stage_dir, staged_relative)
  report_relative = "#{staged_relative}.translation.json"
  report_path = File.join(stage_dir, report_relative)
  report = JSON.parse(File.read(report_path))
  source_bytes = File.binread(source)
  expected_input_sha = manifest.fetch("tracked_inputs").fetch(source_relative)
  input_sha = Digest::SHA256.hexdigest(source_bytes)
  abort "pinned source identity changed for #{source_relative}" unless input_sha == expected_input_sha

  allow_drop_stabs = NextstepAssemblyTranslation::STABS_DROP_UNITS.include?(source_relative)
  pinned_relative, pinned_sha = NextstepAssemblyTranslation.verify_pinned_source!(source, source_bytes)
  abort "translator resolved an unexpected input for #{source_relative}" unless pinned_relative == source_relative
  translated = NextstepAssemblyTranslation.translate_text(
    source_bytes, allow_drop_stabs: allow_drop_stabs
  )
  NextstepAssemblyTranslation.validate_stabs_policy!(
    source_relative, translated, allow_drop_stabs: allow_drop_stabs
  )
  staged_bytes = File.binread(staged)
  staged_sha = Digest::SHA256.hexdigest(staged_bytes)
  abort "staged .S is not the translator output for #{source_relative}" unless staged_bytes == translated.output
  abort "translation report source identity mismatch for #{source_relative}" unless
    report.fetch("source_relative") == source_relative &&
    report.fetch("source_sha256") == pinned_sha
  abort "translation report output identity mismatch for #{source_relative}" unless
    report.fetch("output_sha256") == staged_sha
  abort "translation report dropped the wrong debug records for #{source_relative}" unless
    report.fetch("dropped_debug_records") == translated.dropped_debug_records
  abort "translation report has an unexpected STABS policy for #{source_relative}" unless
    report.fetch("debug_limit") == (translated.dropped_debug_records.empty? ? nil : {
      "kind" => "legacy STABS records omitted; no equivalent DWARF records were generated",
      "count" => translated.dropped_debug_records.length,
      "source_lines" => translated.dropped_debug_records.map { |record| record.fetch("line") },
      "records" => translated.dropped_debug_records.map { |record| record.fetch("record") }
    })

  receipt = translations.find { |item| item.fetch("source_relative") == source_relative }
  unless receipt.fetch("staged_relative") == staged_relative &&
         receipt.fetch("report_relative") == report_relative &&
         receipt.fetch("allow_drop_stabs") == allow_drop_stabs &&
         receipt.fetch("source_sha256") == pinned_sha &&
         receipt.fetch("output_sha256") == staged_sha &&
         receipt.fetch("adapter_counts") == translated.adapter_counts &&
         receipt.fetch("dropped_debug_records") == translated.dropped_debug_records
    abort "stage status translation receipt mismatch for #{source_relative}"
  end
end

puts "staged assembly translation tests pass: #{expected_units.length} pinned units and per-file reports verified"
