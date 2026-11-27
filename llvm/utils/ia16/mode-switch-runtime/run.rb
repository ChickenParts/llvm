#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'pathname'
require 'shellwords'

abort "usage: ruby #{$PROGRAM_NAME} TOOLCHAIN FREEDOS_IMAGE OUTPUT" unless ARGV.size == 3
toolchain, image, output = ARGV.map { |x| File.expand_path(x) }
root = File.realpath(File.join(__dir__, '../../../..'))
FileUtils.mkdir_p(File.dirname(output))
Dir.mkdir(output) # Claim a fresh output directory; never overwrite another run.
clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
probe = File.join(__dir__, 'probe.c')
script = File.join(__dir__, 'runtime.ld')
header = File.join(root, 'clang/lib/Headers/ia16intrin.h')
abort 'paths with spaces are not supported in the Ninja graph' if [root, output, toolchain].any? { |p| p.match?(/\s/) }
inputs = { 'image' => image, 'header' => header, 'probe' => probe, 'runner' => __FILE__,
           'linker_script' => script, 'clang' => clang, 'ld' => ld }
input_hashes = inputs.transform_values { |path| Digest::SHA256.file(path).hexdigest }

def run!(*args)
  puts "$ #{Shellwords.join(args)}"
  system(*args) || abort("command failed: #{Shellwords.join(args)}")
end

graph = ["clang = #{clang}", "ld = #{ld}", "headerdir = #{File.dirname(header)}",
         "probe = #{probe}", "script = #{script}",
         'rule cc', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 -ffreestanding -fno-stack-protector -fno-builtin $opt $extra -I$headerdir -c $probe -o $out',
         'rule ir', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 -ffreestanding -fno-stack-protector -fno-builtin $opt $extra -I$headerdir -S -emit-llvm $probe -o $out',
         'rule link', '  command = $ld -m elf_ia16 --oformat=binary -T $script $in -o $out']
lanes = { 'o0' => ['-O0', '', 1], 'oz' => ['-Oz', '', 1],
          'negative' => ['-Oz', '-DIA16_NEGATIVE_COMPARE', 9] }
lanes.each do |name, (opt, extra, _expected)|
  graph += ["build #{name}.o: cc $probe | #{header}", "  opt = #{opt}", "  extra = #{extra}",
            "build #{name}.ll: ir $probe | #{header}", "  opt = #{opt}", "  extra = #{extra}",
            "build #{name}.com: link #{name}.o | $script"]
end
File.write(File.join(output, 'build.ninja'), graph.join("\n") + "\n")
run!('ninja', '-C', output, *lanes.keys.flat_map { |n| ["#{n}.com", "#{n}.ll"] })
lanes.each_key do |name|
  ir = File.read(File.join(output, "#{name}.ll"))
  abort "#{name}: inline assembly found in LLVM IR" if ir.match?(/\basm\b/)
  abort "#{name}: missing native mode intrinsic" unless ir.include?('@llvm.x86.ia16.mode.switch')
end
manifest = { 'input_sha256' => input_hashes, 'lanes' => {} }
lanes.each do |name, (_, _, expected)|
  disk = File.join(output, "#{name}.img")
  FileUtils.cp(image, disk)
  bat = File.join(output, "#{name}.bat")
  File.binwrite(bat, "@ECHO OFF\r\nPROBE.COM\r\n")
  run!('mcopy', '-o', '-i', disk, File.join(output, "#{name}.com"), '::PROBE.COM')
  run!('mcopy', '-o', '-i', disk, bat, '::FDAUTO.BAT')
  command = ['qemu-system-i386', '-name', "issue355-#{name}", '-machine', 'pc',
             '-cpu', '486', '-m', '16', '-display', 'none', '-serial', 'none',
             '-monitor', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
             '-drive', "file=#{disk},format=raw,if=floppy", '-device',
             'isa-debug-exit,iobase=0xf4,iosize=0x04']
  puts "$ #{Shellwords.join(command)}"
  log = File.join(output, "#{name}.log")
  pid = Process.spawn(*command, out: log, err: [:child, :out])
  lane = { 'pid' => pid, 'command' => command, 'state' => 'running',
           'program_sha256' => Digest::SHA256.file(File.join(output, "#{name}.com")).hexdigest }
  manifest['lanes'][name] = lane
  File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
  reaped = false
  begin
    _, status = Process.wait2(pid)
    reaped = true
    lane['exit_status'] = status.exitstatus
    lane['state'] = status.exitstatus == expected ? 'passed' : 'failed'
  ensure
    unless reaped
      begin
        Process.kill('TERM', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        # The guest exited or was already reaped.
      end
    end
    File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
  end
  ps, ps_status = Open3.capture2('ps', '-eo', 'args')
  abort 'could not inspect process list' unless ps_status.success?
  abort "guest still present: #{disk}" if ps.lines.any? { |line| line.include?('qemu-system-i386') && line.include?(disk) }
  abort "#{name}: guest exit #{lane['exit_status'].inspect}, expected #{expected}" unless lane['state'] == 'passed'
end
manifest['final_input_sha256'] = inputs.transform_values { |path| Digest::SHA256.file(path).hexdigest }
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
abort 'an input changed during the run' unless manifest['final_input_sha256'] == manifest['input_sha256']
puts 'All mode-switch guest lanes passed.'
