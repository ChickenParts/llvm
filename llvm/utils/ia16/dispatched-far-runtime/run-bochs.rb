require 'digest'
require 'fileutils'
require 'json'
require 'open3'

abort 'usage: run-bochs.rb OUTPUT_DIR LANE BOOT_FLOPPY TOOLCHAIN BOCHSRC' unless ARGV.length == 5

output_root = File.expand_path(ARGV[0])
lane = ARGV[1]
boot_floppy = File.expand_path(ARGV[2])
toolchain = File.expand_path(ARGV[3])
template = File.expand_path(ARGV[4])
fixture = File.join(output_root, "#{lane}.com")
elf = File.join(output_root, "#{lane}.elf")
abort "missing fixture: #{fixture}" unless File.file?(fixture)
abort "missing link image: #{elf}" unless File.file?(elf)
abort "missing boot floppy: #{boot_floppy}" unless File.file?(boot_floppy)
abort "missing Bochs template: #{template}" unless File.file?(template)

nm = IO.popen([File.join(toolchain, 'bin/llvm-nm'), elf], &:read)
abort 'cannot locate dispatch in linked ELF' unless $?.success?
symbol = nm[/^([0-9a-f]+) T dispatch$/, 1]
abort 'dispatch precedes the COM load address' unless symbol && symbol.to_i(16) >= 0x100
prefix_offset = symbol.to_i(16) - 0x100
prefix = [0xeb, 0x03, 0x90, 0x90, 0x90]
abort 'Win95 dispatch prefix changed' unless File.binread(fixture, 5, prefix_offset).bytes == prefix

run_dir = File.join(output_root, "#{lane}-bochs")
FileUtils.mkdir_p(run_dir)
image = File.join(run_dir, 'guest.img')
autoexec = File.join(run_dir, 'AUTOEXEC.BAT')
console = File.join(run_dir, 'console.log')
config = File.join(run_dir, 'bochsrc')
FileUtils.cp(boot_floppy, image)
File.binwrite(autoexec, "@ECHO OFF\r\nABI.COM\r\n")
File.binwrite(console, '')
{ 'ABI.COM' => fixture, 'AUTOEXEC.BAT' => autoexec,
  'FDAUTO.BAT' => autoexec }.each do |name, path|
  abort "mcopy failed for #{name}" unless system('mcopy', '-o', '-i', image, path, "::#{name}")
end
FileUtils.cp(template, config)

command = ['bochs', '-q', '-f', config]
pid = Process.spawn(*command, chdir: run_dir, out: console, err: [:child, :out])
reaped = false
begin
  loop do
    markers = File.binread(console)
    if markers.include?('LLVM404_RESULT=')
      abort 'Bochs fixture did not report success' unless markers.include?('LLVM404_RESULT=A')
      Process.kill('TERM', pid) rescue nil
      Process.waitpid(pid)
      reaped = true
      receipt = {
        command: command,
        cpu: 'i386',
        result: 'A',
        prefix_offset: prefix_offset,
        com_sha256: Digest::SHA256.file(fixture).hexdigest,
        floppy_sha256: Digest::SHA256.file(image).hexdigest
      }
      File.write(File.join(run_dir, 'receipt.json'), JSON.pretty_generate(receipt))
      puts "Bochs #{lane}: PASS"
      break
    end
    if Process.waitpid2(pid, Process::WNOHANG)
      reaped = true
      abort 'Bochs exited before the guest result'
    end
    sleep 0.01
  end
ensure
  unless reaped
    Process.kill('TERM', pid) rescue nil
    Process.waitpid(pid) rescue nil
  end
  raise 'Bochs guest still running' if Open3.capture2('ps', '-eo', 'args').first.lines.any? do |line|
    line.include?('bochs') && line.include?(config)
  end
end
