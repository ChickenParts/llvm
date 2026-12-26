require 'open3'

image, cpu, qemu = ARGV
abort 'usage: run.rb GUEST.IMG CPU QEMU' unless qemu

out, err, status = Open3.capture3(
  qemu, '-display', 'none', '-machine', 'pc', '-cpu', cpu,
  '-m', '8M', '-drive', "file=#{image},format=raw,if=floppy,index=0",
  '-boot', 'a', '-no-reboot', '-monitor', 'none', '-serial', 'none',
  '-parallel', 'none', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04')
expected = 0x10 * 2 + 1
unless status.exitstatus == expected
  warn "QEMU cpu=#{cpu} status=#{status.exitstatus.inspect} expected=#{expected}"
  warn out unless out.empty?
  warn err unless err.empty?
  exit 1
end
puts "VCPI cached-SS far-JMP witness PASS cpu=#{cpu} exit=#{status.exitstatus}"
