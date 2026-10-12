#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "pathname"
require "rbconfig"
require "tmpdir"
require_relative "source_adapters"
require_relative "translate_asm"

options = {}
OptionParser.new do |parser|
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
  parser.on("--source-adapters PATH") { |value| options[:source_adapters] = value }
  parser.on("--stage NAME") { |value| options[:stage] = value }
  parser.on("--destination PATH") { |value| options[:destination] = value }
  parser.on("--allowed-output-root PATH") { |value| options[:allowed_output_root] = value }
  parser.on("--csh PATH") { |value| options[:csh] = value }
end.parse!

def inside?(root, path)
  path == root || path.start_with?("#{root}#{File::SEPARATOR}")
end

def resolved_prospective_path(path)
  lexical = File.expand_path(path)
  existing = lexical
  suffix = []
  until File.exist?(existing) || File.symlink?(existing)
    parent = File.dirname(existing)
    raise "cannot resolve output path #{lexical}" if parent == existing

    suffix.unshift(File.basename(existing))
    existing = parent
  end
  resolved = File.realpath(existing)
  suffix.each { |component| resolved = File.join(resolved, component) }
  [lexical, resolved]
end

def checked_source_path(root, relative)
  path = Pathname.new(relative)
  raise "absolute source path is forbidden: #{relative}" if path.absolute?
  raise "source path traversal is forbidden: #{relative}" if path.each_filename.any? { |part| part == ".." }

  resolved = File.realpath(File.join(root, relative))
  raise "source path escapes original tree: #{relative} -> #{resolved}" unless inside?(root, resolved)

  resolved
end

def checked_output_path(root, relative)
  path = Pathname.new(relative)
  raise "absolute staged path is forbidden: #{relative}" if path.absolute?
  raise "staged path traversal is forbidden: #{relative}" if path.each_filename.any? { |part| part == ".." }

  output = File.join(root, relative)
  cursor = root
  path.each_filename do |component|
    cursor = File.join(cursor, component)
    raise "symlink in staged output path: #{cursor}" if File.symlink?(cursor)
  end
  output
end

def copy_if_different(source_root, source_relative, destination_root, destination_relative,
                      source_adapters: {}, adapter_receipts: nil)
  source = checked_source_path(source_root, source_relative)
  destination = checked_output_path(destination_root, destination_relative)
  raise "missing source input #{source}" unless File.file?(source)

  original_contents = File.binread(source)
  staged_contents, adapter_receipt = NextstepWindowServerSourceAdapters.apply(
    source_relative, original_contents, source_adapters)
  adapter_receipts << adapter_receipt if adapter_receipt && adapter_receipts

  FileUtils.mkdir_p(File.dirname(destination))
  return if File.file?(destination) && File.binread(destination) == staged_contents

  File.binwrite(destination, staged_contents)
end

def translate_assembly(source_root, source_relative, destination_root, destination_relative,
                       manifest, translation_receipts:)
  source = checked_source_path(source_root, source_relative)
  output = checked_output_path(destination_root, destination_relative)
  report_relative = "#{destination_relative}.translation.json"
  report_path = checked_output_path(destination_root, report_relative)
  allow_drop_stabs = NextstepAssemblyTranslation::STABS_DROP_UNITS.include?(source_relative)
  translator = File.realpath(File.join(__dir__, "translate_asm.rb"))
  command = [RbConfig.ruby, translator,
             "--input", source,
             "--output", output,
             "--report", report_path]
  command << "--allow-drop-stabs" if allow_drop_stabs
  stdout, status = Open3.capture2e(*command)
  abort "assembly translation failed for #{source_relative}:\n#{stdout}" unless status.success?

  report = JSON.parse(File.read(report_path))
  source_sha = Digest::SHA256.file(source).hexdigest
  output_sha = Digest::SHA256.file(output).hexdigest
  expected_source_sha = manifest.fetch("tracked_inputs").fetch(source_relative)
  abort "assembly translator source hash mismatch for #{source_relative}" unless
    source_sha == expected_source_sha && report.fetch("source_sha256") == expected_source_sha
  abort "assembly translator selected unexpected source #{report.fetch("source_relative")}" unless
    report.fetch("source_relative") == source_relative
  abort "assembly translator output hash mismatch for #{source_relative}" unless
    output_sha == report.fetch("output_sha256")
  if allow_drop_stabs
    abort "expected exactly two dropped STABS records for #{source_relative}" unless
      report.fetch("dropped_debug_records").length == 2 &&
      report.fetch("debug_limit").fetch("count") == 2
  else
    abort "unexpected debug loss for #{source_relative}" unless
      report.fetch("dropped_debug_records").empty? && report.fetch("debug_limit").nil?
  end

  translation_receipts << {
    "source_relative" => source_relative,
    "staged_relative" => destination_relative,
    "report_relative" => report_relative,
    "allow_drop_stabs" => allow_drop_stabs,
    "source_sha256" => source_sha,
    "output_sha256" => output_sha,
    "adapter_counts" => report.fetch("adapter_counts"),
    "dropped_debug_records" => report.fetch("dropped_debug_records"),
    "debug_limit" => report.fetch("debug_limit")
  }
  [destination_relative, report_relative]
