#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "optparse"

options = {}
OptionParser.new do |parser|
  parser.on("--base-adapters PATH") { |value| options[:base] = value }
  parser.on("--diagnostic-patches PATH") do |value|
    (options[:diagnostics] ||= []) << value
  end
  parser.on("--output PATH") { |value| options[:output] = value }
end.parse!

abort "usage: compose_source_adapters.rb --base-adapters PATH [--diagnostic-patches PATH ...] --output PATH" unless
  options[:base] && options[:output]

base_bytes = File.binread(options.fetch(:base))
output_bytes = base_bytes

unless options.fetch(:diagnostics, []).empty?
  base = JSON.parse(base_bytes)
  options.fetch(:diagnostics).each do |diagnostic_path|
    diagnostic_patches = JSON.parse(File.binread(diagnostic_path))
    diagnostic_patches.each do |relative_path, diagnostic|
      diagnostic_id = diagnostic.fetch("id")
      diagnostic_hash = diagnostic.fetch("input_sha256")
      diagnostic_replacements = diagnostic.fetch("replacements")
      raise "invalid diagnostic adapter id for #{relative_path}" unless diagnostic_id.is_a?(String) && !diagnostic_id.empty?
      raise "invalid diagnostic input hash for #{relative_path}" unless diagnostic_hash.match?(/\A[0-9a-f]{64}\z/)
      raise "diagnostic adapter has no replacements for #{relative_path}" unless
        diagnostic_replacements.is_a?(Array) && !diagnostic_replacements.empty?

      diagnostic_replacements.each do |replacement|
        before = replacement.fetch("before")
        after = replacement.fetch("after")
        raise "empty diagnostic replacement source for #{relative_path}" unless
          before.is_a?(String) && !before.empty?
        raise "invalid diagnostic replacement output for #{relative_path}" unless after.is_a?(String)
      end

      if base.key?(relative_path)
        combined = base.fetch(relative_path)
        unless combined.fetch("input_sha256") == diagnostic_hash
          raise "diagnostic input hash disagrees with base adapter for #{relative_path}"
        end
        replacements = combined.fetch("replacements") + diagnostic_replacements
        before_strings = replacements.map { |replacement| replacement.fetch("before") }
        if before_strings.uniq.length != before_strings.length
          raise "duplicate adapter replacement source for #{relative_path}"
        end
        combined["id"] = "#{combined.fetch("id")}+#{diagnostic_id}"
        combined["replacements"] = replacements
      else
        base[relative_path] = diagnostic
      end
    end
  end
  output_bytes = JSON.pretty_generate(base) + "\n"
end

output_path = File.expand_path(options.fetch(:output))
FileUtils.mkdir_p(File.dirname(output_path))
File.binwrite(output_path, output_bytes) unless
  File.file?(output_path) && File.binread(output_path) == output_bytes
puts Digest::SHA256.hexdigest(output_bytes)
