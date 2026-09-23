#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'

pin = '627f07d4318d46c9939bba8f0d8ab6794c8826fd'
root = File.expand_path('../../../../..', __dir__)
fixture = __dir__
bin = ENV.fetch('IA16_BIN')
ripley = File.expand_path(ENV.fetch('RIPLEY_SOURCE'))
out_root = ENV.fetch('IA16_RUNS', File.join(Dir.tmpdir, 'ia16-ripley-consumer'))

def run!(*command)
  puts "+ #{command.join(' ')}"
  abort "command failed: #{command.join(' ')}" unless system(*command)
end

def replace_once(text, before, after, what)
  lines = before.lines.map do |line|
    newline = line.end_with?("\n") ? "\n" : ''
    "^[ \\t]*#{Regexp.escape(line.strip)}#{newline}"
  end
  pattern = Regexp.new(lines.join, Regexp::MULTILINE)
  count = text.scan(pattern).length
  abort "pinned probe layout changed at #{what} (found #{count} matches)" unless count == 1
  text.sub(pattern, after)
end

actual_pin, status = Open3.capture2('git', '-C', ripley, 'rev-parse', 'HEAD')
actual_pin = actual_pin.strip
abort "RIPLey checkout must be at #{pin}, got #{actual_pin}" unless status.success? && actual_pin == pin
probe, status = Open3.capture2('git', '-C', ripley, 'show',
                              "#{pin}:tests/extended_floppy_probe.S")
abort 'could not read pinned RIPLey probe' unless status.success?

# Keep RIPLey's licensed probe as the source, then extend its E820 slice with
# map-content, valid 20-byte, and legacy-chain checks. The rest of the pinned
# floppy-disk test remains unreachable after this consumer-equivalence slice.
probe = replace_once(probe, ".globl _start\n_start:",
                     ".globl ripley_probe_start\nripley_probe_start:", 'entry symbol')
probe = replace_once(probe, <<~ASM, <<~ASM, 'AH=88h checks')
      movw $0x8800,%ax
      int $0x15
      jc fail
      cmpw $13920,%ax
      jne fail
  ASM
      movl $0xa1a18800,%eax
      movl $0xb2b23344,%ebx
      movl $0xc3c35566,%ecx
      movl $0xd4d47788,%edx
      int $0x15
      jc fail
      cmpl $0xa1a13660,%eax
      jne fail
      cmpl $0xb2b23344,%ebx
      jne fail
      cmpl $0xc3c35566,%ecx
      jne fail
      cmpl $0xd4d47788,%edx
      jne fail
  ASM
probe = replace_once(probe, <<~ASM, <<~ASM, 'E801h checks')
      movw $0xe801,%ax
      int $0x15
      jc fail
      cmpw $13920,%ax
      jne fail
      cmpw %ax,%cx
      jne fail
      orw %dx,%bx
      jne fail
  ASM
      movl $0xa1a1e801,%eax
      movl $0xb2b23344,%ebx
      movl $0xc3c35566,%ecx
      movl $0xd4d47788,%edx
      int $0x15
      jc fail
      cmpl $0xa1a13660,%eax
      jne fail
      cmpl $0xb2b20000,%ebx
      jne fail
      cmpl $0xc3c33660,%ecx
      jne fail
      cmpl $0xd4d40000,%edx
      jne fail
  ASM
probe = replace_once(probe, <<~ASM, <<~ASM, 'E820 record assertions')
      cmpw $1,%si
      jne next_map
      cmpl $0xe98000,map
      jne fail
      cmpl $1474560,map+8
      jne fail
      cmpl $2,map+16
      jne fail
  ASM
      cmpw $4,%si
      jne check_map1
      cmpl $0,map
      jne fail
      cmpl $0xa0000,map+8
      jne fail
      cmpl $1,map+16
      jne fail
      jmp next_map
  check_map1:
      cmpw $3,%si
      jne check_map2
      cmpl $0xa0000,map
      jne fail
      cmpl $0x60000,map+8
      jne fail
      cmpl $2,map+16
      jne fail
      jmp next_map
  check_map2:
      cmpw $2,%si
      jne check_map3
      cmpl $0x100000,map
      jne fail
      cmpl $0xd98000,map+8
      jne fail
      cmpl $1,map+16
      jne fail
      jmp next_map
  check_map3:
      cmpw $1,%si
      jne next_map
      cmpl $0xe98000,map
      jne fail
      cmpl $1474560,map+8
      jne fail
      cmpl $2,map+16
      jne fail
  ASM
