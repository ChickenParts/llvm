#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "json"
require "open3"
require "optparse"
require "rbconfig"
require "tmpdir"

options = {}
OptionParser.new do |parser|
  parser.on("--provenance-script PATH") { |value| options[:provenance_script] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--kernel-root PATH") { |value| options[:kernel_root] = value }
  parser.on("--public-include-root PATH") { |value| options[:public_include_root] = value }
  parser.on("--compiler-include-root PATH") { |value| options[:compiler_include_root] = value }
  parser.on("--sdk-root PATH") { |value| options[:sdk_root] = value }
  parser.on("--toolchain PATH") { |value| options[:toolchain] = value }
  parser.on("--source-adapters PATH") { |value| options[:source_adapters] = value }
  parser.on("--source-adapter-script PATH") { |value| options[:source_adapter_script] = value }
  parser.on("--assembly-translator-script PATH") { |value| options[:assembly_translator_script] = value }
  parser.on("--stage-script PATH") { |value| options[:stage_script] = value }
  parser.on("--link-script PATH") { |value| options[:link_script] = value }
end.parse!

def run_provenance(options, stage_script, assembly_translator_script, output_path)
  command = [RbConfig.ruby, options.fetch(:provenance_script)]
  %i[manifest source_root startup_root kernel_root public_include_root
     compiler_include_root sdk_root toolchain source_adapters
     source_adapter_script].each do |key|
    command.concat(["--#{key.to_s.tr("_", "-")}", options.fetch(key)])
  end
  command.concat(["--stage-script", stage_script,
                  "--assembly-translator-script", assembly_translator_script,
                  "--link-script", options.fetch(:link_script),
                  "--output", output_path])
  output, status = Open3.capture2e(*command)
  abort "provenance command failed (#{status.exitstatus}):\n#{output}" unless status.success?
  JSON.parse(File.read(output_path))
end

Dir.mktmpdir("nextstep-windowserver-provenance-test-") do |directory|
  changed_script = File.join(directory, "stage_sources.rb")
  changed_translator = File.join(directory, "translate_asm.rb")
  changed_link_script = File.join(directory, "link_server.rb")
  original_stage_bytes = File.binread(options.fetch(:stage_script))
  original_translator_bytes = File.binread(options.fetch(:assembly_translator_script))
  original_link_bytes = File.binread(options.fetch(:link_script))
  File.binwrite(changed_script, original_stage_bytes)
  File.binwrite(changed_translator, original_translator_bytes)
  File.binwrite(changed_link_script, original_link_bytes)
  options[:link_script] = changed_link_script
  original = run_provenance(options, changed_script, changed_translator,
                            File.join(directory, "original.json"))

  # Keep both temporary paths identical. This mutation changes only the staging
  # script bytes, so the fingerprint check cannot pass due to path differences.
  File.binwrite(changed_script, original_stage_bytes + "\n# identity mutation\n")
  changed_stage = run_provenance(options, changed_script, changed_translator,
                                 File.join(directory, "changed-stage.json"))
  original_stage_hash = original.dig("staging", "stage_script", "sha256")
  changed_stage_hash = changed_stage.dig("staging", "stage_script", "sha256")
  abort "provenance omitted the staging script hash" unless original_stage_hash
  abort "staging script content change did not change its recorded hash" if
    original_stage_hash == changed_stage_hash
  abort "staging script content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_stage.fetch("fingerprint_sha256")

  File.binwrite(changed_script, original_stage_bytes)
  File.binwrite(changed_translator,
                original_translator_bytes + "\n# identity mutation\n")
  changed_translator_payload = run_provenance(
    options, changed_script, changed_translator,
    File.join(directory, "changed-translator.json")
  )
  original_translator_hash = original.dig("output_only_adapters", "assembly_translator", "sha256")
  changed_translator_hash = changed_translator_payload.dig(
    "output_only_adapters", "assembly_translator", "sha256"
  )
  abort "provenance omitted the assembly translator hash" unless original_translator_hash
  abort "translator content change did not change its recorded hash" if
    original_translator_hash == changed_translator_hash
  abort "translator content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_translator_payload.fetch("fingerprint_sha256")

  File.binwrite(changed_script, original_stage_bytes)
  File.binwrite(changed_translator, original_translator_bytes)
  File.binwrite(changed_link_script, original_link_bytes + "\n# identity mutation\n")
  changed_link_payload = run_provenance(
    options, changed_script, changed_translator,
    File.join(directory, "changed-link.json")
  )
  original_link_hash = original.dig("product_link", "script", "sha256")
  changed_link_hash = changed_link_payload.dig("product_link", "script", "sha256")
  abort "provenance omitted the PS link helper hash" unless original_link_hash
  abort "link helper content change did not change its recorded hash" if
    original_link_hash == changed_link_hash
  abort "link helper content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_link_payload.fetch("fingerprint_sha256")
end

puts "provenance identity test passes: staging, assembly translator, and PS link helper bytes change the build fingerprint at stable paths"