rescue JSON::ParserError, KeyError => error
  abort "invalid assembly translation receipt for #{source_relative}: #{error.message}"
end

source_root = File.realpath(options.fetch(:source_root))
startup_root = File.realpath(options.fetch(:startup_root))
manifest_path = File.realpath(options.fetch(:manifest))
pinned_manifest_path = File.realpath(options.fetch(:pinned_manifest))
source_adapter_path = File.realpath(options.fetch(:source_adapters))
manifest = JSON.parse(File.read(manifest_path))
source_adapters = JSON.parse(File.read(source_adapter_path))
stage = options.fetch(:stage)
abort "unknown stage #{stage}" unless %w[DEVELOP EXPORT].include?(stage)

allowed_root = File.realpath(options.fetch(:allowed_output_root, "/mnt/build/llvm"))
destination_lexical, destination_resolved = resolved_prospective_path(options.fetch(:destination))
abort "destination traverses a symlink: #{destination_lexical}" unless
  destination_lexical == destination_resolved
abort "destination must be a dedicated directory below #{allowed_root}" unless
  inside?(allowed_root, destination_resolved) && destination_resolved != allowed_root
abort "destination overlaps original source tree: #{destination_resolved}" if
  inside?(source_root, destination_resolved) || inside?(destination_resolved, source_root)

# Rebuild and verify the complete source manifest before creating any output.
Dir.glob(File.join(source_root, "**", "*"), File::FNM_DOTMATCH).each do |path|
  next unless File.symlink?(path)

  target = File.realpath(path)
  abort "source symlink escapes original tree: #{path} -> #{target}" unless inside?(source_root, target)
end
Dir.mktmpdir("nextstep-windowserver-stage-manifest-") do |temporary_root|
  rebuilt_manifest = File.join(temporary_root, "source-manifest.json")
  stdout, status = Open3.capture2e(
    RbConfig.ruby, File.join(__dir__, "manifest.rb"),
    "--source-root", source_root,
    "--startup-root", startup_root,
    "--verify", pinned_manifest_path,
    "--output", rebuilt_manifest
  )
  abort "source manifest revalidation failed:\n#{stdout}" unless status.success?
  abort "staging manifest differs from revalidated source inventory" unless
    JSON.parse(File.read(rebuilt_manifest)) == manifest
end

FileUtils.mkdir_p(destination_resolved)
destination = File.realpath(destination_resolved)
abort "destination resolved unexpectedly: #{destination}" unless destination == destination_resolved

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

generated_status = []
staged_c = []
staged_asm = []
staged_files = []
source_adapter_receipts = []
assembly_translation_receipts = []

