#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build a standalone supervisor-mode diagnostic ROM with the supplied tools.
require 'fileutils'
abort "usage: ruby #{$PROGRAM_NAME} CLANG LLD OBJCOPY HARD_BUILTINS OUTDIR" unless ARGV.size == 5
cc, ld, objcopy, builtins, out = ARGV.map { |p| File.expand_path(p) }
[cc, ld, objcopy, builtins].each { |p| abort "missing #{p}" unless File.file?(p) }
src = File.expand_path(__dir__)
abort 'paths containing whitespace or Ninja metacharacters are unsupported' if [cc, ld, objcopy, builtins, out, src].any? { |p| p.match?(/[\s:$]/) }
FileUtils.mkdir_p(out)
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule asm
    command = #{cc} --target=m68k-linux-gnu -mcpu=M68040 -c $in -o $out
  rule ir
    command = #{cc} --target=m68k-linux-gnu -mcpu=M68040 -mhard-float -malign-int -mcmodel=large -O2 -fno-stack-protector -c $in -o $out
  rule link
    command = #{ld} -Ttext=0xe00000 -o $out $in
  rule binary
    command = #{objcopy} -O binary $in $out
  build trap-rom.o: asm #{src}/hatari-trap-rom.S
  build strict.o: ir #{src}/hatari-trap-strict.ll
  build trap.elf: link trap-rom.o strict.o #{builtins}
  build trap.rom: binary trap.elf
  default trap.rom
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out)