probe = replace_once(probe, <<~ASM, <<~ASM, 'E820 signature preservation')
      cmpl $0x534d4150,%eax
      jne fail
      cmpl $24,%ecx
  ASM
      cmpl $0x534d4150,%eax
      jne fail
      cmpl $0x534d4150,%edx
      jne fail
      cmpl $24,%ecx
  ASM
probe = replace_once(probe, <<~ASM, <<~ASM, '20-byte and legacy checks')
  map_end:
      testl %ebx,%ebx
      jnz fail
      movl $0xe820,%eax
      movl $0x534d4150,%edx
      movl $20,%ecx
      movl $4,%ebx
      int $0x15
      jnc fail
      movw $0x0800,%ax
  ASM
  map_end:
      testl %ebx,%ebx
      jnz fail

      movl $0xdeadbeef,map20+20
      movl $0xe820,%eax
      movl $0x534d4150,%edx
      movl $20,%ecx
      movl $2,%ebx
      movw $map20,%di
      int $0x15
      jc fail
      cmpl $0x534d4150,%eax
      jne fail
      cmpl $0x534d4150,%edx
      jne fail
      cmpl $20,%ecx
      jne fail
      cmpl $3,%ebx
      jne fail
      cmpl $0x100000,map20
      jne fail
      cmpl $0,map20+4
      jne fail
      cmpl $0xd98000,map20+8
      jne fail
      cmpl $0,map20+12
      jne fail
      cmpl $1,map20+16
      jne fail
      cmpl $0xdeadbeef,map20+20
      jne fail

      movl $0xe820,%eax
      movl $0x534d4150,%edx
      movl $19,%ecx
      xorl %ebx,%ebx
      movw $map20,%di
      int $0x15
      jnc fail

      movl $0xe820,%eax
      movl $0x534d4150,%edx
      movl $20,%ecx
      movl $4,%ebx
      int $0x15
      jnc fail

      movl $0xa1a11234,%eax
      movl $0xb2b23344,%ebx
      movl $0xc3c35566,%ecx
      movl $0xd4d47788,%edx
      int $0x15
      cmpl $0xa1a15678,%eax
      jne fail
      cmpl $0xb2b29abc,%ebx
      jne fail
      cmpl $0xc3c35566,%ecx
      jne fail
      cmpl $0xd4d47788,%edx
      jne fail

      movw $ok,%si
      movb $0x10,%al
      jmp output
  ASM
probe = replace_once(probe, <<~ASM, <<~ASM, 'probe exit status')
      movw $ok,%si
      jmp output
  fail:
      movw $bad,%si
  output:
      cld
  ASM
      movw $ok,%si
      movb $0x10,%al
      jmp output
  fail:
      movw $bad,%si
      movb $0x11,%al
  output:
      movb %al,status
      cld
  ASM
probe = replace_once(probe, "2:  movw $0x4c00,%ax\n    int $0x21",
                     "2:  movb status,%al\n    movb $0x4c,%ah\n    int $0x21", 'exit code')
probe = replace_once(probe, "map: .space 24\n",
                     "map: .space 24\nmap20: .space 24\nstatus: .byte 0\n", 'test storage')
probe = probe.sub('EXTENDED FLOPPY PASS', 'RIPLEYE820 PASS')
probe = probe.sub('EXTENDED FLOPPY FAIL', 'RIPLEYE820 FAIL')

