#!/usr/bin/env ruby
require 'fileutils'
require 'shellwords'

out = ENV.fetch('OUT_DIR')
clang = ENV.fetch('CLANG')
linker = ENV.fetch('LD_LLD')
objcopy = ENV.fetch('OBJCOPY')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
root = File.expand_path('../../../..', __dir__)
models = ENV.fetch('MODELS', 'tiny small medium compact large').split
optimizations = ENV.fetch('OPTIMIZATIONS', 'O0 O2 Oz').split
FileUtils.mkdir_p(out)

def run!(*args)
  return if system(*args)
  abort "command failed (#{$?.exitstatus}): #{args.join(' ')}"
end

def edge(outputs, inputs, args)
  "build #{outputs.join(' ')}: run #{inputs.join(' ')}\n  cmd = #{args.shelljoin.gsub('$', '$$')}\n"
end

rules = ["rule run\n  command = $cmd\n"]
boots = {}
%w[iret tail].each do |mode|
  boots[mode] = File.join(out, "boot-#{mode}.bin")
  boot_source = File.join(__dir__, 'boot.asm')
  rules << edge([boots[mode]], [boot_source],
                ['nasm', '-f', 'bin', "-DTAIL=#{mode == 'tail' ? 1 : 0}", boot_source, '-o', boots[mode]])
end
models.each do |model|
  optimizations.each do |opt|
    prefix = File.join(out, "#{model}-#{opt}")
    flags = [clang, '--target=ia16-pc-msdos', '-march=8086', "-mmemory-model=#{model}",
             "-#{opt}", '-ffreestanding', '-fno-builtin', '-fno-pic', '-nostdinc',
             '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
             '-I', File.join(root, 'clang/lib/Headers')]
    handler = File.join(__dir__, 'handler.c')
    vector = File.join(__dir__, 'vector.S')
    identity = File.join(__dir__, 'identity.ll')
    huge_probe = File.join(__dir__, 'huge_probe.ll')
    script = File.join(__dir__, 'runtime.ld')
    rules << edge(["#{prefix}-handler.o"], [handler, File.join(root, 'clang/lib/Headers/ia16intrin.h')],
                  [*flags, '-c', handler, '-o', "#{prefix}-handler.o"])
    rules << edge(["#{prefix}-vector.o"], [vector], [*flags, '-c', vector, '-o', "#{prefix}-vector.o"])
    rules << edge(["#{prefix}-identity.o"], [identity], [*flags, '-x', 'ir', '-c', identity, '-o', "#{prefix}-identity.o"])
    rules << edge(["#{prefix}-huge.o"], [huge_probe], [*flags, '-x', 'ir', '-c', huge_probe, '-o', "#{prefix}-huge.o"])
    rules << edge(["#{prefix}-huge.bin"], ["#{prefix}-huge.o"],
                  [objcopy, '--dump-section', ".huge_probe=#{prefix}-huge.bin", "#{prefix}-huge.o", '/dev/null'])
    rules << edge(["#{prefix}.elf"], ["#{prefix}-handler.o", "#{prefix}-vector.o", "#{prefix}-identity.o", script],
                  [linker, '-m', 'elf_ia16', '-T', script, "#{prefix}-handler.o", "#{prefix}-vector.o", "#{prefix}-identity.o", '-o', "#{prefix}.elf"])
    rules << edge(["#{prefix}-text.bin", "#{prefix}-vector.bin"], ["#{prefix}.elf"],
                  [objcopy, '--dump-section', ".text=#{prefix}-text.bin", '--dump-section', ".vectors=#{prefix}-vector.bin", "#{prefix}.elf", '/dev/null'])
  end
end
ninja_file = File.join(out, 'build.ninja')
File.write(ninja_file, rules.join)
run!('ninja', '-f', ninja_file, '-j8')
models.each do |model|
  optimizations.each do |opt|
    prefix = File.join(out, "#{model}-#{opt}")
    code = File.binread("#{prefix}-text.bin")
    vector = File.binread("#{prefix}-vector.bin")
    huge_probe = File.binread("#{prefix}-huge.bin")
    abort 'HMA code exceeds 8176 bytes' if code.bytesize > 0x1ff0
    abort 'bad vector encoding' unless vector.bytesize == 8
    abort 'huge pointer probe too large' if huge_probe.bytesize > 0xf0
    data = vector.ljust(512, "\0")
    data[0x100, huge_probe.bytesize] = huge_probe
    data[0x1f0, 2] = [0x1357].pack('v')
    boots.each do |mode, boot|
      image = File.binread(boot) + code.ljust(8192, "\0") + data
      disk = "#{prefix}-#{mode}.img"
      File.binwrite(disk, image.ljust(1_474_560, "\0"))
      debug = "#{prefix}-#{mode}.debug"
      system(qemu, '-machine', 'isapc', '-cpu', '486', '-m', '2M', '-display', 'none',
             '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a',
             '-drive', "file=#{disk},format=raw,if=floppy,readonly=on",
             '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
             '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04')
      status = $?.exitstatus
      trace = File.binread(debug)
      abort "#{model} #{opt} #{mode}: guest exit #{status}, trace #{trace.inspect}" unless status == 33 && trace == 'IRDCP'
      puts "#{model} #{opt} #{mode}: PASS"
    end
  end
end
