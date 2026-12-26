#!/usr/bin/env ruby

# Build and run a small Yolk v1 message-dispatch witness in semihosted system
# emulators. The resolver and implementation are in a separate C translation
# unit so the guest must make the indirect, correctly typed message call.

require 'fileutils'
require 'optparse'
require 'shellwords'

options = {
  clang: 'clang',
  lld: 'ld.lld',
  qemu_aarch64: 'qemu-system-aarch64',
  qemu_riscv64: 'qemu-system-riscv64',
  build_dir: '/tmp/yolk-qemu-runtime'
}

OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb [options]'
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--lld PATH') { |value| options[:lld] = value }
  parser.on('--qemu-aarch64 PATH') { |value| options[:qemu_aarch64] = value }
  parser.on('--qemu-riscv64 PATH') { |value| options[:qemu_riscv64] = value }
  parser.on('--build-dir PATH') { |value| options[:build_dir] = value }
end.parse!

def executable(path)
  return File.expand_path(path) if path.include?(File::SEPARATOR)

  ENV.fetch('PATH').split(File::PATH_SEPARATOR).each do |directory|
    candidate = File.join(directory, path)
    return candidate if File.file?(candidate) && File.executable?(candidate)
  end
  abort "tool not found: #{path}"
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ')
end

%i[clang lld qemu_aarch64 qemu_riscv64].each do |key|
  options[key] = executable(options.fetch(key))
end
source_dir = File.expand_path(__dir__)
build_dir = File.expand_path(options.fetch(:build_dir))
FileUtils.mkdir_p(build_dir)

clang = Shellwords.escape(options.fetch(:clang))
lld = Shellwords.escape(options.fetch(:lld))
qemu_aarch64 = Shellwords.escape(options.fetch(:qemu_aarch64))
qemu_riscv64 = Shellwords.escape(options.fetch(:qemu_riscv64))
source = ->(name) { ninja_path(File.join(source_dir, name)) }
output = ->(name) { ninja_path(File.join(build_dir, name)) }