tools = %w[clang llvm-objcopy FileCheck].map { |tool| File.join(bin, tool) }
tools.each { |tool| abort "missing executable: #{tool}" unless File.executable?(tool) }
FileUtils.mkdir_p(out_root)
boot = File.join(out_root, 'boot.bin')
probe_source = File.join(out_root, 'ripley_probe_e820.S')
File.write(probe_source, probe)
start_object = File.join(out_root, 'start.o')
probe_object = File.join(out_root, 'probe.o')
run!('nasm', '-f', 'bin', File.join(root, 'llvm/utils/ia16/interrupt-runtime/boot.asm'), '-o', boot)
run!('nasm', '-f', 'elf32', File.join(fixture, 'ripley_consumer_start.asm'), '-o', start_object)
run!('as', '--32', probe_source, '-o', probe_object)

def write_floppy(boot_path, binary_path, image_path)
  boot = File.binread(boot_path)
  binary = File.binread(binary_path)
  abort "runtime exceeds boot loader limit: #{binary.bytesize} bytes" if binary.bytesize > 8192
  image = boot + binary
  abort "floppy image too large: #{image.bytesize} bytes" if image.bytesize > 1_474_560
  File.binwrite(image_path, image.ljust(1_474_560, "\0"))
end

[['O0', 0, false, 33, 'RIPLEYE820 PASS'],
 ['O2', 2, false, 33, 'RIPLEYE820 PASS'],
 ['negative-O2', 2, true, 35, 'RIPLEYE820 FAIL']].each do |name, opt, corrupt, expected_exit, expected_text|
  out = File.join(out_root, name)
  FileUtils.mkdir_p(out)
  object = File.join(out, 'consumer.o')
  elf = File.join(out, 'runtime.elf')
  binary = File.join(out, 'runtime.bin')
  image = File.join(out, 'runtime.img')
  assembly = File.join(out, 'consumer.s')
  compile_log = File.join(out, 'compile.log')
  command = [File.join(bin, 'clang'), '-target', 'ia16-none-elf', '-march=8086',
             '-mmemory-model=small', '-std=gnu23', "-O#{opt}", '-ffreestanding',
             '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
             '-mllvm', '-verify-machineinstrs',
             '-I', File.join(root, 'clang/lib/Headers')]
  command << '-DIA16_RIPLEY_CORRUPT_FINAL_CONTINUATION' if corrupt
  File.open(compile_log, 'w') do |log|
    ok = system(*command, '-S', File.join(fixture, 'ripley_consumer.c'), '-o', assembly,
                out: log, err: log)
    abort "clang failed; see #{compile_log}" unless ok
  end
  run!(File.join(bin, 'FileCheck'), '--check-prefix=DISPATCH',
       File.join(fixture, 'ripley_consumer.c'), "--input-file=#{assembly}")
  run!(File.join(bin, 'FileCheck'), '--check-prefix=SERVICE',
       File.join(fixture, 'ripley_consumer.c'), "--input-file=#{assembly}")
  run!(*command, '-c', File.join(fixture, 'ripley_consumer.c'), '-o', object)
  run!('ld', '-m', 'elf_i386', '-T',
       File.join(root, 'llvm/utils/ia16/interrupt-runtime/runtime.ld'),
       start_object, probe_object, object, '-o', elf)
  run!(File.join(bin, 'llvm-objcopy'), '-O', 'binary', elf, binary)
  write_floppy(boot, binary, image)
  qemu_log = File.join(out, 'qemu.log')
  File.open(qemu_log, 'w') do |log|
    system(ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-m', '32M', '-display', 'none',
           '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive',
           "file=#{image},format=raw,if=floppy", '-debugcon', 'stdio',
           '-global', 'isa-debugcon.iobase=0xe9', out: log, err: log)
  end
  status = $?
  debug = File.read(qemu_log)
  unless status&.exitstatus == expected_exit && debug.include?(expected_text)
    abort "#{name}: expected QEMU exit #{expected_exit} and #{expected_text.inspect}; " \
          "got #{status&.exitstatus || 'signal'}; see #{qemu_log}"
  end
  puts "#{name}: QEMU exit #{expected_exit}, #{expected_text}"
end

puts "RIPLey probe source: #{pin} (#{ripley})"
