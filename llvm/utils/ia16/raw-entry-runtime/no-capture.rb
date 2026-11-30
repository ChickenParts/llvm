#!/usr/bin/env ruby
# Validate compact IA16 raw entry with headless BIOS boot and owned QEMU guests.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'

Process.setrlimit(:CORE, 0)

abort "Usage: #{$PROGRAM_NAME} TOOLCHAIN NEW-OUTPUT-DIRECTORY" unless ARGV.size == 2
toolchain, output = ARGV.map { |path| File.expand_path(path) }
abort "Output directory already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)

source = File.expand_path(__dir__)
compiler = File.join(toolchain, 'bin/clang')
linker = File.join(toolchain, 'bin/ld.lld')
nasm = ENV.fetch('NASM', 'nasm')
qemu = ENV.fetch('QEMU_I386', 'qemu-system-i386')

def command(*args)
  args.map { |arg| Shellwords.escape(arg.to_s) }.join(' ').gsub('$', '$$')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

packer = File.join(output, 'pack-image.rb')
File.write(packer, <<~'RUBY')
  boot, stage2, payload, image = ARGV
  boot_bytes = File.binread(boot)
  stage2_bytes = File.binread(stage2)
  payload_bytes = File.binread(payload)
  abort 'invalid boot sector' unless boot_bytes.bytesize == 512 && boot_bytes.byteslice(510, 2) == "\x55\xaa".b
  abort 'invalid stage-two sector' unless stage2_bytes.bytesize == 512
  abort 'payload exceeds four-sector read range' if payload_bytes.bytesize > 4 * 512
  bytes = boot_bytes + ("\0".b * 512) + stage2_bytes + payload_bytes.ljust(4 * 512, "\0".b)
  File.binwrite(image, bytes.ljust(1474560, "\0".b))
RUBY

results = []
owned_pids = []
source_files = %w[no-capture.c no-capture-start.asm no-capture-stage2.asm
                  no-capture-state.asm no-capture.ld no-capture.rb]
source_hashes = source_files.to_h do |name|
  [name, Digest::SHA256.file(File.join(source, name)).hexdigest]
end

[0, 1].product([0, 1], [0, 1]).each do |clear_df, enable_if, bios_form|
  cs = bios_form.zero? ? 0 : 0x07c0
  name = "df#{clear_df}-if#{enable_if}-cs#{format('%04x', cs)}"
  lane = File.join(output, name)
  FileUtils.mkdir_p(lane)

  cc = [compiler, '--target=ia16-none-elf', '-march=8086', '-mmemory-model=small',
        '-std=c23', '-O0', '-ffreestanding', '-fno-builtin', '-fno-pic',
        '-fno-stack-protector', '-fno-unwind-tables',
        '-fno-asynchronous-unwind-tables', '-mllvm', '-verify-machineinstrs',
        "-DTEST_CLEAR_DIRECTION=#{clear_df}", "-DTEST_ENABLE_IF=#{enable_if}",
        "-DTEST_EXPECTED_CS=#{cs}"]
  start = File.join(source, 'no-capture-start.asm')
  stage2 = File.join(source, 'no-capture-stage2.asm')
  state_source = File.join(source, 'no-capture-state.asm')
  entry = File.join(source, 'no-capture.c')
  script = File.join(source, 'no-capture.ld')
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule compile
      command = #{command(*cc, '-c', entry, '-o', 'runtime.o')}
    rule link
      command = #{command(linker, '-m', 'elf_ia16', '--no-undefined', '-T', script, '--oformat=binary', 'runtime.o', 'state.o', '-o', 'payload.bin')}
    rule start
      command = #{command(nasm, '-f', 'bin', start, '-o', 'boot.bin')}
    rule stage2
      command = #{command(nasm, '-f', 'bin', "-DBIOS_FORM=#{bios_form}", stage2, '-o', 'stage2.bin')}
    rule state
      command = #{command(nasm, '-f', 'elf32', "-DTEST_EXPECTED_CS=#{cs}", state_source, '-o', 'state.o')}
    rule image
      command = #{command(RbConfig.ruby, packer, 'boot.bin', 'stage2.bin', 'payload.bin', 'runtime.img')}
    build runtime.o: compile #{ninja_path(entry)} | #{ninja_path(compiler)}
    build state.o: state #{ninja_path(state_source)}
    build payload.bin: link runtime.o state.o | #{ninja_path(linker)} #{ninja_path(script)}
    build boot.bin: start #{ninja_path(start)}
    build stage2.bin: stage2 #{ninja_path(stage2)}
    build runtime.img: image boot.bin stage2.bin payload.bin | #{ninja_path(packer)}
  NINJA

  build_log, build_status = Open3.capture2e('ninja', '-C', lane, 'runtime.img')
  File.write(File.join(lane, 'build.log'), "ninja -C #{lane.shellescape} runtime.img\n#{build_log}")
  abort "Ninja failed; see #{File.join(lane, 'build.log')}" unless build_status.success?

  payload = File.join(lane, 'payload.bin')
  payload_bytes = File.binread(payload)
  abort "payload exceeds stage-two read limit: #{payload_bytes.bytesize} bytes" if payload_bytes.bytesize > 4 * 512
  image = File.join(lane, 'runtime.img')
  qemu_args = [qemu, '-machine', 'pc', '-cpu', '486', '-m', '16M',
               '-display', 'none', '-serial', 'none', '-monitor', 'none',
               '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
               '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'a']
  qemu_log = nil
  qemu_status = nil
  owner_path = File.join(lane, 'guest-ownership.json')
  Open3.popen2e(*qemu_args) do |input, stream, waiter|
    input.close
    owned_pids << waiter.pid
    owner = {pid: waiter.pid, image: image, command: qemu_args, state: 'running'}
    File.write(owner_path, JSON.pretty_generate(owner) + "\n")
    begin
      qemu_log = stream.read
      qemu_status = waiter.value
    ensure
      if waiter.alive?
        Process.kill('TERM', waiter.pid)
        waiter.join
      end
      owner[:state] = 'reaped'
      File.write(owner_path, JSON.pretty_generate(owner) + "\n")
    end
  end
  File.write(File.join(lane, 'qemu.log'), "$ #{qemu_args.shelljoin}\n#{qemu_log}\nexit: #{qemu_status.exitstatus.inspect}\n")
  abort "QEMU failed for #{name}; see #{File.join(lane, 'qemu.log')}" unless qemu_status.exitstatus == 33

  results << {lane: name, bios_cs: cs, clear_df: clear_df, enable_if: enable_if,
              qemu_exit: qemu_status.exitstatus, payload_bytes: payload_bytes.bytesize,
              payload_sha256: Digest::SHA256.file(payload).hexdigest,
              image_sha256: Digest::SHA256.file(image).hexdigest}
  puts "PASS #{name}: stack, segments, FLAGS, locals, calls, and old-stack canaries"
end

ps_output, ps_status = Open3.capture2e('ps', '-eo', 'pid=,args=')
File.write(File.join(output, 'host-processes.log'), ps_output)
abort 'host process listing failed' unless ps_status.success?
active_owned = ps_output.lines.select do |line|
  owned_pids.include?(line.split.first.to_i)
end
abort "owned QEMU process remains active:\n#{active_owned.join}" unless active_owned.empty?

File.write(File.join(output, 'results.json'), JSON.pretty_generate(
  source_sha256: source_hashes, qemu_pids: owned_pids, guests_reaped: true,
  lanes: results) + "\n")
puts "PASS: #{results.size} no-capture BIOS entry lanes; all owned QEMU guests reaped"
