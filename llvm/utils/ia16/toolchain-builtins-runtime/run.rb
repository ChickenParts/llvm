#!/usr/bin/env ruby
# Source-built toolchain runtime acceptance. No wall-clock timeout is imposed.
require 'fileutils'
require 'open3'
require 'digest'
require 'json'

abort "usage: #{$PROGRAM_NAME} TOOLCHAIN OUTPUT-DIRECTORY" unless ARGV.size == 2
root, out = ARGV.map { |p| File.expand_path(p) }
FileUtils.mkdir_p(out)
source = __dir__
clang = File.join(root, 'bin/clang')
lld = File.join(root, 'bin/ld.lld')
target = ENV.fetch('IA16_TARGET', 'ia16-pc-msdos')
abort 'unsupported test target' unless %w[ia16-pc-msdos ia16-none-elf].include?(target)
flags = ["--target=#{target}", '-march=8086', '-mmemory-model=small']
def run(*args)
  stdout, stderr, status = Open3.capture3(*args)
  abort "#{args.join(' ')}\n#{stdout}#{stderr}" unless status.success?
  stdout
end
archive = run(clang, *flags, '--print-libgcc-file-name').strip
abort "query did not find builtins: #{archive}" unless File.file?(archive)
abort "unexpected runtime: #{archive}" unless File.basename(archive) == 'libclang_rt.builtins-ia16.a'
puts "Runtime: #{archive}"
# Both explicit ABI callers and compiler-generated callers use the same values.
values = [0, 1, 0x7fff, 0x8000, 0xffff, 0x10000, 0x7fffffff, 0x80000000, 0xffffffff]
rng = Random.new(0x8086)
divisions = values.product(values.reject(&:zero?)) + Array.new(32) { [rng.rand(0..0xffffffff), rng.rand(1..0xffffffff)] }
shifts = values.product([0, 1, 7, 15, 16, 17, 30, 31]) + Array.new(32) { [rng.rand(0..0xffffffff), rng.rand(0..31)] }
cases = []
%w[__udivsi3 generated_div].each { |f| divisions.each { |a, b| cases << [f, [a & 65535, a >> 16, b & 65535, b >> 16], a / b] } }
%w[__lshrsi3 generated_shift].each { |f| shifts.each { |a, b| cases << [f, [a & 65535, a >> 16, b], a >> b] } }
# All instructions in the ABI harness are checked by NASM against CPU 8086.
# DS != SS verifies that stack arguments do not accidentally use DS.
assembly = <<~ASM
  bits 16
  cpu 8086
  section .start progbits alloc exec nowrite align=1
  global _start
  extern __udivsi3, __lshrsi3, generated_div, generated_shift
  _start:
    cli
    mov ax,0x2000
    mov ss,ax
    mov sp,0xff00
    push cs
    pop ds
    mov ax,0x3000
    mov es,ax
    cld
ASM
cases.each_with_index do |(name, args, result), i|
  assembly << "    mov bx,0x1357\n    mov si,0x2468\n    mov di,0x369c\n    mov bp,0x55aa\n"
  args.reverse_each { |v| assembly << "    mov ax,#{v}\n    push ax\n" }
  assembly << "    call #{name}\n    add sp,#{2 * args.size}\n"
  assembly << "    cmp ax,#{result & 65535}\n    je result_lo_#{i}\n    jmp fail\nresult_lo_#{i}:\n"
  assembly << "    cmp dx,#{result >> 16}\n    je result_hi_#{i}\n    jmp fail\nresult_hi_#{i}:\n"
  assembly << "    call check_registers\n"
end
assembly << <<~ASM
    mov al,0x10
    out 0xf4,al
    hlt
  fail:
    mov al,0x11
    out 0xf4,al
    hlt
  check_registers:
    cmp bx,0x1357
    jne fail
    cmp si,0x2468
    jne fail
    cmp di,0x369c
    jne fail
    cmp bp,0x55aa
    jne fail
    mov ax,sp
    cmp ax,0xfefe
    jne fail
    mov ax,ds
    cmp ax,0x1000
    jne fail
    mov ax,es
    cmp ax,0x3000
    jne fail
    ret
ASM
File.write(File.join(out, 'start.asm'), assembly)
# A wrong expected result must produce a failing exit status. This also ensures
# success is not inferred merely from QEMU starting or the firmware exiting.
File.write(File.join(out, 'negative.asm'), assembly.sub('cmp ax,0', 'cmp ax,1'))
run('nasm', '-f', 'elf32', File.join(out, 'start.asm'), '-o', File.join(out, 'start.o'))
run('nasm', '-f', 'elf32', File.join(out, 'negative.asm'), '-o', File.join(out, 'negative.o'))
run('nasm', '-f', 'bin', File.join(source, '../builtin-runtime/boot.asm'), '-o', File.join(out, 'boot.bin'))
boot = File.binread(File.join(out, 'boot.bin'))
records = []
%w[O0 O2 Oz].each do |opt|
  obj = File.join(out, "wrappers-#{opt}.o")
  run(clang, *flags, "-#{opt}", '-ffreestanding', '-fno-pic', '-c', File.join(source, 'wrappers.c'), '-o', obj)
  nm = run(File.join(root, 'bin/llvm-nm'), '--undefined-only', obj)
  File.write(File.join(out, "undefined-#{opt}.txt"), nm)
  abort "#{opt} does not exercise division runtime" unless nm.include?('__udivsi3')
  %w[driver direct negative].each do |kind|
    payload = File.join(out, "#{opt}-#{kind}.bin")
    start = File.join(out, kind == 'negative' ? 'negative.o' : 'start.o')
    script = File.join(source, 'runtime.ld')
    if kind == 'driver'
      run(clang, *flags, '-nostartfiles', '-nolibc', "--ld-path=#{lld}", "-Wl,-T,#{script},--oformat=binary", start, obj, '-o', payload)
    else
      run(lld, '-m', 'elf_ia16', '-T', script, '--oformat=binary', start, obj, archive, '-o', payload)
    end
    bytes = File.binread(payload)
    abort 'payload exceeds 120 boot sectors' if bytes.bytesize > 120 * 512
    disk = File.join(out, "#{opt}-#{kind}.img")
    File.binwrite(disk, (boot + bytes).ljust(1440 * 1024, "\0"))
    stdout, stderr, status = Open3.capture3(ENV.fetch('QEMU', 'qemu-system-i386'), '-machine', 'pc', '-m', '16', '-display', 'none', '-monitor', 'none', '-serial', 'none', '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive', "file=#{disk},format=raw,if=floppy", '-boot', 'a')
    File.write(File.join(out, "#{opt}-#{kind}.log"), stdout + stderr)
    expected = kind == 'negative' ? 35 : 33
    abort "#{opt}/#{kind}: exit #{status.exitstatus.inspect}, expected #{expected}" unless status.exitstatus == expected
    detail = kind == 'negative' ? 'deliberate result mismatch' : "#{cases.size} ABI vectors"
    puts "PASS #{opt}/#{kind}: #{detail}; QEMU exit #{expected}"
    records << { optimization: opt, link: kind, exit: status.exitstatus, sha256: Digest::SHA256.file(payload).hexdigest }
  end
end
File.write(File.join(out, 'results.json'), JSON.pretty_generate({ target: target, compiler: run(clang, '--version'), archive: archive, archive_sha256: Digest::SHA256.file(archive).hexdigest, cases: cases.size, results: records }) + "\n")
