#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort "usage: ruby #{$PROGRAM_NAME} TOOLCHAIN FRESH-OUTPUT [--native]" unless (2..3).cover?(ARGV.size) && (ARGV[2].nil? || ARGV[2] == '--native')
toolchain, output = ARGV.take(2).map { |p| File.expand_path(p) }
native = ARGV[2] == '--native'
source = File.expand_path(__dir__)
repo = File.expand_path('../../../..', source)
clang = File.join(toolchain, 'bin/clang')
ld = ENV.fetch('IA16_LINKER', File.join(toolchain, 'bin/ld.lld'))
objcopy = ENV.fetch('IA16_OBJCOPY', File.join(toolchain, 'bin/llvm-objcopy'))
headers = ENV['IA16_HEADERS']
resource, resource_status = Open3.capture2(clang, '-print-resource-dir')
abort 'clang did not report its resource directory' unless resource_status.success?
header = File.join(headers || File.join(resource.strip, 'include'), 'ia16intrin.h')
boot = File.join(repo, 'llvm/utils/ia16/interrupt-runtime/boot.asm')
probe = File.join(source, 'probe.c')
fixture = File.join(source, 'start.asm')
script = File.join(source, 'runtime.ld')
abort 'C caller contains assembly syntax' if File.read(probe).match?(/\b(?:asm|__asm__)\b/)
FileUtils.mkdir_p(File.dirname(output))
Dir.mkdir(output)
def command(argv)
  Shellwords.join(argv.map(&:to_s)).gsub('$', '$$')
end
def hash(path)
  Digest::SHA256.file(path).hexdigest
end
inputs = [clang, ld, objcopy, header, boot, probe, fixture, script, __FILE__]
initial = inputs.to_h { |path| [path, hash(path)] }
models = ENV.fetch('IA16_MODELS', 'tiny small').split
cpus = ENV.fetch('IA16_CPUS', '8086 i386').split
opts = ENV.fetch('IA16_OPTS', 'O0 O2 Oz').split
abort 'invalid lane selection' unless models.any? && (models - %w[tiny small]).empty? &&
  cpus.any? && (cpus - %w[8086 i386]).empty? && opts.any? && (opts - %w[O0 O2 Oz]).empty?
lanes = cpus.product(models, opts).map { |c, m, o| [c, m, o, false] }
lanes << [cpus.first, models.first, opts.first, true]
results = { 'inputs' => initial, 'native_ir_required' => native, 'lanes' => {} }
lanes.each do |cpu, model, opt, negative|
  name = [cpu, model, opt, (negative ? 'negative' : nil)].compact.join('-')
  lane = File.join(output, name)
  Dir.mkdir(lane)
  flags = ['--target=ia16-none-elf', "-march=#{cpu}", "-mmemory-model=#{model}",
           '-std=c23', "-#{opt}", '-ffreestanding', '-fno-builtin', '-fno-stack-protector',
           '-fno-asynchronous-unwind-tables', '-Werror']
  flags += ['-I', headers] if headers
  commands = {
    'boot' => ['nasm', '-f', 'bin', boot, '-o', 'boot.bin'],
    'fixture' => ['nasm', *(negative ? ['-DNEGATIVE_CONTROL'] : []), '-f', 'elf32', fixture, '-o', 'fixture.o'],
    'probe' => [clang, *flags, '-c', probe, '-o', 'probe.o'],
    'ir' => [clang, *flags, '-S', '-emit-llvm', probe, '-o', 'probe.ll'],
    'link' => [ld, '-m', 'elf_ia16', '-T', script, 'fixture.o', 'probe.o', '-o', 'runtime.elf'],
    'binary' => [objcopy, '-O', 'binary', 'runtime.elf', 'runtime.bin']
  }
  graph = commands.map { |name, argv| "rule #{name}\n  command = #{command(argv)}\n" }
  graph += ['build boot.bin: boot', 'build fixture.o: fixture', 'build probe.o: probe',
            'build probe.ll: ir', 'build runtime.elf: link fixture.o probe.o',
            'build runtime.bin: binary runtime.elf', 'default boot.bin runtime.bin probe.ll']
  File.write(File.join(lane, 'build.ninja'), graph.join("\n") + "\n")
  log, status = Open3.capture2e('ninja', '-C', lane)
  File.write(File.join(lane, 'build.log'), log)
  abort "#{name}: build failed; see #{lane}/build.log" unless status.success?
  ir = File.read(File.join(lane, 'probe.ll'))
  if native
    abort "#{name}: inline assembly in generated IR" if ir.match?(/\basm\b/)
    abort "#{name}: missing firmware intrinsics" unless ir.include?('@llvm.x86.ia16.firmware.register.frame')
  end
  payload = File.binread(File.join(lane, 'runtime.bin'))
  abort "#{name}: payload exceeds boot limit" if payload.bytesize > 8192
  image = File.join(lane, 'runtime.img')
  File.binwrite(image, (File.binread(File.join(lane, 'boot.bin')) + payload).ljust(1_474_560, "\0"))
  args = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-name', "ia16-far-push-#{name}",
          '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
          '-serial', 'none', '-monitor', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
          '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive', "file=#{image},format=raw,if=floppy"]
  result = { 'image_sha256' => hash(image) }
  Open3.popen2e(*args) do |input, stream, waiter|
    input.close
    owner = { 'pid' => waiter.pid, 'command' => args, 'image' => image, 'state' => 'running' }
    File.write(File.join(lane, 'guest-ownership.json'), JSON.pretty_generate(owner))
    begin
      log = stream.read
      status = waiter.value
      result['exit'] = status.exitstatus
      File.write(File.join(lane, 'qemu.log'), log)
    ensure
      if waiter.alive?
        begin
          Process.kill('TERM', waiter.pid)
        rescue Errno::ESRCH
        end
        waiter.join
      end
      owner['state'] = 'reaped'
      File.write(File.join(lane, 'guest-ownership.json'), JSON.pretty_generate(owner))
    end
  end
  ps, ps_status = Open3.capture2('ps', '-eo', 'args')
  abort 'cannot inspect process list' unless ps_status.success?
  abort "#{name}: guest remains" if ps.lines.any? { |line| line.include?('qemu-system-i386') && line.include?(image) }
  expected = negative ? 67 : 33
  abort "#{name}: expected #{expected}, got #{result['exit'].inspect}" unless result['exit'] == expected
  results['lanes'][name] = result
  File.write(File.join(output, 'results.json'), JSON.pretty_generate(results))
  puts "#{name}: exit #{result['exit']}"
end
results['final_inputs'] = inputs.to_h { |path| [path, hash(path)] }
File.write(File.join(output, 'results.json'), JSON.pretty_generate(results))
abort 'an input changed during the run' unless results['final_inputs'] == initial
