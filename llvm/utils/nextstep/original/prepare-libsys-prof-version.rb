#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reproduce the archived library `vers_string -l PRODUCT` output in the build tree.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require_relative 'check-libsys-existing-prof-archive'

Checker = LibsysExistingProfileArchiveCheck

def stage_version(group, source_root, output_root, output_dir, manifest_path)
  manifest = Checker.parse_manifest(manifest_path)
  project = manifest.fetch('projects').fetch(group)
  Checker.reject_symlink_components!(source_root, 'archived source root')
  source_root = File.realpath(source_root)
  output_dir = File.expand_path(output_dir)
  source_name = { 'libm' => 'libm', 'objc' => 'objc', 'db' => 'db' }.fetch(group)
  version_path = File.join(output_dir, "#{source_name}_vers.c")
  receipt_path = File.join(output_dir, "#{source_name}_vers-receipt.json")
  Checker.validate_output_paths!(output_root, version_path, receipt_path, [source_root, __dir__])

  script_path = File.join(source_root, manifest.fetch('version_script').fetch('path'))
  Checker.reject_symlink_components!(script_path, 'version recipe')
  script_sha = Digest::SHA256.file(script_path).hexdigest
  unless script_sha == Checker::VERSION_SCRIPT_SHA256 && script_sha == manifest.fetch('version_script').fetch('sha256')
    raise Checker::Failure, 'archived vers_string source differs from the reviewed library -l recipe'
  end

  user = ENV['USER']
  if user.nil? || user.empty?
    user, stderr, status = Open3.capture3({ 'LC_ALL' => 'C' }, 'whoami')
    raise Checker::Failure, "whoami failed: #{stderr}" unless status.success?
    user = user.strip
  end
  date, stderr, status = Open3.capture3('date')
  raise Checker::Failure, "date failed: #{stderr}" unless status.success?
  date = date.strip
  source = Checker.render_version_source(project: project.fetch('directory'),
    program: project.fetch('program'), user: user, date: date,
    flags: project.fetch('version_flags'))
  record = {
    'format' => 'NeXT vers_string -l library output receipt v1',
    'command' => "vers_string #{project.fetch('version_flags')} #{project.fetch('program')}",
    'helper_path' => File.realpath(__FILE__),
    'helper_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
    'script_path' => File.realpath(script_path), 'script_sha256' => script_sha,
    'project' => project.fetch('directory'), 'program' => project.fetch('program'),
    'version_flags' => project.fetch('version_flags'), 'user' => user,
    'build_date' => date, 'source_path' => version_path,
    'source_sha256' => Digest::SHA256.hexdigest(source),
    'manifest_path' => manifest.fetch('manifest_path'),
    'manifest_sha256' => manifest.fetch('manifest_sha256')
  }
  FileUtils.mkdir_p(output_dir)
  Checker.validate_output_paths!(output_root, version_path, receipt_path, [source_root, __dir__])
  Checker.safe_write(version_path, source)
  Checker.safe_write(receipt_path, JSON.pretty_generate(record) + "\n")
  puts "Staged original #{project.fetch('version_flags')} version source: #{version_path}"
  puts "Receipt: #{receipt_path}"
end

options = {}
OptionParser.new do |parser|
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--output-root DIR') { |value| options[:output_root] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--self-test') { options[:self_test] = true }
end.parse!

begin
  if options.delete(:self_test)
    raise Checker::Failure, 'unexpected arguments' unless ARGV.empty?
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-existing-prof-manifest.txt'))
    manifest.fetch('projects').each do |group, project|
      raise Checker::Failure, "#{group} profile version mode changed" unless project.fetch('version_flags') == '-l'
    end
    puts 'libsys PROF version helper self-test passed'
  else
    required = %i[group source_root output_root output_dir manifest]
    required.each { |key| raise Checker::Failure, "missing --#{key.to_s.tr('_', '-')}" unless options[key] }
    raise Checker::Failure, 'unexpected arguments' unless ARGV.empty?
    stage_version(options.fetch(:group), options.fetch(:source_root), options.fetch(:output_root),
      options.fetch(:output_dir), options.fetch(:manifest))
  end
rescue Checker::Failure => error
  warn "libsys PROF version generation failed: #{error.message}"
  exit 1
end
