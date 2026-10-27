#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run against a configured build directory; this test builds only CSU targets.
require 'open3'
require 'digest'

build = ARGV.fetch(0)
toolchain = ARGV.fetch(1)
def run(*args)
  out, status = Open3.capture2e(*args)
  abort "#{args.join(' ')} failed:\n#{out}" unless status.success?
  out
end
ordinary = File.join(build, 'libc-34.1-native-csu/crt0.raw.o')
raw = File.join(build, 'libc-34.1-native-csu/pscrt0.raw.o')
run('ninja', '-C', build, '-j2', 'nextstep-original-libc-csu-relocatable')
before = Digest::SHA256.file(ordinary).hexdigest
all = run('ninja', '-C', build, '-t', 'query', 'all')
abort 'PostScript target is in default build' if all.include?('nextstep-original-libc-postscript-csu-relocatable')
run('ninja', '-C', build, '-j2', 'nextstep-original-libc-postscript-csu-relocatable')
abort 'ordinary CSU changed' unless Digest::SHA256.file(ordinary).hexdigest == before
pp = File.read(File.join(build, 'libc-34.1-native-csu/pscrt0.pp.s'))
abort 'PostScript preprocessing retained objc startup call' if pp.match?(/\b(?:jsr|jbsr)\s+__objcInit\b/)
expected = %w[__init_shlibs _mach_init_routine __cthread_init_routine _main _exit]
positions = expected.map { |symbol| pp.index(symbol, pp.index("\nstart:")) }
abort 'preprocessed startup order differs' unless positions.all? && positions == positions.sort
symbols = run(File.join(toolchain, 'bin/llvm-nm'), '-m', raw)
abort 'init_shlibs is not defined' unless symbols.match?(/__TEXT,__text\).*__init_shlibs/)
abort 'missing start symbol' unless symbols.match?(/__TEXT,__text\).*start/)
graph = run('ninja', '-C', build, '-t', 'query', 'libc-34.1-native-csu/pscrt0.raw.o')
abort 'init_shlibs object is not a file dependency' unless graph.match?(/^    .*init_shlibs\.c\.obj$/)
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
%w[2a 3e 4e 56 5e].zip(%w[bsr.l jsr jsr bsr.l bsr.l]).each do |address, instruction|
  abort "missing #{instruction} at #{address}" unless disassembly.match?(/^\s*#{address}:.*\b#{Regexp.escape(instruction)}\b/)
end
puts 'PostScript CSU target and startup relocations verified'

