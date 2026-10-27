#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "fileutils"
require "digest"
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
  parser.on("--libc-source-root PATH") { |value| options[:libc_source_root] = value }
  parser.on("--kernel-root PATH") { |value| options[:kernel_root] = value }
  parser.on("--public-include-root PATH") { |value| options[:public_include_root] = value }
  parser.on("--compiler-include-root PATH") { |value| options[:compiler_include_root] = value }
  parser.on("--sdk-root PATH") { |value| options[:sdk_root] = value }
  parser.on("--toolchain PATH") { |value| options[:toolchain] = value }
  parser.on("--psvm-bundle-script PATH") { |value| options[:psvm_bundle_script] = value }
  parser.on("--stage-script PATH") { |value| options[:stage_script] = value }
  parser.on("--link-script PATH") { |value| options[:link_script] = value }
end.parse!

def generate(options, stage_script, output, repairs = [])
  command = [RbConfig.ruby, options.fetch(:provenance_script),
             "--manifest", options.fetch(:manifest),
             "--source-root", options.fetch(:source_root),
             "--startup-root", options.fetch(:startup_root),
             "--libc-source-root", options.fetch(:libc_source_root),
             "--kernel-root", options.fetch(:kernel_root),
             "--public-include-root", options.fetch(:public_include_root),
             "--compiler-include-root", options.fetch(:compiler_include_root),
             "--sdk-root", options.fetch(:sdk_root),
             "--toolchain", options.fetch(:toolchain),
             "--psvm-bundle-script", options.fetch(:psvm_bundle_script),
             "--stage-script", stage_script,
             "--link-script", options.fetch(:link_script),
             "--output", output]
  repairs.each { |name| command.concat(["--approved-repair", name]) }
  stdout, stderr, status = Open3.capture3(*command)
  abort "provenance generation failed (#{status.exitstatus}):\n#{stdout}#{stderr}" unless status.success?

  [JSON.parse(File.read(output)), stdout.strip]
end

Dir.mktmpdir("nextstep-provenance-test-") do |directory|
  original, original_output = generate(
    options, options.fetch(:stage_script), File.join(directory, "original.json")
  )
  payload = original.reject { |key, _value| key == "fingerprint_sha256" }
  abort "provenance fingerprint does not cover the receipt payload" unless
    original.fetch("fingerprint_sha256") == Digest::SHA256.hexdigest(JSON.generate(payload))
  abort "provenance command output differs from stored fingerprint" unless
    original_output == original.fetch("fingerprint_sha256")
  abort "provenance still records source or startup adapters" if
    original.key?("output_only_adapters") || original.key?("legacy_mach_compatibility")
  abort "provenance does not state the byte-preservation policy" unless
    original.dig("consumer_source_policy", "c_headers_assembly") ==
      "original bytes staged unchanged; no source adapters, diagnostics, or assembly translator"

  startup_object = original.dig("startup_source", "pscrt0_object")
  expected_startup = File.join(File.realpath(options.fetch(:startup_root)), "pscrt0.o")
  manifest = JSON.parse(File.read(options.fetch(:manifest)))
  abort "provenance does not identify the original PS startup object" unless
    startup_object == { "path" => expected_startup,
                        "sha256" => manifest.dig("startup_source_manifest", "files", "pscrt0.o") }

  include_roots = original.fetch("include_roots")
  abort "original public headers were not provenance-pinned" unless
    include_roots.dig("original_public_headers", "root") ==
      File.realpath(options.fetch(:public_include_root))
  abort "original compiler headers were not provenance-pinned" unless
    include_roots.dig("original_compiler_headers", "root") ==
      File.realpath(options.fetch(:compiler_include_root))

  selected, = generate(options, options.fetch(:stage_script), File.join(directory, 'selected.json'), %w[cacheimpl fontshow])
  mappings = selected.fetch('approved_source_repairs').fetch('profiles')
  abort 'selected repairs missing from provenance' unless mappings.keys.sort == %w[cacheimpl fontshow]
  mappings.each do |name, mapping|
    abort "repair original is not manifest-pinned: #{name}" unless
      mapping.fetch('original_sha256') == manifest.fetch('tracked_inputs').fetch(mapping.fetch('source'))
  end
  abort 'repair selection did not change provenance fingerprint' if selected.fetch('fingerprint_sha256') == original.fetch('fingerprint_sha256')

  repeated, repeated_output = generate(
    options, options.fetch(:stage_script), File.join(directory, "repeated.json")
  )
  abort "unchanged input receipt is not deterministic" unless
    repeated.fetch("fingerprint_sha256") == original.fetch("fingerprint_sha256") &&
    repeated_output == original_output

  changed_stage = File.join(directory, "stage_sources.rb")
  File.binwrite(changed_stage, File.binread(options.fetch(:stage_script)) + "\n# changed stage helper\n")
  changed, = generate(options, changed_stage, File.join(directory, "changed.json"))
  abort "staging helper bytes do not affect the receipt fingerprint" if
    changed.fetch("fingerprint_sha256") == original.fetch("fingerprint_sha256")
end

puts "provenance tests pass: original startup/include inputs, no adapters, deterministic fingerprint"