manifest.fetch("packages").each do |package_record|
  package = package_record.fetch("package")
  package_destination = checked_output_path(destination, package)

  package_record.fetch("sources").fetch(stage).each do |source_name|
    relative_output = File.join(package, source_name)
    copy_if_different(source_root, relative_output, destination, relative_output,
                      source_adapters: source_adapters,
                      adapter_receipts: source_adapter_receipts)
    staged_c << relative_output
    staged_files << relative_output
  end

  package_record.fetch("assembly_sources").each do |source_name|
    source_relative = File.join(package, source_name)
    relative_output = File.join(package, source_name.sub(/\.s\z/, ".S"))
    output_relative, report_relative = translate_assembly(
      source_root, source_relative, destination, relative_output, manifest,
      translation_receipts: assembly_translation_receipts
    )
    staged_asm << relative_output
    staged_files.concat([output_relative, report_relative])
  end

  copied_headers = package_record.fetch("headers").dup
  package_record.fetch("operator_generators").each do |generator|
    basename = File.basename(generator.fetch("header"))
    copied_headers << basename unless copied_headers.include?(basename)
  end
  copied_headers.uniq.each do |header_name|
    relative_output = File.join(package, header_name)
    copy_if_different(source_root, relative_output, destination, relative_output,
                      source_adapters: source_adapters,
                      adapter_receipts: source_adapter_receipts)
    staged_files << relative_output
  end

  package_record.fetch("operator_generators").each do |generator|
    header_relative = File.join(package, File.basename(generator.fetch("header")))
    header = checked_output_path(destination, header_relative)
    script = checked_source_path(source_root, generator.fetch("generator_script"))
    generated_outputs = [generator.fetch("postscript_output"),
                         *generator.fetch("operator_outputs")]
    generated_outputs.each do |relative|
      if File.file?(checked_source_path(source_root, relative))
        copy_if_different(source_root, relative, destination, relative)
        staged_files << relative
      end
    end

    if options[:csh]
      stdout, stderr, status = Open3.capture3(options[:csh], "-f", script, header,
                                               chdir: package_destination)
      unless status.success?
        abort "host generator failed for #{generator.fetch("header")} (#{status.exitstatus}):\n#{stdout}#{stderr}"
      end
      missing = generated_outputs.reject do |relative|
        File.file?(checked_output_path(destination, relative))
      end
      abort "host generator omitted declared output(s): #{missing.join(", ")}" unless missing.empty?
      generated_status << {
        "header" => generator.fetch("header"),
        "status" => "executed",
        "outputs" => generated_outputs.to_h do |relative|
          [relative, sha256(checked_output_path(destination, relative))]
        end
      }
    else
      missing = generated_outputs.reject do |relative|
        File.file?(checked_output_path(destination, relative))
      end
      generated_status << {
        "header" => generator.fetch("header"),
        "status" => "unsupported-host-runtime",
        "runtime" => "csh",
        "existing_output_hashes" => generated_outputs.select do |relative|
          File.file?(checked_output_path(destination, relative))
        end.to_h do |relative|
          [relative, sha256(checked_output_path(destination, relative))]
        end,
        "missing_outputs" => missing
      }
    end
  end
end

manifest.fetch("psvm").fetch("inputs").each do |relative|
  output_relative = File.join("psvm", relative)
  copy_if_different(source_root, relative, destination, output_relative)
  staged_files << output_relative
end

status_relative = "stage-status.json"
status_path = checked_output_path(destination, status_relative)
status = {
  "stage" => stage,
  "host_generator_runtime" => options[:csh] ? File.realpath(options[:csh]) : nil,
  "host_generators" => generated_status,
  "output_only_source_adapters" => source_adapter_receipts,
  "assembly_translations" => assembly_translation_receipts,
  "staged_c_sources" => staged_c,
  "staged_assembly_sources" => staged_asm,
  "staged_file_count" => staged_files.uniq.size,
  "psvm" => {
    "status" => "not-accepted-guest-runner-available",
    "guest_runner" => "available",
    "accepted" => false,
    "reason" => "no generated PS.VM has completed independent guest acceptance",
    "target_executable" => "DEVELOP-$(OBJTAG)/PS",
    "runs_target_postscript" => true
  }
}
File.write(status_path, JSON.pretty_generate(status) + "\n")
if options[:csh]
  puts "staged #{stage}: #{staged_c.size} C units, #{staged_asm.size} assembly units; " \
       "#{generated_status.count { |item| item.fetch("status") == "executed" }} host generators executed"
else
  puts "UNSUPPORTED host generator runtime: csh is absent; staged #{stage} with " \
       "#{staged_c.size} C units, #{staged_asm.size} assembly units, " \
       "#{source_adapter_receipts.size} output-only source adapters and pinned generated inputs"
end
