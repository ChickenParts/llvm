#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Inspect artifacts already built by the CSU test target.
require 'open3'

build = ARGV.fetch(0)
toolchain = ARGV.fetch(1)
def run(*args)
  out, status = Open3.capture2e(*args)
  abort "#{args.join(' ')} failed:\n#{out}" unless status.success?
  out
end
raw = File.join(build, 'libc-34.1-native-csu/pscrt0.raw.o')
ordinary = File.join(build, 'libc-34.1-native-csu/crt0.raw.o')
%w[all nextstep-original-libc-csu-relocatable].each do |target|
  graph = run('ninja', '-C', build, '-t', 'graph', target)
  abort "#{target} graph includes PostScript CSU" if
    graph.include?('pscrt0') || graph.include?('nextstep-original-libc-postscript-csu')
end
graph = run('ninja', '-C', build, '-t', 'graph', 'nextstep-original-libc-postscript-csu-relocatable')
abort 'PostScript graph lacks init_shlibs object' unless graph.include?('init_shlibs.c.obj')
inputs = run('ninja', '-C', build, '-t', 'query', 'libc-34.1-native-csu/pscrt0.raw.o')
abort 'init_shlibs object is not a file dependency' unless inputs.match?(/^    .*init_shlibs\.c\.obj$/)
pp = File.read(File.join(build, 'libc-34.1-native-csu/pscrt0.pp.s'))
ordinary_pp = File.read(File.join(build, 'libc-34.1-native-csu/crt0.pp.s'))
abort 'ordinary preprocessing lost objc startup call' unless ordinary_pp.match?(/\bjbsr\s+__objcInit\b/)
ordinary_relocs = run(File.join(toolchain, 'bin/llvm-objdump'), '--macho', '--reloc', ordinary)
abort 'ordinary object lost objc relocation' unless ordinary_relocs.include?('__objcInit')
abort 'PostScript preprocessing retained objc startup call' if pp.match?(/\b(?:jsr|jbsr)\s+__objcInit\b/)
expected = %w[__init_shlibs _mach_init_routine __cthread_init_routine _main _exit]
positions = expected.map { |symbol| pp.index(symbol, pp.index("\nstart:")) }
abort 'preprocessed startup order differs' unless positions.all? && positions == positions.sort
symbols = run(File.join(toolchain, 'bin/llvm-nm'), '-m', raw)
abort 'init_shlibs is not defined' unless symbols.match?(/__TEXT,__text\).*__init_shlibs/)
abort 'missing start symbol' unless symbols.match?(/__TEXT,__text\).*start/)
relocs = run(File.join(toolchain, 'bin/llvm-objdump'), '--macho', '--reloc', raw)
abort 'PostScript object has objc relocation' if relocs.include?('__objcInit')
%w[_mach_init_routine __cthread_init_routine __init_shlibs _main _exit].each do |symbol|
  abort "missing #{symbol} relocation" unless relocs.include?(symbol)
end
addresses = expected.map do |symbol|
  line = relocs.lines.find { |entry| entry.end_with?(" #{symbol}\n") }
  line && line.split.first.to_i(16)
end
abort 'startup relocation order differs' unless addresses.all? && addresses == addresses.sort
disassembly = run(File.join(toolchain, 'bin/llvm-objdump'), '--macho', '--disassemble', raw)
startup = disassembly.split("eprol:", 2).first
calls = startup.lines.filter_map do |line|
  match = line.match(/^\s*[0-9a-f]+:.*\t(bsr\.l|jsr)\b/)
  match && match[1]
end
abort "unexpected startup call sequence: #{calls.inspect}" unless
  calls == %w[bsr.l jsr jsr bsr.l bsr.l]
puts 'PostScript CSU target and startup relocations verified'

