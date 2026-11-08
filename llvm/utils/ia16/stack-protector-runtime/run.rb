#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'pathname'
require 'shellwords'

abort 'usage: run.rb TOOLCHAIN_BIN OUTPUT_DIR' unless ARGV.size == 2
bin, output = ARGV.map { |x| File.expand_path(x) }
here = File.realpath(__dir__)
flags = File.realpath(File.join(here, '../flags-runtime'))
FileUtils.mkdir_p(output)
abort 'output directory must be empty' unless Dir.empty?(output)

escape = ->(s) { s.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
sh = ->(s) { Shellwords.escape(s).gsub('$', '$$') }
path = ->(s) { escape.call(File.join(here, s)) }
tool = ->(s) { sh.call(File.join(bin, s)) }
lines = [
  'rule nasm', '  command = nasm -f elf32 $flags $in -o $out',
  'rule boot', '  command = nasm -f bin $in -o $out',
  'rule cc', "  command = #{tool.call('clang')} --target=ia16-none-elf -march=8086 -mmemory-model=small -fstack-protector-all -O1 -fno-omit-frame-pointer $flags -c $in -o $out",
  'rule link', "  command = #{tool.call('ld.lld')} -m elf_ia16 -T #{sh.call(File.join(here, 'runtime.ld'))} $in -o $out",
  'rule objcopy', "  command = #{tool.call('llvm-objcopy')} -O binary $in $out",
  'rule pack', "  command = ruby #{sh.call(File.join(flags, 'pack-floppy.rb'))} boot.bin $in $out",
  "build boot.bin: boot #{escape.call(File.join(flags, 'boot.asm'))}",
  "build good-start.o: nasm #{path.call('start.asm')}",
  "build bad-start.o: nasm #{path.call('start.asm')}", '  flags = -DCORRUPT',
  "build good.o: cc #{path.call('fixture.c')}",
  "build bad.o: cc #{path.call('fixture.c')}", '  flags = -DCORRUPT'
]
%w[good bad].each do |case_name|
  lines += ["build #{case_name}.elf: link #{case_name}-start.o #{case_name}.o",
            "build #{case_name}.bin: objcopy #{case_name}.elf",
            "build #{case_name}.img: pack #{case_name}.bin | boot.bin"]
end
File.write(File.join(output, 'build.ninja'), lines.join("\n") + "\n")
abort 'build failed' unless system('ninja', '-C', output, 'good.img', 'bad.img')
%w[good bad].each do |case_name|
  pid = nil
  begin
    pid = Process.spawn('qemu-system-i386', '-display', 'none', '-serial', 'none',
                        '-monitor', 'none', '-no-reboot', '-device',
                        'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive',
                        "file=#{File.join(output, case_name + '.img')},format=raw,if=floppy")
    _, status = Process.wait2(pid)
    pid = nil
    abort "#{case_name}: unexpected QEMU status #{status.exitstatus}" unless status.exitstatus == 33
    puts "#{case_name}: PASS"
  ensure
    if pid
      Process.kill('TERM', pid) rescue nil
      Process.wait(pid) rescue nil
    end
  end
end
