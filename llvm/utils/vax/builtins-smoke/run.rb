#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

options = { modes: %w[O0 O2] }
parser = OptionParser.new do |p|
  p.banner = 'Usage: ruby run.rb --clang PATH --mc PATH --objcopy PATH --nm PATH --simh PATH --archive PATH --output DIR'
  %w[clang mc objcopy nm simh archive output].each do |key|
    p.on("--#{key} PATH") { |value| options[key.to_sym] = File.expand_path(value) }
  end
  p.on('--modes LIST', Array, 'Comma-separated O0,O2 (default: both)') { |value| options[:modes] = value }
end
parser.parse!
abort parser.to_s unless ARGV.empty?
abort 'Unknown or empty optimization mode list' if options[:modes].empty? || (options[:modes] - %w[O0 O2]).any?
required = %i[clang mc objcopy nm simh archive output]
missing = required.reject { |key| options[key] }
abort "Missing options: #{missing.join(', ')}\n#{parser}" unless missing.empty?
abort 'Output directory must not already exist' if File.exist?(options[:output])
FileUtils.mkdir_p(options[:output])

root = File.expand_path(__dir__)
resource_dir = File.expand_path('../..', File.dirname(options[:archive]))
identity = lambda do |path|
  { path: path, sha256: Digest::SHA256.file(path).hexdigest, mtime: File.mtime(path).utc.to_s }
end
manifest = {
  options: options,
  resource_dir: resource_dir,
  tools: required.reject { |key| %i[output archive].include?(key) }.to_h { |key| [key, identity.call(options[key])] },
  archive: identity.call(options[:archive]),
  inputs: %w[builtins.c wrapper.s run.rb].to_h { |name| [name, identity.call(File.join(root, name))] }
}
File.write(File.join(options[:output], 'identities.json'), JSON.pretty_generate(manifest) + "\n")

archive_symbols = lambda do
  text, status = Open3.capture2e(options[:nm], '--defined-only', options[:archive])
  File.write(File.join(options[:output], 'archive-symbols.log'), text)
  raise "nm archive failed: #{text}" unless status.success?
  text.lines.map { |line| line.split.last }.compact.reject { |symbol| symbol.end_with?(':') }
      .to_h { |symbol| [symbol, true] }
end.call
expected_archive_symbols = %w[
  __adddf3 __addsf3 __clzdi2 __clzsi2
  __cmpdf2 __eqdf2 __gedf2 __gtdf2 __ledf2 __ltdf2 __nedf2 __unorddf2
  __cmpsf2 __eqsf2 __gesf2 __gtsf2 __lesf2 __ltsf2 __nesf2 __unordsf2
  __ctzdi2 __ctzsi2 __divdc3 __divdf3 __divdi3 __divsc3 __divsf3 __extendsfdf2
  __fixdfdi __fixdfsi __fixsfdi __fixsfsi
  __fixunsdfdi __fixunsdfsi __fixunssfdi __fixunssfsi
  __floatdidf __floatdisf __floatsidf __floatsisf
  __floatundidf __floatundisf __floatunsidf __floatunsisf
  __fe_getround __fe_raise_inexact __moddi3 __muldc3 __muldf3 __muldi3 __mulsc3 __mulsf3
  __negdf2 __negsf2 __powidf2 __powisf2 __subdf3 __subsf3 __truncdfsf2
  __udivdi3 __udivmoddi4 __umoddi3
]
missing_archive_symbols = expected_archive_symbols.reject { |symbol| archive_symbols[symbol] }
unexpected_archive_symbols = archive_symbols.keys - expected_archive_symbols
unless missing_archive_symbols.empty? && unexpected_archive_symbols.empty?
  raise "archive symbol inventory mismatch: missing #{missing_archive_symbols.join(', ')}; " \
        "unexpected #{unexpected_archive_symbols.join(', ')}"
end

query, query_status = Open3.capture2e(options[:clang], "-resource-dir=#{resource_dir}",
                                     '--target=vax-unknown-none-elf',
                                     '--rtlib=compiler-rt', '-print-libgcc-file-name')
File.write(File.join(options[:output], 'runtime-query.log'), query)
queried_archive = File.expand_path(query.strip)
unless query_status.success? && queried_archive == options[:archive]
  raise "Clang selected #{queried_archive}, expected #{options[:archive]}"
end

