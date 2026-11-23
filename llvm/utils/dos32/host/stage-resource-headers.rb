#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'fileutils'
require 'json'

abort 'Usage: stage-resource-headers.rb RESOURCE_DIR DOS_RESOURCE_DIR OUTPUT_DIR' unless ARGV.length == 3

resource_dir = File.realpath(ARGV[0])
dos_resource_dir = ARGV[1].tr('/', '\\').upcase
output = File.expand_path(ARGV[2])
abort 'Expected an absolute DOS resource path' unless dos_resource_dir.match?(/\A[A-Z]:\\[^\r\n]*\z/)
abort "Output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
abort 'Stage headers outside the input resource tree' if output.start_with?("#{resource_dir}/")

dos_resource_dir = dos_resource_dir.sub(/\\+\z/, '')
drive = dos_resource_dir[0, 2]
headers = %w[include lib/dos32/include].flat_map do |relative_dir|
  # The Clang resource include directory can be a symlink in a build tree.
  directory = File.realpath(File.join(resource_dir, relative_dir))
  virtual_dir = "#{dos_resource_dir}\\#{relative_dir.tr('/', '\\')}"
  Dir.glob(File.join(directory, '**', '*')).filter_map do |path|
    next unless File.file?(path)

    relative_name = path.delete_prefix("#{directory}/").tr('/', '\\')
    ["#{virtual_dir}\\#{relative_name}".upcase, path]
  end
end.sort_by(&:first)

abort 'No staged resource headers found' if headers.empty?
abort 'Too many headers for the DOS short-name scheme' if headers.size > 999_999
headers.each_cons(2) do |first, second|
  abort "Case-insensitive header collision: #{first.first}" if first.first == second.first
end

payload = File.join(output, 'HDRS')
FileUtils.mkdir_p(payload)
roots = headers.map.with_index(1) do |(virtual_name, source), index|
  short_name = format('H%06d.HDR', index)
  FileUtils.copy_file(source, File.join(payload, short_name))
  { 'type' => 'file', 'name' => virtual_name,
    'external-contents' => "#{drive}\\HDRS\\#{short_name}" }
end

overlay = { 'version' => 0, 'case-sensitive' => false, 'use-external-names' => false,
            'redirecting-with' => 'fallthrough', 'roots' => roots }
File.write(File.join(output, 'HDRS.OVL'), JSON.generate(overlay) + "\n")
puts "Staged #{roots.size} headers and HDRS.OVL in #{output}"
