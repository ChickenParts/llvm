#!/usr/bin/env ruby
# Run the owned-stack variants without a timeout. Artifacts stay in OUT_DIR.
require 'fileutils'

root = File.expand_path('../../../..', __dir__)
out = ENV.fetch('OUT_DIR')
clang = ENV.fetch('CLANG')
linker = ENV.fetch('LD_LLD')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
FileUtils.mkdir_p(out)

def run!(*argv)
  return if system(*argv)
  abort "command failed (#{$?.exitstatus}): #{argv.join(' ')}"
end

def relocated_mz(path, load_segment)
  file = File.binread(path)
  raise 'not an MZ executable' unless file.start_with?('MZ')
  word = ->(at) { file.byteslice(at, 2).unpack1('v') }
  image = file.byteslice(word.call(8) * 16..)
  word.call(6).times do |i|
    off, seg = file.byteslice(word.call(24) + 4 * i, 4).unpack('v2')
    at = seg * 16 + off
    raise 'relocation outside image' if at + 2 > image.size
    image[at, 2] = [(image.byteslice(at, 2).unpack1('v') + load_segment) & 0xffff].pack('v')
  end
  image
end

boot = "#{out}/boot.bin"
run!('nasm', '-f', 'bin', "#{__dir__}/boot.asm", '-o', boot)
ENV.fetch('VARIANTS', 'TEST_PRIVATE_STACK TEST_CALL_ON_STACK TEST_CALL_ON_STACK_IF_CLEAR').split.each do |variant|
  asm = "#{out}/#{variant}.o"
  defines = variant == 'PLAIN' ? [] : ["-D#{variant}"]
  defines << '-DTEST_SAME_SEGMENT_FOREIGN' if ENV['SAME_SEGMENT'] == '1'
  run!('nasm', *defines, '-f', 'elf32', "#{__dir__}/runtime.asm", '-o', asm)
  ENV.fetch('MODELS', 'tiny small medium compact large').split.each do |model|
    ENV.fetch('OPTIMIZATIONS', 'O0 O2 Oz').split.each do |opt|
      prefix = "#{out}/#{variant}-#{model}-#{opt}"
      run!(clang, '-target', 'ia16-none-elf', '-march=8086', "-mmemory-model=#{model}",
           '-std=gnu23', '-ffreestanding', '-fno-stack-protector',
           '-fno-asynchronous-unwind-tables', '-Werror', '-nostdinc',
           '-I', "#{root}/clang/lib/Headers", "-#{opt}", *defines,
           '-c', "#{__dir__}/callback.c", '-o', "#{prefix}.o")
      run!(linker, '-m', 'elf_ia16', '--oformat=mz', '-T', "#{__dir__}/runtime.ld",
           asm, "#{prefix}.o", '-o', "#{prefix}.exe")
      image = relocated_mz("#{prefix}.exe", 0x1000)
      abort "runtime exceeds 16 boot sectors: #{prefix}" if image.size > 8192
      File.binwrite("#{prefix}.img", (File.binread(boot) + image).ljust(1_474_560, "\0"))
      system(qemu, '-machine', 'isapc', '-cpu', '486', '-m', '2M', '-display', 'none',
             '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
             '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-drive', "file=#{prefix}.img,format=raw,if=floppy")
      abort "#{variant} #{model} #{opt}: guest exit #{$?.exitstatus}" unless $?.exitstatus == 33
      puts "#{variant} #{model} #{opt}: PASS"
    end
  end
end
