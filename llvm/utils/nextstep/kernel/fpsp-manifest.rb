#!/usr/bin/env ruby
# Pin the exact original FPSP converter inputs selected by the literal SA list.
# The archived Makefile is parsed as data and is never executed.
require 'digest'
require 'json'

def fail!(message)
  warn message
  exit 1
end

source_arg, mode, manifest_arg = ARGV
unless source_arg && %w[--output --verify].include?(mode) && manifest_arg && ARGV.length == 3
  fail!('usage: fpsp-manifest.rb SOURCE (--output|--verify) MANIFEST')
end

begin
  source = File.realpath(source_arg)
rescue SystemCallError => error
  fail!("cannot resolve FPSP source directory: #{error.message}")
end
fail!('FPSP source must be a directory') unless File.directory?(source)

manifest = File.expand_path(manifest_arg)
allowed_output_root = File.realpath('/mnt/build/llvm')
begin
  manifest_parent = File.realpath(File.dirname(manifest))
rescue SystemCallError => error
  fail!("cannot resolve FPSP manifest directory: #{error.message}")
end
manifest = File.join(manifest_parent, File.basename(manifest))
unless manifest_parent.start_with?(allowed_output_root + '/')
  fail!('FPSP manifest must be below /mnt/build/llvm')
end
if manifest == source || manifest.start_with?(source + '/') ||
   source.start_with?(manifest_parent + '/')
  fail!('FPSP manifest output overlaps the original source tree')
end
fail!('FPSP manifest output is a symlink') if File.symlink?(manifest)

def source_file(source, name)
  path = File.join(source, name)
  fail!("missing original FPSP input: #{name}") unless File.file?(path) && !File.symlink?(path)
  real = File.realpath(path)
  fail!("FPSP input escapes source tree: #{name}") unless real.start_with?(source + '/')
  path
end

makefile = source_file(source, 'Makefile')
converter = source_file(source, 'conv.c')
fpsp_source = source_file(source, 'fpsp.sa')
makefile_text = File.binread(makefile)
sa_assignments = makefile_text.lines.select { |line| line.match?(/\ASA[ \t]*=/) }
fail!('expected exactly one literal SA assignment in original FPSP Makefile') unless sa_assignments.length == 1
match = /\ASA[ \t]*=[ \t]*(.*?)[ \t]*(?:\r?\n)?\z/.match(sa_assignments.first)
fail!('FPSP SA assignment must be one literal line') unless match
selected_sa = match[1].split(/[ \t]+/).reject(&:empty?)
fail!('original FPSP SA list is empty') if selected_sa.empty?
fail!('FPSP SA list contains duplicate entries') unless selected_sa.uniq == selected_sa
unless selected_sa.all? { |name| name.match?(/\A[A-Za-z0-9_][A-Za-z0-9_.-]*\.sa\z/) }
  fail!('FPSP SA list contains a nonliteral or unsafe source name')
end
fail!('fpsp.sa must remain separate from the literal SA object list') if selected_sa.include?('fpsp.sa')

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
inputs = {
  'Makefile' => sha256.call(makefile),
  'conv.c' => sha256.call(converter),
  'fpsp.sa' => sha256.call(fpsp_source)
}
selected_sa.each do |name|
  inputs[name] = sha256.call(source_file(source, name))
end
manifest_data = {
  'format' => 'next-original-fpsp-source-v1',
  'sa' => selected_sa,
  'sha256' => inputs
}

case mode
when '--output'
  fail!('refusing to replace an existing FPSP manifest') if File.exist?(manifest)
  File.write(manifest, JSON.pretty_generate(manifest_data) + "\n")
  puts "Pinned original FPSP converter inputs and #{selected_sa.length} literal SA source(s)"
when '--verify'
  fail!('FPSP source manifest is missing') unless File.file?(manifest)
  begin
    recorded = JSON.parse(File.read(manifest))
  rescue JSON::ParserError => error
    fail!("invalid FPSP source manifest: #{error.message}")
  end
  fail!('original FPSP inputs differ from the pinned manifest') unless recorded == manifest_data
  puts "Original FPSP Makefile, converter, fpsp.sa, and #{selected_sa.length} selected SA source(s) verified"
end
