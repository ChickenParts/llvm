#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reproduce the archived `vers_string -l libc` output in the build tree.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

VERS_STRING_SHA256 =
  '60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106'

def render_version_source(project:, user:, date:)
  revision = project.split('-').last
  raise "project name has no version suffix: #{project}" if revision == project

  "static const char SGS_VERS[160] = \"@(#)LIBRARY:libc  PROJECT:#{project}  " \
    "DEVELOPER:#{user}  BUILT:#{date}\\n\";\n"
end

def self_test!
  actual = render_version_source(project: 'libc-34.1', user: 'builder',
                                 date: 'Sat Oct 10 12:00:00 UTC 2026')
  expected = "static const char SGS_VERS[160] = \"@(#)LIBRARY:libc  PROJECT:libc-34.1  " \
    "DEVELOPER:builder  BUILT:Sat Oct 10 12:00:00 UTC 2026\\n\";\n"
  raise 'archived vers_string -l output self-test mismatch' unless actual == expected
  puts 'original libc vers_string self-test passed'
end

def stage(libc_root, version_script, output_dir)
  libc_root = File.realpath(libc_root)
  version_script = File.realpath(version_script)
  actual_script_sha = Digest::SHA256.file(version_script).hexdigest
  raise "archived vers_string source changed: #{actual_script_sha}" unless
    actual_script_sha == VERS_STRING_SHA256

  project = File.basename(File.dirname(libc_root))
  revision = project.split('-').last
  raise "project name has no version suffix: #{project}" if revision == project
  user = ENV['USER']
  if user.nil? || user.empty?
    user, stderr, status = Open3.capture3({ 'LC_ALL' => 'C' }, 'whoami')
    raise "whoami failed: #{stderr}" unless status.success?
    user = user.strip
  end
  date, stderr, status = Open3.capture3('date')
  raise "date failed: #{stderr}" unless status.success?
  date = date.strip
  source = render_version_source(project: project, user: user, date: date)

  FileUtils.mkdir_p(output_dir)
  source_path = File.join(output_dir, 'libc_vers.c')
  File.binwrite(source_path, source)
  record = {
    'format' => 'NeXT vers_string -l output receipt v1',
    'command' => 'vers_string -l libc',
    'helper_path' => File.realpath(__FILE__),
    'helper_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
    'script_path' => version_script,
    'script_sha256' => actual_script_sha,
    'project' => project,
    'revision' => revision,
    'user' => user,
    'build_date' => date,
    'source_path' => source_path,
    'source_sha256' => Digest::SHA256.hexdigest(source)
  }
  receipt_path = File.join(output_dir, 'receipt.json')
  File.write(receipt_path, JSON.pretty_generate(record) + "\n")
  puts "Staged original libc version source: #{source_path}"
  puts "Receipt: #{receipt_path}"
end

options = {}
OptionParser.new do |parser|
  parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
  parser.on('--version-script PATH') { |value| options[:version_script] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--self-test') { options[:self_test] = true }
end.parse!

if options[:self_test]
  self_test!
else
  abort 'usage: prepare-libc-static-version.rb --libc-root PATH --version-script PATH --output-dir PATH' unless
    options[:libc_root] && options[:version_script] && options[:output_dir]
  stage(options[:libc_root], options[:version_script], options[:output_dir])
end
