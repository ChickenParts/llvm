#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'shellwords'
require 'json'
require 'digest'
STDOUT.sync = true

root = File.expand_path(__dir__)
bin = File.realpath(ENV.fetch('IA16_BIN'))
out = File.expand_path(ENV.fetch('IA16_RUNS'))
models = ENV.fetch('IA16_MODELS', 'tiny small medium compact large').split
opts = ENV.fetch('IA16_OPTS', 'O0 O2').split
cpu = ENV.fetch('IA16_CPU', '8086')
frame_pointer = ENV['IA16_FRAME_POINTER'] == '1' ? '-fno-omit-frame-pointer' : '-fomit-frame-pointer'
FileUtils.mkdir_p(out)
results = {}
models.product(opts).each do |model, opt|
  lane = File.join(out, "#{model}-#{opt}")
  FileUtils.mkdir_p(lane)
  commands = {
    'boot' => ['nasm', '-f', 'bin', File.join(root, '../interrupt-runtime/boot.asm'), '-o', lane + '/boot.bin'],
    'fixture' => ['nasm', *(%w[medium large].include?(model) ? ['-DFAR_CODE'] : []), *(cpu == '8086' ? [] : ['-DGPR32']), '-f', 'elf32', root + '/start.asm', '-o', lane + '/start.o'],
    'compile' => [bin + '/clang', '--target=ia16-none-elf', "-march=#{cpu}", "-mmemory-model=#{model}", '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-fno-pic', frame_pointer, '-Werror', "-#{opt}", '-I', File.expand_path('../../../../clang/lib/Headers', root), '-c', root + '/calls.c', '-o', lane + '/calls.o'],
    'link' => [bin + '/ld.lld', '-m', 'elf_ia16', '-T', root + '/runtime.ld', lane + '/start.o', lane + '/calls.o', '-o', lane + '/runtime.elf'],
    'binary' => [bin + '/llvm-objcopy', '-O', 'binary', lane + '/runtime.elf', lane + '/runtime.bin']
  }
  graph = []
  commands.each do |name, args|
    graph << "rule #{name}\n  command = #{Shellwords.join(args).gsub('$', '$$')}\n"
    dependencies = {'boot'=>[], 'fixture'=>[], 'compile'=>[], 'link'=>['fixture','compile'], 'binary'=>['link']}.fetch(name)
    graph << "build #{name}: #{name} #{dependencies.join(' ')}\n"
  end
  graph << "build all: phony boot binary\ndefault all\n"
  File.write(lane + '/build.ninja', graph.join("\n"))
  output, status = Open3.capture2e('ninja', '-C', lane)
  File.write(lane + '/build.log', output)
  abort output unless status.success?
  payload = File.binread(lane + '/runtime.bin')
  abort 'payload exceeds loader capacity' if payload.bytesize > 8192
  image = lane + '/runtime.img'
  File.binwrite(image, (File.binread(lane + '/boot.bin') + payload).ljust(1_474_560, "\0"))
  args = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-machine', 'pc', '-cpu', '486',
    '-m', '16M', '-display', 'none', '-serial', 'none', '-monitor', 'none',
    '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
    '-debugcon', "file:#{lane}/debug.log",
    '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'a',
    '-qmp', "unix:#{lane}/qmp.sock,server=on,wait=off"]
  output = nil
  status = nil
  Open3.popen2e(*args) do |input, stream, waiter|
    input.close
    ownership = {pid: waiter.pid, image: image, command: args, state: 'running'}
    File.write(lane + '/guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
    begin
      output = stream.read
      status = waiter.value
    ensure
      if waiter.alive?
        Process.kill('TERM', waiter.pid)
        waiter.join
      end
      ownership[:state] = 'reaped'
      File.write(lane + '/guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
    end
  end
  File.write(lane + '/qemu.log', args.shelljoin + "\n" + output)
  results["#{model}-#{opt}"] = {exit: status.exitstatus,
    passed: status.exitstatus == 33, cpu_floor: cpu, image_sha256: Digest::SHA256.file(image).hexdigest}
  File.write(out + '/results.json', JSON.pretty_generate(results) + "\n")
  abort "FAIL #{model}/#{opt}: QEMU exit #{status.exitstatus}" unless status.exitstatus == 33
  puts "PASS #{model}/#{opt}: exact stack image, register/FLAGS results, distinct CS/DS/SS, SP=0, nested same-site call, hardretn and fresh call"
end
