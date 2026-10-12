#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
require "optparse"
require "fileutils"

options = {}
OptionParser.new do |parser|
  parser.on("--input PATH") { |value| options[:input] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
  parser.on("--report PATH") { |value| options[:report] = value }
end.parse!

input = File.realpath(options.fetch(:input))
output = File.expand_path(options.fetch(:output))
report = File.expand_path(options.fetch(:report))
allowed_root = File.realpath("/mnt/build/llvm")
[output, report].each do |path|
  unless path.start_with?("#{allowed_root}/")
    abort "diagnostic startup output escapes #{allowed_root}: #{path}"
  end
end

source = File.binread(input)
lines = source.lines
hook = lines.each_index.select do |index|
  lines[index].match?(/\A\s*bsr\.l _compat_init\s*\z/)
end
abort "expected one adapted compatibility startup call" unless hook.length == 1
callback = lines.each_index.select do |index|
  index < hook[0] && lines[index].match?(/\A\s*jsr \(%a0\)\s*\z/)
end
labels = lines.each_index.select { |index| lines[index].match?(/\A1:\s*\z/) }
cthread = lines.each_index.select do |index|
  lines[index].match?(/\A\s*tst\.l __cthread_init_routine\s*\z/)
end
unless hook.length == 1 && callback.length == 1 && labels.length == 1 && cthread.length == 1 &&
       callback[0] < hook[0] && hook[0] < cthread[0] && cthread[0] < labels[0]
  abort "adapted startup diagnostic anchors differ from the pinned PS crt0 flow"
end

markers = %w[
  _nextstep_diag_mach_callback_returned
  _nextstep_diag_compat_entered
  _nextstep_diag_compat_returned
  _nextstep_diag_optional_mach_joined
]
unless markers.none? { |marker| source.include?(marker) }
  abort "adapted startup already contains one or more diagnostic markers"
end

instrumented = lines.each_with_index.flat_map do |line, index|
  additions = case index
              when callback[0]
                ["\tbsr.l #{markers[0]}\n"]
              when hook[0]
                ["\tbsr.l #{markers[1]}\n", line,
                 "\tbsr.l #{markers[2]}\n"]
              when labels[0]
                [line, "\tbsr.l #{markers[3]}\n"]
              else
                [line]
              end
  additions
end.join

FileUtils.mkdir_p(File.dirname(output))
FileUtils.mkdir_p(File.dirname(report))
File.binwrite(output, instrumented)
File.write(report, JSON.pretty_generate({
  "input" => input,
  "input_sha256" => Digest::SHA256.file(input).hexdigest,
  "output" => output,
  "output_sha256" => Digest::SHA256.hexdigest(instrumented),
  "callback_marker" => markers[0],
  "compat_enter_marker" => markers[1],
  "compat_return_marker" => markers[2],
  "optional_callback_join_marker" => markers[3],
  "ordering" => "callback return; compatibility call; cthread init; optional-callback join"
}) + "\n")
puts "instrumented isolated diagnostic startup: #{input} -> #{output}"
