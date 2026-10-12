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
  parser.on("--psvm-bundle-script PATH") { |value| options[:psvm_bundle_script] = value }
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--libc-source-root PATH") { |value| options[:libc_source_root] = value }
  parser.on("--kernel-root PATH") { |value| options[:kernel_root] = value }
  parser.on("--public-include-root PATH") { |value| options[:public_include_root] = value }
  parser.on("--compiler-include-root PATH") { |value| options[:compiler_include_root] = value }
  parser.on("--sdk-root PATH") { |value| options[:sdk_root] = value }
  parser.on("--toolchain PATH") { |value| options[:toolchain] = value }
  parser.on("--source-adapters PATH") { |value| options[:source_adapters] = value }
  parser.on("--source-adapter-script PATH") { |value| options[:source_adapter_script] = value }
  parser.on("--assembly-translator-script PATH") { |value| options[:assembly_translator_script] = value }
  parser.on("--startup-adapter-script PATH") { |value| options[:startup_adapter_script] = value }
  parser.on("--compat-pin PATH") { |value| options[:compat_pin] = value }
  parser.on("--compat-state PATH") { |value| options[:compat_state] = value }
  parser.on("--stage-script PATH") { |value| options[:stage_script] = value }
  parser.on("--link-script PATH") { |value| options[:link_script] = value }
end.parse!

def run_provenance(options, stage_script, assembly_translator_script,
                   psvm_bundle_script, output_path)
  command = [RbConfig.ruby, options.fetch(:provenance_script)]
  %i[manifest source_root startup_root libc_source_root kernel_root public_include_root
     compiler_include_root sdk_root toolchain source_adapters
     source_adapter_script startup_adapter_script compat_pin compat_state].each do |key|
    command.concat(["--#{key.to_s.tr("_", "-")}", options.fetch(key)])
  end
  command.concat(["--stage-script", stage_script,
                  "--assembly-translator-script", assembly_translator_script,
                  "--psvm-bundle-script", psvm_bundle_script,
                  "--link-script", options.fetch(:link_script),
                  "--output", output_path])
  output, status = Open3.capture2e(*command)
  abort "provenance command failed (#{status.exitstatus}):\n#{output}" unless status.success?
  JSON.parse(File.read(output_path))
end

