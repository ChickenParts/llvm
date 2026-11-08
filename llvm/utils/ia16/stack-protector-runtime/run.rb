#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'shellwords'

abort 'usage: run.rb TOOLCHAIN_BIN EMPTY_OUTPUT_DIR' unless ARGV.size == 2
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
  'rule cc', "  command = #{tool.call('clang')} --target=ia16-none-elf -march=8086 -mmemory-model=$model -fstack-protector-all -O1 -fno-omit-frame-pointer $flags -c $in -o $out",
  'rule link', "  command = #{tool.call('ld.lld')} -m elf_ia16 -T #{sh.call(File.join(here, 'runtime.ld'))} $in -o $out",
  'rule objcopy', "  command = #{tool.call('llvm-objcopy')} -O binary $in $out",
  'rule pack', "  command = ruby #{sh.call(File.join(flags, 'pack-floppy.rb'))} boot.bin $in $out",
  "build boot.bin: boot #{escape.call(File.join(flags, 'boot.asm'))}"
]
cases = []
%w[tiny small medium compact large].each do |model|
  far_code = %w[medium large].include?(model)
  far_data = %w[compact large].include?(model)
  (far_data ? %w[good low high] : %w[good low]).each do |mode|
    name = "#{model}-#{mode}"
    cases << name
    defines = []
    defines << '-DFAR_CODE' if far_code
    defines << '-DFAR_DATA' if far_data
    defines << '-DCORRUPT' unless mode == 'good'
    defines << '-DCORRUPT_HIGH' if mode == 'high'
    lines += ["build #{name}-start.o: nasm #{path.call('start.asm')}",
              "  flags = #{defines.join(' ')}",
              "build #{name}.o: cc #{path.call('fixture.c')}",
              "  model = #{model}", "  flags = #{defines.join(' ')}",
              "build #{name}.elf: link #{name}-start.o #{name}.o",
              "build #{name}.bin: objcopy #{name}.elf",
              "build #{name}.img: pack #{name}.bin | boot.bin"]
  end
end
File.write(File.join(output, 'build.ninja'), lines.join("\n") + "\n")
abort 'build failed' unless system('ninja', '-C', output, *cases.map { |name| name + '.img' })
cases.each do |case_name|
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
