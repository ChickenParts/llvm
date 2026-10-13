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

options = {}
OptionParser.new do |parser|
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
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

def copy_if_different(source_root, source_relative, destination_root, destination_relative)
  source = checked_source_path(source_root, source_relative)
  destination = checked_output_path(destination_root, destination_relative)
  raise "missing source input #{source}" unless File.file?(source)

  original_contents = File.binread(source)
  FileUtils.mkdir_p(File.dirname(destination))
  return if File.file?(destination) && File.binread(destination) == original_contents

  File.binwrite(destination, original_contents)
end

source_root = File.realpath(options.fetch(:source_root))
startup_root = File.realpath(options.fetch(:startup_root))
manifest_path = File.realpath(options.fetch(:manifest))
pinned_manifest_path = File.realpath(options.fetch(:pinned_manifest))
manifest = JSON.parse(File.read(manifest_path))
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
staged_original_inputs = []

record_original_input = lambda do |source_relative, staged_relative|
  source = checked_source_path(source_root, source_relative)
  staged = checked_output_path(destination, staged_relative)
  source_hash = sha256(source)
  staged_hash = sha256(staged)
  abort "staged original input differs from source: #{source_relative}" unless
    source_hash == staged_hash
  staged_original_inputs << {
    "source_relative" => source_relative,
    "staged_relative" => staged_relative,
    "sha256" => source_hash
  }
end

manifest.fetch("packages").each do |package_record|
  package = package_record.fetch("package")
  package_destination = checked_output_path(destination, package)

  package_record.fetch("sources").fetch(stage).each do |source_name|
    relative_output = File.join(package, source_name)
    copy_if_different(source_root, relative_output, destination, relative_output)
    record_original_input.call(relative_output, relative_output)
    staged_c << relative_output
    staged_files << relative_output
  end

  package_record.fetch("assembly_sources").each do |source_name|
    source_relative = File.join(package, source_name)
    relative_output = File.join(package, source_name)
    copy_if_different(source_root, source_relative, destination, relative_output)
    record_original_input.call(source_relative, relative_output)
    obsolete_paths = [
      checked_output_path(destination, "#{relative_output.sub(/\.s\z/, ".S")}"),
      checked_output_path(destination, "#{relative_output.sub(/\.s\z/, ".S")}.translation.json")
    ]
    obsolete_paths.each { |path| FileUtils.rm_f(path) }
    staged_asm << relative_output
    staged_files << relative_output
  end

  copied_headers = package_record.fetch("headers").dup
  package_record.fetch("operator_generators").each do |generator|
    basename = File.basename(generator.fetch("header"))
    copied_headers << basename unless copied_headers.include?(basename)
  end
  copied_headers.uniq.each do |header_name|
    relative_output = File.join(package, header_name)
    copy_if_different(source_root, relative_output, destination, relative_output)
    record_original_input.call(relative_output, relative_output)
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
  record_original_input.call(relative, output_relative)
  staged_files << output_relative
end

status_relative = "stage-status.json"
status_path = checked_output_path(destination, status_relative)
status = {
  "stage" => stage,
  "host_generator_runtime" => options[:csh] ? File.realpath(options[:csh]) : nil,
  "host_generators" => generated_status,
  "staged_c_sources" => staged_c,
  "staged_assembly_sources" => staged_asm,
  "staged_original_inputs" => staged_original_inputs,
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
       "#{staged_c.size} C units and #{staged_asm.size} byte-identical assembly units, " \
       "plus pinned generated inputs"
end