options[:modes].each do |mode|
  out = File.join(options[:output], mode)
  FileUtils.mkdir_p(out)
  run = lambda do |name, *args|
    text, status = Open3.capture2e(*args, chdir: out)
    File.write(File.join(out, name + '.log'), text)
    raise "#{mode}/#{name} failed: #{text}" unless status.success?
    text
  end

  run.call('compile', options[:clang], '--target=vax-unknown-none-elf', "-#{mode}",
           '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-pic',
           '-fno-pie', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
           '-mllvm', '-verify-machineinstrs', '-c', File.join(root, 'builtins.c'), '-o', 'builtins.o')
  run.call('assembly', options[:clang], '--target=vax-unknown-none-elf', "-#{mode}",
           '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-pic',
           '-fno-pie', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
           '-mllvm', '-verify-machineinstrs', '-S', File.join(root, 'builtins.c'), '-o', 'builtins.s')
  unresolved = run.call('object-undefineds', options[:nm], '-u', 'builtins.o')
  required_object_symbols = %w[__muldi3 __divdi3 __udivdi3 __moddi3 __umoddi3
                               __mulsc3 __muldc3 __divsc3 __divdc3]
  missing_object_symbols = required_object_symbols.reject { |symbol| unresolved.match?(/\b#{Regexp.escape(symbol)}\b/) }
  raise "#{mode} caller did not exercise helpers: #{missing_object_symbols.join(', ')}" unless missing_object_symbols.empty?

  run.call('assemble-wrapper', options[:mc], '-triple=vax-unknown-none-elf',
           '-filetype=obj', File.join(root, 'wrapper.s'), '-o', 'wrapper.o')
  [['positive', 'cmpl %r0, $0', '0x600dcafe'],
   ['wrong-expectation-control', 'cmpl %r0, $1', '0x00000001']].each do |name, expected, sentinel|
    wrapper = File.read(File.join(root, 'wrapper.s')).sub('cmpl %r0, $0', expected)
    File.write(File.join(out, name + '.s'), wrapper)
    run.call(name + '-assemble-wrapper', options[:mc], '-triple=vax-unknown-none-elf',
             '-filetype=obj', name + '.s', '-o', name + '-wrapper.o')
    driver_args = ["-resource-dir=#{resource_dir}", '--target=vax-unknown-none-elf',
                   '--rtlib=compiler-rt', '-nostartfiles', '-nolibc',
                   '-fuse-ld=lld', '-Wl,--image-base=0', '-Wl,-Ttext=0x1000',
                   '-Wl,-e,_start', name + '-wrapper.o', 'builtins.o',
                   '-o', name + '.elf']
    link_plan, link_plan_status = Open3.capture2e(options[:clang], '-###', *driver_args, chdir: out)
    File.write(File.join(out, name + '-link-plan.log'), link_plan)
    raise "#{mode}/#{name}: Clang link plan failed: #{link_plan}" unless link_plan_status.success?
    unless link_plan.include?(options[:archive]) &&
           !link_plan.include?('-lgcc') && !link_plan.include?('crt0.o') &&
           !link_plan.include?('"-lc"')
      raise "#{mode}/#{name}: unexpected runtime/startup selection: #{link_plan}"
    end
    run.call(name + '-link-driver', options[:clang], *driver_args)
    run.call(name + '-binary', options[:objcopy], '-O', 'binary', name + '.elf', name + '.bin')
    symbols = run.call(name + '-symbols', options[:nm], '-n', name + '.elf')
    done = symbols.match(/^([0-9a-f]+) T done$/i)&.[](1)
    raise "#{mode}/#{name}: no done symbol in linked image" unless done
    ini = "load -o #{name}.bin 1000\ndeposit psl 0\nbreak #{done}\ngo 1000\nexamine r0\nexamine r6\nexamine r10\nexamine sp\nexamine pc\nquit\n"
    File.write(File.join(out, name + '.ini'), ini)
    log = run.call(name + '-simh', options[:simh], name + '.ini')
    registers = log.scan(/^(R0|R6|R10|SP|PC):\s+([0-9A-F]+)/i).to_h { |register, value| [register.upcase, value.upcase] }
    unless log.include?('Breakpoint, PC:') && registers['PC'].to_i(16) == done.to_i(16)
      raise "#{mode}/#{name}: final breakpoint not reached: #{registers}"
    end
    expected_r10 = sentinel.delete_prefix('0x').upcase.rjust(8, '0')
    raise "#{mode}/#{name}: unexpected R10 #{registers}" unless registers['R10'] == expected_r10
    if name == 'positive'
      expected_registers = { 'R0' => '00000000', 'R6' => '12345678', 'SP' => '00100000' }
      raise "#{mode}: builtin result/register/stack failure #{registers}" unless expected_registers.all? { |key, value| registers[key] == value }
    end
    puts "#{mode}/#{name}: PASS #{registers}"
  end
end
