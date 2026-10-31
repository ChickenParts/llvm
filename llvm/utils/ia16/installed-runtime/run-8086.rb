#!/usr/bin/env ruby
# Capture a DOS completion receipt and actual Intel 8086 identity in 86Box.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: run-8086.rb --image DISK --out NEW_DIR --emulator DEBUG_86BOX --rom-root DIR'
  %i[image out emulator rom_root].each do |key|
    parser.on("--#{key.to_s.tr('_', '-')} PATH") { |value| options[key] = value }
  end
end.parse!
missing = %i[image out emulator rom_root] - options.keys
abort "missing options: #{missing.join(', ')}" unless missing.empty?
image, emulator, roms = %i[image emulator rom_root].map { |key| Pathname(options[key]).realpath }
out = Pathname(options[:out]).expand_path
abort 'GDB capture paths cannot contain whitespace or quotes' if [image, emulator, roms, out].any? { |path| path.to_s.match?(/[\s"']/) }
abort "run directory already exists: #{out}" if out.exist?
abort 'use a 360 KB FAT12 floppy image' unless image.size == 368640
firmware = %w[40043 40044 40078].map do |name|
  path = roms / 'machines/pc1512' / name
  abort "missing PC1512 firmware: #{path}" unless path.file?
  { 'path' => path.to_s, 'sha256' => Digest::SHA256.file(path).hexdigest }
end
out.mkpath
%w[config data].each { |name| (out / name).mkpath }
FileUtils.cp(image, out / 'fixture.img')
config = <<~CFG
  [General]
  vid_renderer = qt_software
  sound_muted = 1
  [Machine]
  machine = pc1512
  cpu_family = 8086
  cpu_speed = 8000000
  cpu_multi = 1
  cpu_use_dynarec = 0
  mem_size = 640
  [Video]
  gfxcard = internal
  [Input devices]
  mouse_type = none
  [Other peripherals]
  unittester_enabled = 1
  [Floppy and CD-ROM drives]
  fdd_01_type = 525_2dd
  fdd_01_fn = fixture.img
  fdd_02_type = none
CFG
File.write(out / '86box.cfg', config)
gdb = <<~GDB
  set pagination off
  set confirm off
  set auto-solib-add off
  set debuginfod enabled off
  break unittester_write if (unsigned short)$rdi == 0x0101 && unittester.cmd_id == 4
  commands
  silent
  printf "IA16-RECEIPT=%u\\n", (unsigned char)$rsi
  printf "IA16-CPU family=%s type=%u is_nec=%d speed=%u\\n", cpu_f->internal_name, (unsigned int)cpu_s->cpu_type, is_nec, cpu_s->rspeed
  info inferiors
  set $guest_ram = *(unsigned char **)&ram
  dump binary memory #{out / 'guest-ram.bin'} $guest_ram $guest_ram+0xa0000
  kill
  quit
  end
  run
GDB
File.write(out / 'capture.gdb', gdb)
argv = ['xvfb-run', '-a', '-s', '-screen 0 1024x768x24', 'gdb', '-q', '-batch',
        '-x', out / 'capture.gdb', '--args', emulator, '-P', out, '-R', roms,
        '-C', out / '86box.cfg', '-L', out / '86box.log'].map(&:to_s)
launch = { 'argv' => argv, 'requested_cpu' => { 'family' => '8086', 'type' => 2, 'is_nec' => 0, 'speed' => 8000000 },
           'image_sha256' => Digest::SHA256.file(image).hexdigest,
           'config_sha256' => Digest::SHA256.file(out / '86box.cfg').hexdigest,
           'emulator_sha256' => Digest::SHA256.file(emulator).hexdigest,
           'firmware' => firmware, 'timeouts_used' => false }
File.write(out / 'launch.json', JSON.pretty_generate(launch) + "\n")
pid = nil
status = nil
begin
  pid = Process.spawn({ 'XDG_CONFIG_HOME' => (out / 'config').to_s,
                        'XDG_DATA_HOME' => (out / 'data').to_s, 'SDL_AUDIODRIVER' => 'dummy' },
                      *argv, out: (out / 'host.log').to_s, err: [:child, :out], pgroup: true)
  launch['launcher_pid'] = pid
  File.write(out / 'launch.json', JSON.pretty_generate(launch) + "\n")
  _, status = Process.wait2(pid)
ensure
  if pid && !status
    begin
      Process.kill('TERM', -pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
end
log = (out / 'host.log').read
receipt = log[/IA16-RECEIPT=(\d+)/, 1]&.to_i
cpu = log.match(/IA16-CPU family=(\S+) type=(\d+) is_nec=(\d+) speed=(\d+)/)
actual = cpu && { 'family' => cpu[1], 'type' => cpu[2].to_i, 'is_nec' => cpu[3].to_i, 'speed' => cpu[4].to_i }
ram = out / 'guest-ram.bin'
passed = status.success? && receipt == 0 && actual == launch.fetch('requested_cpu') && ram.file? && ram.size == 640 * 1024
result = { 'status' => passed ? 'pass' : 'fail', 'actual_cpu' => actual, 'guest_receipt' => receipt,
           'launcher_exit' => status.exitstatus, 'launcher_signal' => status.termsig,
           'guest_ram_sha256' => ram.file? ? Digest::SHA256.file(ram).hexdigest : nil,
           'launch_sha256' => Digest::SHA256.file(out / 'launch.json').hexdigest }
File.write(out / 'result.json', JSON.pretty_generate(result) + "\n")
puts JSON.pretty_generate(result)
abort "8086 acceptance failed; inspect #{out}" unless passed
