#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run only the synthetic ROM, with a private Hatari state directory and no disk devices.
require 'tmpdir'
abort "usage: ruby #{$PROGRAM_NAME} HATARI ROM OUTPUT_DIR [68040|68060]" unless (3..4).cover?(ARGV.size)
hatari, rom, out = ARGV.first(3).map { |p| File.expand_path(p) }
cpu = ARGV.fetch(3, '68040')
cpu_level = { '68040' => '4', '68060' => '6' }[cpu]
abort 'CPU must be 68040 or 68060' unless cpu_level
abort 'missing executable or ROM' unless File.executable?(hatari) && File.file?(rom)
abort 'output directory missing' unless File.directory?(out)
abort 'refusing host-wide Hatari configuration /etc/hatari.cfg' if File.exist?('/etc/hatari.cfg')
hatari_state_dir = Dir.mktmpdir('hatari-state-', out)
args = ['--machine', 'tt', '--cpulevel', cpu_level, *%w[
  --fpu internal --fpu-softfloat on --mmu off --sound off
  --disable-video on --confirm-quit off --patch-tos off --natfeats on
  --log-level debug --drive-a off --drive-b off --disk-a none --disk-b none
  --harddrive none --ide-master none --ide-slave none --midi off
]]
8.times { |i| args.concat(['--acsi', "#{i}=none", '--scsi', "#{i}=none"]) }
args.concat(['--tos', rom])
env = { 'HOME' => nil, 'SDL_VIDEODRIVER' => 'dummy', 'SDL_AUDIODRIVER' => 'dummy' }
log = File.join(out, 'hatari-trap.log')
File.open(log, 'w') do |f|
  ok = system(env, hatari, *args, out: f, err: f, chdir: hatari_state_dir)
  abort "Hatari diagnostic failed (status #{$?.exitstatus}); see #{log}" unless ok
end
log_text = File.read(log)
vectors = log_text.scan(/FPU ARITHMETIC EXCEPTION \((\d+)\)/).flatten.map(&:to_i)
unless log_text.include?("CPU=#{cpu}, FPU=#{cpu}") && log_text.include?('JIT=0') &&
       log_text.include?('NatFeats: exit(0)') && vectors == [52, 49, 52, 49, 50, 53, 51, 54, 50, 53, 51, 54]
  abort "unexpected Hatari CPU or vector log; see #{log}"
end
puts "Hatari diagnostic passed; log: #{log}"
