#!/usr/bin/env ruby
# Link and execute an IA-16 small-model MZ program under constrained FreeDOS.
# QEMU uses an ISA debug-exit device, so no wall-clock timeout is needed.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require_relative 'check_mz'

options = {
  freedos: ENV['FREEDOS_IMAGE'],
  legacy_exe: nil,
  explicit_only: false,
}
parser = OptionParser.new do |opts|
  opts.banner = "Usage: #{$PROGRAM_NAME} TOOLCHAIN OUTPUT-DIRECTORY [options]"
  opts.on('--freedos IMAGE', 'Bootable FreeDOS 1.4 floppy image') { |value| options[:freedos] = value }
  opts.on('--legacy-exe EXE', 'Run an old MZ binary and expect low-memory EXEC failure') do |value|
    options[:legacy_exe] = value
  end
  opts.on('--explicit-only', 'Skip the built-in default-layout lane while it is under development') do
    options[:explicit_only] = true
  end
end
parser.parse!
abort parser.to_s unless ARGV.size == 2

toolchain, output = ARGV.map { |path| File.expand_path(path) }
output = File.expand_path(output)
abort('pass --freedos IMAGE or set FREEDOS_IMAGE') unless options[:freedos]
freedos = File.expand_path(options[:freedos])
source = __dir__
clang = File.join(toolchain, 'bin/clang')
lld = File.join(toolchain, 'bin/ld.lld')
nasm = ENV.fetch('NASM', 'nasm')
mcopy = ENV.fetch('MCOPY', 'mcopy')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')

def fail_with(message)
  abort message
end

