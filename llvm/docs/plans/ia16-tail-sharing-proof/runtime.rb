#!/usr/bin/env ruby
# Run the synthetic 8086 stack/register test with already-built private tools.
require 'fileutils'

abort 'usage: ruby runtime.rb BUILD_DIR PRIVATE_BIN STANDARD_BIN' unless ARGV.size == 3
build_dir, private_bin, standard_bin = ARGV.map { |path| File.expand_path(path) }
repo = File.expand_path('../../../..', __dir__)
FileUtils.mkdir_p(build_dir)
escape = ->(s) { s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
vars = { 'repo' => repo, 'private' => private_bin, 'standard' => standard_bin }
header = vars.map { |key, value| "#{key} = #{escape.call(value)}\n" }.join
ninja = <<~'NINJA'
  rule llc
    command = "$private/llc" -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -separate-named-sections -verify-machineinstrs -filetype=obj "$repo/llvm/test/CodeGen/X86/ia16/checked-epilogue-outliner.ll" -o $out
  rule mc
    command = "$private/llvm-mc" -triple=ia16-pc-msdos -filetype=obj "$repo/llvm/docs/plans/ia16-tail-sharing-proof/boot.s" -o $out
  rule link
    command = "$private/ld.lld" -m elf_ia16 --gc-sections -T "$repo/llvm/docs/plans/ia16-tail-sharing-proof/boot.ld" $in -o $out
  rule image
    command = "$standard/llvm-objcopy" -O binary $in $out
  rule guest
    command = qemu-system-i386 -machine pc,accel=tcg -m 16 -display none -monitor none -serial none -parallel none -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04 -drive file=$in,format=raw,if=floppy,readonly=on -boot a; status=$$?; test "$$status" -eq 33 && touch $out
  build outline-runtime.o: llc $repo/llvm/test/CodeGen/X86/ia16/checked-epilogue-outliner.ll
  build boot-runtime.o: mc $repo/llvm/docs/plans/ia16-tail-sharing-proof/boot.s
  build outline-runtime.elf: link boot-runtime.o outline-runtime.o | $repo/llvm/docs/plans/ia16-tail-sharing-proof/boot.ld
  build outline-runtime.img: image outline-runtime.elf
  build outline-runtime.passed: guest outline-runtime.img
  default outline-runtime.passed
NINJA
File.write(File.join(build_dir, 'runtime.ninja'), header + ninja)
exit(system('ninja', '-C', build_dir, '-f', 'runtime.ninja') ? 0 : 1)
