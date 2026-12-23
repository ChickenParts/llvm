#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'digest'
require 'json'

abort 'Usage: run.rb CLANG MC LLD OBJCOPY NM SIMH OUTPUT [O0 O2 Oz]' if ARGV.size < 7
clang, mc, lld, objcopy, nm, simh, output = ARGV.shift(7).map { |path| File.expand_path(path) }
modes = ARGV.empty? ? %w[O0 O2 Oz] : ARGV
root = __dir__
root = File.expand_path(root)
FileUtils.mkdir_p(output)
modes.each do |mode|
  abort "Unsupported mode #{mode}" unless %w[O0 O2 Oz].include?(mode)
  lane = File.join(output, mode)
  FileUtils.mkdir_p(lane)
  run = lambda do |name, *args|
    log, status = Open3.capture2e(*args, chdir: lane)
    File.write(File.join(lane, "#{name}.log"), log)
    raise "#{name} failed: #{log}" unless status.success?
    log
  end
  layout = File.read(File.join(root, 'runtime.ld'))
  layout = layout.sub('0x3004', '0x3000') if mode == 'O0'
  File.write(File.join(lane, 'layout.ld'), layout)
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule cc
      command = #{clang} --target=vax-unknown-chickenos -ffreestanding -fno-builtin -#{mode} -mllvm -verify-machineinstrs -c $in -o $out
    rule mc
      command = #{mc} -triple=vax-unknown-elf -filetype=obj $in -o $out
    rule link
      command = #{lld} -m elf32vax --image-base=0 -T layout.ld $in -o $out
    rule binary
      command = #{objcopy} -O binary $in $out
    build wrapper.o: mc #{root}/wrapper.s
    build probe.o: cc #{root}/probe.c
    build external.o: cc #{root}/external.c
    build payload.elf: link wrapper.o probe.o external.o | layout.ld
    build payload.bin: binary payload.elf
    default payload.bin
  NINJA
  run.call('build', 'ninja')
  elf = File.binread(File.join(lane, 'payload.elf'))
  phoff = elf[28, 4].unpack1('V')
  phsize, phnum = elf[42, 4].unpack('v2')
  tls = phnum.times.map { |i| elf[phoff + i * phsize, 32].unpack('V8') }.find { |ph| ph[0] == 7 }
  raise 'Missing PT_TLS' unless tls
  _, fileoff, vaddr, _, filesz, memsz, _, align = tls
  bias = vaddr % align
  sym = run.call('symbols', nm, '-n', 'payload.elf').scan(/^([0-9a-f]+)\s+\w\s+(\S+)$/).to_h { |value, name| [name, value.to_i(16)] }
  offsets = %w[initialized external zero distant].to_h { |name| [name, sym.fetch(name) + bias] }
  raise 'Fixture did not exercise TLS alignment and bias' unless align >= 64 && bias == (mode == 'O0' ? 0 : 4) && offsets['distant'] > 0x8000 && offsets['distant'] % 64 == 0
  raise 'Incorrect TLS initializer bytes' unless elf[fileoff, filesz].unpack('V*') == [7, 19]
  raise 'Incorrect TLS BSS' unless memsz > filesz && sym.fetch('zero') >= filesz
  cases = { 'positive' => 0x600dcafe, 'negative' => 4 }.map do |name, expected|
    commands = ["load -o payload.bin 1000", 'deposit psl 0']
    [0x40000, 0x60000].each do |tp|
      values = { 'initialized' => 7, 'external' => 19, 'zero' => tp == 0x40000 ? 0 : 22, 'distant' => 0 }
      values.each { |key, value| commands << "deposit -l %x %x" % [tp + offsets.fetch(key), value] }
    end
    %w[initial external distant].each do |key|
      tls_name = key == 'initial' ? 'initialized' : key
      address = 0x40000 + offsets.fetch(tls_name)
      address += 4 if name == 'negative' && key == 'distant'
      commands << "deposit -l %x %x" % [sym.fetch("expected_#{key}"), address]
    end
    commands += ["break %x" % sym.fetch('done'), "go %x" % sym.fetch('_start')]
    commands += %w[r0 r6 r10 sp pc].map { |reg| "examine #{reg}" }
    commands << 'quit'
    File.write(File.join(lane, "#{name}.ini"), commands.join("\n") + "\n")
    log = run.call(name, simh, "#{name}.ini")
    regs = log.scan(/^(R0|R6|R10|SP|PC):\s+([0-9A-F]+)/).to_h.transform_values { |v| v.to_i(16) }
    raise "#{mode}/#{name} failed: #{regs}" unless log.include?('Breakpoint, PC:') && regs['PC'] == sym.fetch('done') && regs['R10'] == expected
    if name == 'positive'
      raise 'Register/stack preservation failed' unless regs.values_at('R6', 'SP') == [0x12345678, 0x100000]
    end
    { name: name, registers: regs }
  end
  receipt = { mode: mode, tls: { vaddr: vaddr, align: align, bias: bias, offsets: offsets }, cases: cases,
              elf_sha256: Digest::SHA256.hexdigest(elf), clang_sha256: Digest::SHA256.file(clang).hexdigest }
  File.write(File.join(lane, 'results.json'), JSON.pretty_generate(receipt) + "\n")
  puts "#{mode}: TLS runtime PASS, wrong-address control rejected"
end
