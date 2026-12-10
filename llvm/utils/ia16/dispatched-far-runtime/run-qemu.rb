require 'digest'
require 'fileutils'
require 'json'
require 'open3'

abort 'usage: run-qemu.rb OUTPUT_DIR LANE BOOT_FLOPPY TOOLCHAIN' unless ARGV.length == 4

output_root = File.expand_path(ARGV[0])
lane = ARGV[1]
boot_floppy = File.expand_path(ARGV[2])
toolchain = File.expand_path(ARGV[3])
fixture = File.join(output_root, "#{lane}.com")
elf = File.join(output_root, "#{lane}.elf")
abort "missing fixture: #{fixture}" unless File.file?(fixture)
abort "missing link image: #{elf}" unless File.file?(elf)
abort "missing boot floppy: #{boot_floppy}" unless File.file?(boot_floppy)

nm = IO.popen([File.join(toolchain, 'bin/llvm-nm'), elf], &:read)
abort 'cannot locate dispatch in linked ELF' unless $?.success?
symbol = nm[/^([0-9a-f]+) T dispatch$/, 1]
abort 'dispatch precedes the COM load address' unless symbol && symbol.to_i(16) >= 0x100
prefix_offset = symbol.to_i(16) - 0x100
expected_prefix = [0xeb, 0x03, 0x90, 0x90, 0x90]
abort 'Win95 dispatch prefix changed' unless File.binread(fixture, 5, prefix_offset).bytes == expected_prefix

run_dir = File.join(output_root, "#{lane}-qemu")
FileUtils.mkdir_p(run_dir)
image = File.join(run_dir, 'guest.img')
autoexec = File.join(run_dir, 'AUTOEXEC.BAT')
debug_log = File.join(run_dir, 'debug.log')
FileUtils.cp(boot_floppy, image)
File.binwrite(autoexec, "@ECHO OFF\r\nABI.COM\r\n")
File.write(debug_log, '')
{ 'ABI.COM' => fixture, 'AUTOEXEC.BAT' => autoexec,
  'FDAUTO.BAT' => autoexec }.each do |name, path|
  abort "mcopy failed for #{name}" unless system('mcopy', '-o', '-i', image, path, "::#{name}")
end

name = "llvm421-#{lane}-#{Process.pid}"
command = %W[qemu-system-i386 -name #{name} -cpu 486 -m 16M -display none
             -no-reboot -boot a -serial none -monitor none -nic none
             -drive format=raw,if=floppy,file=#{image}
             -global isa-debugcon.iobase=0xe9 -debugcon file:#{debug_log}
             -device isa-debug-exit,iobase=0xf4,iosize=4]
pid = Process.spawn(*command, out: File.join(run_dir, 'qemu.log'), err: [:child, :out])
reaped = false
begin
  _, status = Process.waitpid2(pid)
  reaped = true
  markers = File.binread(debug_log)
  receipt = {
    command: command,
    exit: status.exitstatus,
    markers: markers,
    prefix_offset: prefix_offset,
    com_sha256: Digest::SHA256.file(fixture).hexdigest,
    floppy_sha256: Digest::SHA256.file(image).hexdigest
  }
  File.write(File.join(run_dir, 'receipt.json'), JSON.pretty_generate(receipt))
  puts "#{lane}: #{status.exitstatus} #{markers.inspect}"
  exit(status.exitstatus == 1 && markers.end_with?("LLVM404_RESULT=A\n") ? 0 : 1)
ensure
  unless reaped
    Process.kill('TERM', pid) rescue nil
    Process.waitpid(pid) rescue nil
  end
  raise 'guest still running' if Open3.capture2('ps', '-eo', 'args').first.lines.any? { |line| line.include?(name) }
end