ninja = <<~NINJA
  rule compile
    command = #{clang} $flags -c $in -o $out
    description = COMPILE $out

  rule link
    command = #{lld} $flags -T $script -o $out $in
    description = LINK $out

  rule qemu_aarch64
    command = #{qemu_aarch64} -machine virt -cpu cortex-a57 -m 128M -display none -serial none -monitor none -no-reboot -semihosting-config enable=on,target=native -kernel $in && touch $out
    description = RUN AArch64 Yolk dispatch

  rule qemu_aarch64_negative
    command = #{qemu_aarch64} -machine virt -cpu cortex-a57 -m 128M -display none -serial none -monitor none -no-reboot -semihosting-config enable=on,target=native -kernel $in; test $$? -eq 1 && touch $out
    description = CHECK AArch64 failure control

  rule qemu_riscv64
    command = #{qemu_riscv64} -machine virt -bios none -m 128M -display none -serial none -monitor none -no-reboot -semihosting-config enable=on,target=native -kernel $in && touch $out
    description = RUN RV64 Yolk dispatch

  build #{output.call('aarch64-dispatch.o')}: compile #{source.call('dispatch.m')}
    flags = --target=aarch64-unknown-none-elf -mgeneral-regs-only -x objective-c -std=c23 -ffreestanding -nostdlib -nostdinc -fobjc-runtime=yolk-1.0 -fno-stack-protector -fno-pic -fno-pie -O2 -DYOLK_RUNTIME_EXPECTED=55
  build #{output.call('aarch64-negative-dispatch.o')}: compile #{source.call('dispatch.m')}
    flags = --target=aarch64-unknown-none-elf -mgeneral-regs-only -x objective-c -std=c23 -ffreestanding -nostdlib -nostdinc -fobjc-runtime=yolk-1.0 -fno-stack-protector -fno-pic -fno-pie -O2 -DYOLK_RUNTIME_EXPECTED=56
  build #{output.call('aarch64-hooks.o')}: compile #{source.call('runtime-hooks.c')}
    flags = --target=aarch64-unknown-none-elf -mgeneral-regs-only -std=c23 -ffreestanding -nostdlib -nostdinc -fno-stack-protector -fno-pic -fno-pie -O2
  build #{output.call('aarch64-start.o')}: compile #{source.call('aarch64-start.S')}
    flags = --target=aarch64-unknown-none-elf -mgeneral-regs-only
  build #{output.call('aarch64.elf')}: link #{output.call('aarch64-start.o')} #{output.call('aarch64-dispatch.o')} #{output.call('aarch64-hooks.o')}
    flags = -m aarch64elf
    script = #{source.call('aarch64.ld')}
  build #{output.call('aarch64-negative.elf')}: link #{output.call('aarch64-start.o')} #{output.call('aarch64-negative-dispatch.o')} #{output.call('aarch64-hooks.o')}
    flags = -m aarch64elf
    script = #{source.call('aarch64.ld')}
  build #{output.call('aarch64.pass')}: qemu_aarch64 #{output.call('aarch64.elf')}
  build #{output.call('aarch64.negative-pass')}: qemu_aarch64_negative #{output.call('aarch64-negative.elf')}

  build #{output.call('rv64lp64-dispatch.o')}: compile #{source.call('dispatch.m')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany -x objective-c -std=c23 -ffreestanding -nostdlib -nostdinc -fobjc-runtime=yolk-1.0 -fno-stack-protector -fno-pic -fno-pie -O2 -DYOLK_RUNTIME_EXPECTED=55
  build #{output.call('rv64lp64-hooks.o')}: compile #{source.call('runtime-hooks.c')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany -std=c23 -ffreestanding -nostdlib -nostdinc -fno-stack-protector -fno-pic -fno-pie -O2
  build #{output.call('rv64lp64-start.o')}: compile #{source.call('riscv64-start.S')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany
  build #{output.call('rv64lp64.elf')}: link #{output.call('rv64lp64-start.o')} #{output.call('rv64lp64-dispatch.o')} #{output.call('rv64lp64-hooks.o')}
    flags = -m elf64lriscv
    script = #{source.call('riscv64.ld')}
  build #{output.call('rv64lp64.pass')}: qemu_riscv64 #{output.call('rv64lp64.elf')}

  build #{output.call('rv64lp64d-dispatch.o')}: compile #{source.call('dispatch.m')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imafdc -mabi=lp64d -mcmodel=medany -x objective-c -std=c23 -ffreestanding -nostdlib -nostdinc -fobjc-runtime=yolk-1.0 -fno-stack-protector -fno-pic -fno-pie -O2 -DYOLK_RUNTIME_EXPECTED=55
  build #{output.call('rv64lp64d-hooks.o')}: compile #{source.call('runtime-hooks.c')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imafdc -mabi=lp64d -mcmodel=medany -std=c23 -ffreestanding -nostdlib -nostdinc -fno-stack-protector -fno-pic -fno-pie -O2
  build #{output.call('rv64lp64d-start.o')}: compile #{source.call('riscv64-start.S')}
    flags = --target=riscv64-unknown-none-elf -march=rv64imafdc -mabi=lp64d -mcmodel=medany
  build #{output.call('rv64lp64d.elf')}: link #{output.call('rv64lp64d-start.o')} #{output.call('rv64lp64d-dispatch.o')} #{output.call('rv64lp64d-hooks.o')}
    flags = -m elf64lriscv
    script = #{source.call('riscv64.ld')}
  build #{output.call('rv64lp64d.pass')}: qemu_riscv64 #{output.call('rv64lp64d.elf')}

  build runtime: phony #{output.call('aarch64.pass')} #{output.call('aarch64.negative-pass')} #{output.call('rv64lp64.pass')} #{output.call('rv64lp64d.pass')}
NINJA

File.write(File.join(build_dir, 'build.ninja'), ninja)
abort 'Ninja runtime replay failed' unless system('ninja', '-C', build_dir, 'runtime')