def run_command(label, output, *command, expected: 0)
  stdout, stderr, status = Open3.capture3(*command)
  code = status.exitstatus
  File.write(File.join(output, "#{label}.log"),
             "$ #{command.join(' ')}\n#{stdout}#{stderr}\n[exit #{code.inspect}]\n")
  return [stdout, stderr, code] if expected == :any
  fail_with("#{label} exited #{code.inspect}, expected #{expected}; see #{File.join(output, "#{label}.log")}") unless code == expected
  [stdout, stderr, code]
end

def make_control_exe(code)
  file_bytes = 32 + code.bytesize
  pages = (file_bytes + 511) / 512
  last_page_bytes = file_bytes % 512
  # A 32-byte MZ header with no relocations, 0 minalloc, and a 24 KB maxalloc.
  words = [0x5a4d, last_page_bytes, pages, 0, 2, 0, 0x0600,
           0, 0x07f0, 0, 0, 0, 0x001c, 0]
  [words.pack('v*').ljust(32, "\0"), code].join
end

def copy_to_dos(mcopy, image, host_path, dos_name, output, label)
  run_command("#{label}-mcopy", output, mcopy, '-i', image, '-o', host_path, "::#{dos_name}")
end

def create_dos_image(output, source_image, parent_com, fallback_com, mz_path, label, mcopy)
  directory = File.join(output, label)
  FileUtils.mkdir_p(directory)
  disk = File.join(directory, 'freedos.img')
  FileUtils.cp(source_image, disk)
  batch = File.join(directory, 'FDAUTO.BAT')
  File.binwrite(batch, "@ECHO OFF\r\nMZRUN.COM\r\nMZFAIL.COM\r\n")
  copy_to_dos(mcopy, disk, parent_com, 'MZRUN.COM', output, "#{label}-parent")
  copy_to_dos(mcopy, disk, fallback_com, 'MZFAIL.COM', output, "#{label}-fallback")
  copy_to_dos(mcopy, disk, batch, 'FDAUTO.BAT', output, "#{label}-autoexec")
  copy_to_dos(mcopy, disk, mz_path, 'MZTEST.EXE', output, "#{label}-exe")
  disk
end

def boot_dos(output, qemu, disk, label, expected_exit)
  debug_log = File.join(output, "#{label}-debug.log")
  qemu_log = File.join(output, "#{label}-qemu.log")
  command = [qemu, '-machine', 'pc', '-m', '16', '-display', 'none', '-monitor', 'none',
             '-serial', 'none', '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-debugcon', "file:#{debug_log}", '-global', 'isa-debugcon.iobase=0xe9',
             '-drive', "file=#{disk},format=raw,if=floppy", '-boot', 'order=a']
  stdout, stderr, status = Open3.capture3(*command)
  code = status.exitstatus
  File.write(qemu_log, "$ #{command.join(' ')}\n#{stdout}#{stderr}\n[exit #{code.inspect}]\n")
  guest_log = File.file?(debug_log) ? File.binread(debug_log) : '(no debugcon output)'
  unless code == expected_exit
    fail_with("#{label} QEMU exit #{code.inspect}, expected #{expected_exit}; guest output: #{guest_log.inspect}")
  end
  puts "PASS #{label}: QEMU exit #{code}; guest output #{guest_log.inspect}"
  { exit: code, guest_output: guest_log, disk_sha256: Digest::SHA256.file(disk).hexdigest }
end

FileUtils.mkdir_p(output)
fail_with("missing FreeDOS image #{freedos}") unless File.file?(freedos)
fail_with("missing compiler #{clang}") unless File.file?(clang)
fail_with("missing linker #{lld}") unless File.file?(lld)

run_command('assemble-parent', output, nasm, '-f', 'bin', File.join(source, 'dos-parent.asm'),
            '-o', File.join(output, 'MZRUN.COM'))
run_command('assemble-fallback', output, nasm, '-f', 'bin', File.join(source, 'fallback.asm'),
            '-o', File.join(output, 'MZFAIL.COM'))
run_command('assemble-control', output, nasm, '-f', 'bin', File.join(source, 'control.asm'),
            '-o', File.join(output, 'control.bin'))
run_command('assemble-control-failure', output, nasm, '-f', 'bin',
            File.join(source, 'control-failure.asm'), '-o', File.join(output, 'control-failure.bin'))
control_exe = File.join(output, 'control.exe')
File.binwrite(control_exe, make_control_exe(File.binread(File.join(output, 'control.bin'))))
control_failure_exe = File.join(output, 'control-failure.exe')
File.binwrite(control_failure_exe, make_control_exe(File.binread(File.join(output, 'control-failure.bin'))))

# Validate the DOS EXEC parent and disk before using any linker-produced MZ file.
control_disk = create_dos_image(output, freedos, File.join(output, 'MZRUN.COM'),
                                File.join(output, 'MZFAIL.COM'), control_exe, 'control', mcopy)
results = { control: boot_dos(output, qemu, control_disk, 'control', 33) }
failure_disk = create_dos_image(output, freedos, File.join(output, 'MZRUN.COM'),
                                File.join(output, 'MZFAIL.COM'), control_failure_exe,
                                'control-failure', mcopy)
results[:control_failure] = boot_dos(output, qemu, failure_disk, 'control-failure', 35)

if options[:legacy_exe]
  legacy_exe = File.expand_path(options[:legacy_exe])
  fail_with("missing legacy MZ executable #{legacy_exe}") unless File.file?(legacy_exe)
  header = MZRuntime::Header.parse(legacy_exe)
  File.write(File.join(output, 'legacy-header.json'), JSON.pretty_generate(header) + "\n")
  total_minimum = header[:load_paragraphs] + header[:minalloc]
  fail_with("legacy EXE only needs #{total_minimum} paragraphs; this lane expects it to exceed about 24 KB") if total_minimum <= 0x5ff
  legacy_disk = create_dos_image(output, freedos, File.join(output, 'MZRUN.COM'),
                                 File.join(output, 'MZFAIL.COM'), legacy_exe, 'legacy', mcopy)
  results[:legacy] = boot_dos(output, qemu, legacy_disk, 'legacy', 37)
  File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
  puts "RED legacy MZ: DOS rejected EXEC under the ~24 KB memory cap before entering the child"
  exit 0
end

flags = ['--target=ia16-pc-msdos', '-march=8086', '-mmemory-model=small',
         '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-O1']
start_object = File.join(output, 'start.o')
payload_good = File.join(output, 'payload-good.o')
payload_bad = File.join(output, 'payload-bad.o')
run_command('compile-start', output, clang, *flags, '-c', File.join(source, 'start.S'), '-o', start_object)
run_command('compile-payload-good', output, clang, *flags, '-c', File.join(source, 'payload.c'), '-o', payload_good)
run_command('compile-payload-bad', output, clang, *flags, '-DMZ_BAD_POINTER=1', '-c',
            File.join(source, 'payload.c'), '-o', payload_bad)

runtime_script = File.join(source, 'runtime.ld')
expected = { cs: 0, ip: 0x28, ss: 0x100, sp: 0x2000,
             dgroup_origin: 0x1000, memory_paragraphs: 0x5ff }
%w[good bad].each do |kind|
  payload = kind == 'good' ? payload_good : payload_bad
  exe = File.join(output, "#{kind}.exe")
  run_command("link-#{kind}", output, lld, '-m', 'elf_ia16', '--oformat=mz', '-T', runtime_script,
              start_object, payload, '-o', exe)
  begin
    header = MZRuntime::Header.verify(exe, **expected)
  rescue ArgumentError => error
    File.write(File.join(output, "#{kind}-header-failure.log"), "#{error.message}\n")
    raise
  end
  File.write(File.join(output, "#{kind}-header.json"), JSON.pretty_generate(header) + "\n")
  disk = create_dos_image(output, freedos, File.join(output, 'MZRUN.COM'),
                          File.join(output, 'MZFAIL.COM'), exe, kind, mcopy)
  results[kind.to_sym] = boot_dos(output, qemu, disk, kind, kind == 'good' ? 33 : 35)
end

unless options[:explicit_only]
  default_exe = File.join(output, 'default-good.exe')
  run_command('link-default-good', output, lld, '-m', 'elf_ia16', '--oformat=mz',
              start_object, payload_good, '-o', default_exe)
  begin
    header = MZRuntime::Header.verify_default_small_model(default_exe, memory_paragraphs: 0x5ff)
  rescue ArgumentError => error
    File.write(File.join(output, 'default-header-failure.log'), "#{error.message}\n")
    raise
  end
  File.write(File.join(output, 'default-header.json'), JSON.pretty_generate(header) + "\n")
  disk = create_dos_image(output, freedos, File.join(output, 'MZRUN.COM'),
                          File.join(output, 'MZFAIL.COM'), default_exe, 'default', mcopy)
  results[:default] = boot_dos(output, qemu, disk, 'default', 33)
end

File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
puts "MZ fixture PASS: nonzero entry, explicit/default DGROUP stacks, initialized data, cleared BSS, near indirect call"
