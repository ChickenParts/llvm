#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'json'
require 'optparse'

options = { paths: [], directories: [] }
OptionParser.new do |parser|
  parser.banner = 'Usage: validate-provider-outputs.rb --root DIR [--path FILE] [--directory DIR] [--objects-json FILE]'
  parser.on('--root DIR') { |value| options[:root] = value }
  parser.on('--path FILE') { |value| options[:paths] << value }
  parser.on('--directory DIR') { |value| options[:directories] << value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
end.parse!
abort 'expected --root DIR' unless options[:root]
abort 'unexpected arguments' unless ARGV.empty?
abort 'expected at least one output path' if
  options[:paths].empty? && options[:directories].empty? && !options[:objects_json]

root = File.expand_path(options.fetch(:root))
abort "output root is not a directory: #{root}" unless File.directory?(root)

def validate_output_path(root, path, kind)
  expanded = File.expand_path(path)
  unless expanded == root || expanded.start_with?(root + File::SEPARATOR)
    abort "provider output is outside its build root: #{expanded}"
  end

  relative = expanded == root ? [] : expanded.delete_prefix(root + File::SEPARATOR).split(File::SEPARATOR)
  cursor = root
  relative.each_with_index do |component, index|
    cursor = File.join(cursor, component)
    final = index == relative.length - 1
    begin
      stat = File.lstat(cursor)
    rescue Errno::ENOENT
      break
    end

    abort "provider output contains symlink component: #{cursor}" if stat.symlink?
    if final
      if kind == :directory
        abort "provider output directory is not a directory: #{cursor}" unless stat.directory?
      else
        abort "provider output is not a regular file: #{cursor}" unless stat.file?
        abort "provider output is hard-linked (link count #{stat.nlink}): #{cursor}" if stat.nlink > 1
      end
    elsif !stat.directory?
      abort "provider output parent is not a directory: #{cursor}"
    end
  end
end

options.fetch(:directories).each do |path|
  validate_output_path(root, path, :directory)
end
options.fetch(:paths).each do |path|
  validate_output_path(root, path, :file)
end

if options[:objects_json]
  object_json = File.expand_path(options.fetch(:objects_json))
  validate_output_path(root, object_json, :file)
  begin
    object_paths = JSON.parse(File.read(object_json)).fetch('object_paths')
  rescue Errno::ENOENT, JSON::ParserError, KeyError, TypeError => error
    abort "invalid provider object paths file #{object_json}: #{error.message}"
  end
  unless object_paths.is_a?(Array) && object_paths.all? { |path| path.is_a?(String) }
    abort "invalid provider object paths in #{object_json}: expected an array of paths"
  end
  object_paths.each { |path| validate_output_path(root, path, :file) }
end

puts "Validated #{options[:paths].length + options[:directories].length} declared provider output paths and #{options[:objects_json] ? object_paths.length : 0} generated object paths"
