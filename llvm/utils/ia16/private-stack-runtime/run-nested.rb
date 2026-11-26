#!/usr/bin/env ruby
# No guest time limit: failures should remain available for inspection.
require 'fileutils'
root = File.expand_path('../../../..', __dir__)
out = ENV.fetch('OUT_DIR')
clang = ENV.fetch('CLANG')
linker = ENV.fetch('LD_LLD')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
FileUtils.mkdir_p(out)

def run!(*args)
  return if system(*args)
  abort "command failed (#{$?.exitstatus}): #{args.join(' ')}"
end

def relocate_mz(path, load_segment)
  file = File.binread(path)
  raise 'not an MZ executable' unless file.start_with?('MZ')
  word = ->(at) { file.byteslice(at, 2).unpack1('v') }
  image = file.byteslice(word.call(8) * 16..)
  word.call(6).times do |i|
    off, seg = file.byteslice(word.call(24) + 4 * i, 4).unpack('v2')
    at = seg * 16 + off
    raise 'relocation outside image' if at + 2 > image.size
    image[at, 2] = [(image.byteslice(at, 2).unpack1('v') + load_segment) & 0xffff].pack('v')
  end
  image
end

models = ENV.fetch('MODELS', 'tiny small medium compact large').split
optimizations = ENV.fetch('OPTIMIZATIONS', 'O0 O2 Oz').split
old_sp = ENV.fetch('OLD_SP', '0x0ffc')
models.each do |model|
  optimizations.each do |opt|
    %w[iret tail].each do |mode|
      prefix = "#{out}/#{model}-#{opt}-#{mode}-#{old_sp}"
      common = [clang, '--target=ia16-pc-msdos', '-march=8086', "-mmemory-model=#{model}",
                "-#{opt}", '-ffreestanding', '-fno-builtin', '-fno-pic', '-fno-unwind-tables',
                '-fno-asynchronous-unwind-tables', '-nostdinc', '-I', "#{root}/clang/lib/Headers",
                '-DTEST_NESTED', "-DOLD_SP=#{old_sp}"]
      common << '-DTEST_SAME_SEGMENT_FOREIGN' if ENV['SAME_SEGMENT'] == '1'
      run!(*common, '-c', "#{__dir__}/handler.c", '-o', "#{prefix}-handler.o")
      run!(*common, '-x', 'assembler-with-cpp', "-DOLD_SP=#{old_sp}",
           "-DMODE=#{mode == 'tail' ? 1 : 0}", '-c', "#{__dir__}/start.S", '-o', "#{prefix}-start.o")
      run!(linker, '-m', 'elf_ia16', '--oformat=mz', '-T', "#{__dir__}/runtime.ld",
           "#{prefix}-handler.o", "#{prefix}-start.o", '-o', "#{prefix}.exe")
      image = relocate_mz("#{prefix}.exe", 0x07c0)
      abort "runtime exceeds 17 boot sectors: #{prefix}" if image.size > 17 * 512
      File.binwrite("#{prefix}.img", image.ljust(1_474_560, "\0"))
      debug = "#{prefix}.debug"
      qmp = "#{prefix}.qmp"
      abort "QMP path already exists: #{qmp}" if File.exist?(qmp)
      pid = Process.spawn(qemu, '-machine', 'isapc', '-cpu', '486', '-m', '2M', '-display', 'none',
             '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a',
             '-qmp', "unix:#{qmp},server=on,wait=off",
             '-drive', "file=#{prefix}.img,format=raw,if=floppy,readonly=on",
             '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
             '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04')
      begin
        File.write("#{prefix}.owner", "pid=#{pid}\nqmp=#{qmp}\n")
        _, guest_status = Process.wait2(pid)
        pid = nil
        status = guest_status.exitstatus
      ensure
        if pid
          begin
            Process.kill('TERM', pid)
            Process.wait(pid)
          rescue Errno::ESRCH, Errno::ECHILD
          end
        end
        File.unlink(qmp) if File.socket?(qmp)
      end
      abort "#{prefix}: guest exit #{status}" unless status == 33 && File.binread(debug).include?('PRIVATE-ISR PASS')
      puts "#{model} #{opt} #{mode}: PASS"
    end
  end
end
