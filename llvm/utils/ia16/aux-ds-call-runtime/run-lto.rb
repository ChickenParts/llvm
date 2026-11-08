#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'shellwords'

abort 'usage: run-lto.rb CLANG LLD OUTPUT-DIRECTORY' unless ARGV.size == 3
clang, linker, out = ARGV.map { |x| File.expand_path(x) }
abort 'output must be under /mnt/build/llvm/' unless out.start_with?('/mnt/build/llvm/')
src = File.expand_path(__dir__)
flags = File.expand_path('../flags-runtime', src)
tools = '/mnt/build/llvm/metachicken-llvm/bin'
FileUtils.mkdir_p(out)
q = ->(s) { Shellwords.escape(s) }
ninja = <<~NINJA
  rule assemble_elf
    command = nasm $defines -f elf32 $in -o $out
  rule assemble_bin
    command = nasm -f bin $in -o $out
  rule compile
    command = #{q.call(clang)} -cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=$model -mrelocation-model static -std=c23 -fwatcom-compat -D$part -O2 -flto=$opt -emit-llvm-bc $in -o $out
  rule link
    command = #{q.call(linker)} -m elf_ia16 -plugin-opt=mcpu=8086 -plugin-opt=-verify-machineinstrs -T #{q.call("#{src}/runtime.ld")} $in -o $out
  rule objcopy
    command = #{q.call("#{tools}/llvm-objcopy")} -O binary $in $out
  rule pack
    command = ruby #{q.call("#{flags}/pack-floppy.rb")} boot.bin $in $out
  build boot.bin: assemble_bin #{q.call("#{flags}/boot.asm")}
NINJA
models = %w[tiny small medium compact large]
names = []
models.each do |model|
  ninja << "build start#{model}.o: assemble_elf #{q.call("#{src}/start.asm")}\n"
  ninja << "  defines = -DC_SOURCE#{' -DFAR_DATA' if %w[compact large].include?(model)}\n"
  %w[full thin].each do |opt|
    name = "#{model}#{opt}"
    names << name
    ninja << <<~NINJA
      build #{name}-caller.o: compile #{q.call("#{src}/fixture.c")} | #{q.call(clang)}
        opt = #{opt}
        model = #{model}
        part = AUX_CALLERS_ONLY
      build #{name}-defs.o: compile #{q.call("#{src}/fixture.c")} | #{q.call(clang)}
        opt = #{opt}
        model = #{model}
        part = AUX_DEFINITIONS_ONLY
      build #{name}.elf: link start#{model}.o #{name}-caller.o #{name}-defs.o | #{q.call("#{src}/runtime.ld")} #{q.call(linker)}
      build #{name}.bin: objcopy #{name}.elf
      build #{name}.img: pack #{name}.bin | boot.bin
    NINJA
  end
end
%w[DS RESTORE ENTRY_DS ENTRY_AX ENTRY_CF RESULT_SEG RESULT_REG NO_IO PACKED].each do |control|
  ninja << <<~NINJA
    build start#{control}.o: assemble_elf #{q.call("#{src}/start.asm")}
      defines = -DC_SOURCE -DCONTROL_#{control}
  NINJA
  %w[full thin].each do |mode|
    name = "bad#{control}#{mode}"
    names << name
    ninja << <<~NINJA
      build #{name}.elf: link start#{control}.o small#{mode}-caller.o small#{mode}-defs.o | #{q.call("#{src}/runtime.ld")} #{q.call(linker)}
      build #{name}.bin: objcopy #{name}.elf
      build #{name}.img: pack #{name}.bin | boot.bin
    NINJA
  end
end
ninja << "default #{names.map { |name| "#{name}.img" }.join(' ')}\n"
File.write("#{out}/build.ninja", ninja)
abort 'Ninja build failed' unless system('ninja', '-C', out, '-j2')
models.each do |model|
  %w[full thin].each do |opt|
    name = "#{model}#{opt}"
    output, status = Open3.capture2("#{tools}/llvm-nm", '-an', "#{out}/#{name}.elf")
    abort "#{name}: cannot inspect linked symbols" unless status.success?
    symbols = output.lines.filter_map do |line|
      m = line.match(/\A([0-9a-fA-F]+)\s+\S\s+(resident(?:!|_far_segment|_far_offset)?)\s*\z/)
      [m[2], m[1].to_i(16)] if m
    end.to_h
    resident = symbols.fetch('resident')
    abort "#{name}: unexpected global offset" unless resident == 0x8000
    far = %w[compact large].include?(model)
    if far
      seg = symbols.fetch('resident_far_segment')
      off = symbols.fetch('resident_far_offset')
      abort "#{name}: far representation does not address resident" unless
        seg * 16 + off == resident && symbols.fetch('resident!') == resident
    else
      seg, off = 0x2000, resident
    end
    puts format('%s: resident %04x:%04x -> physical %05x', name, seg, off,
                seg * 16 + off)
    disassembly, dis_status = Open3.capture2("#{tools}/llvm-objdump",
        '--triple=ia16-none-elf', '-d', '--no-show-raw-insn', "#{out}/#{name}.elf")
    abort "#{name}: cannot inspect linked calls" unless dis_status.success?
    %w[callee_ds result_ds_preserved].each do |callee|
      count = disassembly.scan(/\bcallw\s+[^\n]*<#{callee}>/).size
      abort "#{name}: missing C-to-C call to #{callee}" unless count >= 2
    end
    puts "#{name}: cross-unit calls retained"
  end
end
names.each do |name|
  log = "#{out}/#{name}.debug"
  FileUtils.rm_f(log)
  cmd = ['qemu-system-i386', '-machine', 'pc', '-cpu', '486', '-m', '16',
         '-display', 'none', '-monitor', 'none', '-serial', 'none', '-no-reboot',
         '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
         '-debugcon', "file:#{log}", '-global', 'isa-debugcon.iobase=0xe9',
         '-drive', "file=#{out}/#{name}.img,format=raw,if=floppy", '-boot', 'order=a']
  stdout, stderr, status = Open3.capture3(*cmd)
  File.write("#{out}/#{name}.host.log", "$ #{cmd.shelljoin}\n#{stdout}#{stderr}\nexit #{status.exitstatus.inspect}\n")
  result = File.file?(log) ? File.binread(log) : ''
  expected_status, expected_result = if name.start_with?('badNO_IO')
                                       [1, 'P']
                                     elsif name.start_with?('bad')
                                       [3, 'IF']
                                     else
                                       [1, 'IP']
                                     end
  abort "#{name}: FAIL (exit #{status.exitstatus.inspect}, debug #{result.inspect})" unless status.exitstatus == expected_status && result == expected_result
  puts "#{name}: PASS (debug #{result.inspect})"
end
puts 'All full/ThinLTO C DS checks passed.'
