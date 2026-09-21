#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

options = { modes: %w[ir c-O0 c-O2] }
parser = OptionParser.new do |p|
  p.banner = 'Usage: ruby run.rb --llc PATH --clang PATH --linker PATH --as PATH --objcopy PATH --nm PATH --simh PATH --output DIR'
  %w[llc clang linker as objcopy nm simh output].each do |key|
    p.on("--#{key} PATH") { |value| options[key.to_sym] = File.expand_path(value) }
  end
  p.on('--modes LIST', Array, 'Comma-separated ir,c-O0,c-O2 (default: all)') { |value| options[:modes] = value }
  p.on('--lld', 'Pass --image-base=0 to an LLD linker') { options[:lld] = true }
end
parser.parse!
abort parser.to_s unless ARGV.empty?
abort 'Unknown or empty mode list' if options[:modes].empty? || (options[:modes] - %w[ir c-O0 c-O2]).any?
required = %i[linker as objcopy nm simh output]
required << :llc if options[:modes].include?('ir')
required << :clang if options[:modes].any? { |mode| mode.start_with?('c-') }
missing = required.reject { |key| options[key] }
abort "Missing options: #{missing.join(', ')}\n#{parser}" unless missing.empty?
abort 'Output directory must not already exist' if File.exist?(options[:output])
FileUtils.mkdir_p(options[:output])
root = File.expand_path(__dir__)
identity = lambda do |path|
  { path: path, sha256: Digest::SHA256.file(path).hexdigest, mtime: File.mtime(path).utc.to_s }
end
manifest = {
  options: options,
  tools: required.reject { |key| key == :output }.to_h { |key| [key, identity.call(options[key])] },
  inputs: %w[probe.ll probe.c wrapper.s run.rb].map { |name| identity.call(File.join(root, name)) }
}
File.write(File.join(options[:output], 'identities.json'), JSON.pretty_generate(manifest) + "\n")

options[:modes].each do |mode|
  out = File.join(options[:output], mode)
  FileUtils.mkdir_p(out)
  run = lambda do |name, *args|
    text, status = Open3.capture2e(*args, chdir: out, stdin_data: '')
    File.write(File.join(out, name + '.log'), text)
    raise "#{mode}/#{name} failed: #{text}" unless status.success?
    text
  end
  results = { mode: mode, cases: [] }
  if mode == 'ir'
    run.call('compile', options[:llc], '-verify-machineinstrs', '-filetype=obj', File.join(root, 'probe.ll'), '-o', 'probe.o')
    run.call('assembly', options[:llc], '-verify-machineinstrs', File.join(root, 'probe.ll'), '-o', 'probe.s')
  else
    common = ['--target=vax-unknown-elf', '-' + mode.delete_prefix('c-'), '-ffreestanding', '-mllvm', '-verify-machineinstrs']
    macros = run.call('macros', options[:clang], '--target=vax-unknown-elf', '-dM', '-E', '-x', 'c', '/dev/null')
    results[:abi_macros] = macros.lines.grep(/__SIZEOF_|__BYTE_ORDER__|__ORDER_|__CHAR_BIT__|__vax|__VAX|__INTPTR_TYPE__|__UINTPTR_TYPE__|__SIZE_TYPE__|__PTRDIFF_TYPE__/).map(&:strip)
    run.call('compile', options[:clang], *common, '-c', File.join(root, 'probe.c'), '-o', 'probe.o')
    run.call('assembly', options[:clang], *common, '-S', File.join(root, 'probe.c'), '-o', 'probe.s')
  end
  [['positive', 14, '600DCAFE'], ['wrong-expectation-control', 15, '00000001']].each do |name, expected, sentinel|
    source = File.read(File.join(root, 'wrapper.s')).sub('cmpl %r0, $14', "cmpl %r0, $#{expected}")
    File.write(File.join(out, name + '.s'), source)
    run.call(name + '-as', options[:as], name + '.s', '-o', name + '.o')
    run.call(name + '-link', options[:linker], *(options[:lld] ? ['--image-base=0'] : []), '-Ttext=0x1000', '-e', '_start', name + '.o', 'probe.o', '-o', name + '.elf')
    run.call(name + '-binary', options[:objcopy], '-O', 'binary', name + '.elf', name + '.bin')
    symbols = run.call(name + '-symbols', options[:nm], '-n', name + '.elf')
    done = symbols.match(/^([0-9a-f]+) T done$/)[1]
    ini = "load -o #{name}.bin 1000\ndeposit psl 0\nbreak #{done}\ngo 1000\nexamine r0\nexamine r6\nexamine r10\nexamine sp\nexamine pc\nexamine 2000\nquit\n"
    File.write(File.join(out, name + '.ini'), ini)
    log = run.call(name + '-simh', options[:simh], name + '.ini')
    registers = log.scan(/^(R0|R6|R10|SP|PC|2000):\s+([0-9A-F]+)/).to_h
    raise "#{mode}/#{name}: final breakpoint not reached" unless log.include?('Breakpoint, PC:') && registers['PC'].to_i(16) == done.to_i(16)
    raise "#{mode}/#{name}: bad sentinel #{registers}" unless registers['R10'] == sentinel
    if name == 'positive'
      raise "#{mode}: preservation/memory failure #{registers}" unless registers.values_at('R0', 'R6', 'SP', '2000') == ['0000002A', '12345678', '00100000', '0000002A']
    else
      raise "#{mode}: wrong control result #{registers}" unless registers['R0'] == '0000000E'
    end
    results[:cases] << { name: name, pass: true, registers: registers, elf_sha256: Digest::SHA256.file(File.join(out, name + '.elf')).hexdigest }
  end
  File.write(File.join(out, 'results.json'), JSON.pretty_generate(results) + "\n")
  puts "#{mode}: positive PASS; wrong-expectation control rejected as expected"
end