Dir.mktmpdir("nextstep-windowserver-provenance-test-") do |directory|
  changed_script = File.join(directory, "stage_sources.rb")
  changed_translator = File.join(directory, "translate_asm.rb")
  changed_bundle_script = File.join(directory, "stage_psvm_bundle.rb")
  changed_link_script = File.join(directory, "link_server.rb")
  changed_startup_adapter = File.join(directory, "prepare_compat_startup.rb")
  changed_state_adapter = File.join(directory, "legacy_mach_port_state.c")
  changed_source_adapters = File.join(directory, "source-patches.json")
  original_stage_bytes = File.binread(options.fetch(:stage_script))
  original_translator_bytes = File.binread(options.fetch(:assembly_translator_script))
  original_bundle_script_bytes = File.binread(options.fetch(:psvm_bundle_script))
  original_link_bytes = File.binread(options.fetch(:link_script))
  original_startup_adapter_bytes = File.binread(options.fetch(:startup_adapter_script))
  original_state_adapter_bytes = File.binread(options.fetch(:compat_state))
  original_source_adapters_bytes = File.binread(options.fetch(:source_adapters))
  File.binwrite(changed_script, original_stage_bytes)
  File.binwrite(changed_translator, original_translator_bytes)
  File.binwrite(changed_bundle_script, original_bundle_script_bytes)
  File.binwrite(changed_link_script, original_link_bytes)
  File.binwrite(changed_startup_adapter, original_startup_adapter_bytes)
  File.binwrite(changed_state_adapter, original_state_adapter_bytes)
  File.binwrite(changed_source_adapters, original_source_adapters_bytes)
  options[:link_script] = changed_link_script
  options[:startup_adapter_script] = changed_startup_adapter
  options[:compat_state] = changed_state_adapter
  options[:source_adapters] = changed_source_adapters
  original = run_provenance(options, changed_script, changed_translator,
                            changed_bundle_script,
                            File.join(directory, "original.json"))

  # Keep both temporary paths identical. This mutation changes only the staging
  # script bytes, so the fingerprint check cannot pass due to path differences.
  File.binwrite(changed_script, original_stage_bytes + "\n# identity mutation\n")
  changed_stage = run_provenance(options, changed_script, changed_translator,
                                 changed_bundle_script,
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
    options, changed_script, changed_translator, changed_bundle_script,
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

  File.binwrite(changed_translator, original_translator_bytes)
  File.binwrite(changed_source_adapters,
                original_source_adapters_bytes + "\n/* identity mutation */\n")
  changed_source_adapters_payload = run_provenance(
    options, changed_script, changed_translator, changed_bundle_script,
    File.join(directory, "changed-source-adapters.json")
  )
  original_source_adapters_hash = original.dig(
    "output_only_adapters", "source_patches", "sha256"
  )
  changed_source_adapters_hash = changed_source_adapters_payload.dig(
    "output_only_adapters", "source_patches", "sha256"
  )
  abort "provenance omitted the selected source-adapter map hash" unless
    original_source_adapters_hash
  abort "source-adapter map content change did not change its recorded hash" if
    original_source_adapters_hash == changed_source_adapters_hash
  abort "source-adapter map content change did not change build identity" if
    original.fetch("fingerprint_sha256") ==
      changed_source_adapters_payload.fetch("fingerprint_sha256")

  File.binwrite(changed_source_adapters, original_source_adapters_bytes)
  File.binwrite(changed_script, original_stage_bytes)
  File.binwrite(changed_link_script, original_link_bytes + "\n# identity mutation\n")
  changed_link_payload = run_provenance(
    options, changed_script, changed_translator, changed_bundle_script,
    File.join(directory, "changed-link.json")
  )
  original_link_hash = original.dig("product_link", "script", "sha256")
  changed_link_hash = changed_link_payload.dig("product_link", "script", "sha256")
  abort "provenance omitted the PS link helper hash" unless original_link_hash
  abort "link helper content change did not change its recorded hash" if
    original_link_hash == changed_link_hash
  abort "link helper content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_link_payload.fetch("fingerprint_sha256")

  File.binwrite(changed_link_script, original_link_bytes)
  File.binwrite(changed_startup_adapter,
                original_startup_adapter_bytes + "\n# identity mutation\n")
  changed_startup_payload = run_provenance(
    options, changed_script, changed_translator, changed_bundle_script,
    File.join(directory, "changed-startup-adapter.json")
  )
  abort "provenance omitted the startup adapter hash" unless
    original.dig("legacy_mach_compatibility", "startup_adapter", "sha256")
  abort "startup adapter content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_startup_payload.fetch("fingerprint_sha256")

  File.binwrite(changed_startup_adapter, original_startup_adapter_bytes)
  File.binwrite(changed_state_adapter,
                original_state_adapter_bytes + "\n/* identity mutation */\n")
  changed_state_payload = run_provenance(
    options, changed_script, changed_translator, changed_bundle_script,
    File.join(directory, "changed-state-adapter.json")
  )
  abort "provenance omitted the private state adapter hash" unless
    original.dig("legacy_mach_compatibility", "private_state_adapter", "sha256")
  abort "private state adapter content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_state_payload.fetch("fingerprint_sha256")

  File.binwrite(changed_state_adapter, original_state_adapter_bytes)
  File.binwrite(changed_bundle_script,
                original_bundle_script_bytes + "\n# identity mutation\n")
  changed_bundle_payload = run_provenance(
    options, changed_script, changed_translator, changed_bundle_script,
    File.join(directory, "changed-psvm-bundle.json")
  )
  original_bundle_hash = original.dig("psvm_bundle", "script", "sha256")
  changed_bundle_hash = changed_bundle_payload.dig("psvm_bundle", "script", "sha256")
  abort "provenance omitted the PS.VM bundle helper hash" unless original_bundle_hash
  abort "bundle helper content change did not change its recorded hash" if
    original_bundle_hash == changed_bundle_hash
  abort "bundle helper content change did not change build identity" if
    original.fetch("fingerprint_sha256") == changed_bundle_payload.fetch("fingerprint_sha256")
end

puts "provenance identity test passes: staging, assembly translator, source adapters, PS link and bundle helpers, startup adapter, and private state adapter bytes change the build fingerprint at stable paths"
