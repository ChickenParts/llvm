#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort 'usage: ruby run.rb PRIVATE_LLVM_BUILD OUTPUT_ROOT' unless ARGV.length == 2

llvm = File.expand_path(ARGV[0])
shared_llvm = File.expand_path(ENV.fetch('SHARED_LLVM_BUILD', '/mnt/build/llvm/powerpc'))
out = File.expand_path(ARGV[1])
src = File.expand_path(__dir__)
clang = File.join(llvm, 'bin', 'clang-24')
llc = File.join(llvm, 'bin', 'llc')
opt = File.join(shared_llvm, 'bin', 'opt')
linker = File.join(shared_llvm, 'bin', 'ld.lld')
nasm_name = ENV.fetch('NASM', 'nasm')
ninja_name = ENV.fetch('NINJA', 'ninja')
qemu_name = ENV.fetch('QEMU_I386', 'qemu-system-i386')

def resolve_executable(name)
  return File.expand_path(name) if name.include?(File::SEPARATOR)
  ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).each do |directory|
    candidate = File.join(directory, name)
    return candidate if File.file?(candidate) && File.executable?(candidate)
  end
  abort "missing executable on PATH: #{name}"
end

nasm = resolve_executable(nasm_name)
ninja = resolve_executable(ninja_name)
qemu = resolve_executable(qemu_name)
[clang, llc, opt, linker].each do |tool|
  abort "missing executable: #{tool}" unless File.executable?(tool)
end

def ninja_command(*args)
  Shellwords.join(args.map(&:to_s)).gsub('$', '$$')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

all_lanes = [
  {name: '8086-O0', march: '8086', opt: 'O0'},
  {name: '8086-O2', march: '8086', opt: 'O2'},
  {name: '8086-Oz', march: '8086', opt: 'Oz'},
  {name: 'i386-O2', march: 'i386', opt: 'O2'},
  {name: 'lto-8086-O2', march: '8086', opt: 'O2', lto: true}
]
selected = ENV['IA16_IRET_TAILCHAIN_LANES']&.split(',')&.map(&:strip)&.reject(&:empty?)
lanes = selected ? all_lanes.select { |lane| selected.include?(lane[:name]) } : all_lanes
abort "unknown lane: #{(selected - all_lanes.map { |lane| lane[:name] }).join(', ')}" if selected && lanes.size != selected.size

FileUtils.mkdir_p(out)
lanes.each do |lane_config|
  lane = File.join(out, lane_config[:name])
  FileUtils.mkdir_p(lane)
  c_source = File.join(src, 'runtime.c')
  intrinsics = File.expand_path('../../../../clang/lib/Headers', src)
  c_flags = [clang, '--target=ia16-none-elf', "-march=#{lane_config[:march]}",
             '-mmemory-model=small', '-std=gnu23', "-#{lane_config[:opt]}",
             '-ffreestanding', '-fno-stack-protector', '-fno-pic', '-fno-pie',
             '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
             '-I', intrinsics]
  assemble_driver = ninja_command(nasm, '-f', 'elf32', File.join(src, 'fixture.asm'),
                                  '-o', 'fixture.o')
  assemble_boot = ninja_command(nasm, '-f', 'bin', File.join(src, 'boot.asm'),
                                '-o', 'boot.bin')

  if lane_config[:lto]
    compile = ninja_command(*c_flags, '-flto=full', '-emit-llvm', '-c', c_source,
                            '-o', 'runtime.bc')
    optimize = ninja_command(opt, '-O2', 'runtime.bc', '-o', 'runtime.opt.bc')
    codegen = ninja_command(llc, '-mtriple=ia16-none-elf', '-mcpu=8086',
                            '-target-abi=small', '-O2', '-filetype=obj',
                            'runtime.opt.bc', '-o', 'runtime.o')
    build_rules = <<~NINJA
      rule compile_c
        command = #{compile}
        description = CLANG LTO runtime.bc
      rule optimize_ir
        command = #{optimize}
        description = OPT runtime.opt.bc
      rule codegen
        command = #{codegen}
        description = LLC runtime.o
      build runtime.bc: compile_c #{ninja_path(c_source)} | #{ninja_path(clang)}
      build runtime.opt.bc: optimize_ir runtime.bc | #{ninja_path(opt)}
      build runtime.o: codegen runtime.opt.bc | #{ninja_path(llc)}
    NINJA
  else
    compile = ninja_command(*c_flags, '-c', c_source, '-o', 'runtime.o')
    build_rules = <<~NINJA
      rule compile_c
        command = #{compile}
        description = CLANG runtime.o
      build runtime.o: compile_c #{ninja_path(c_source)} | #{ninja_path(clang)}
    NINJA
  end

  link = ninja_command(linker, '-m', 'elf_ia16', '--oformat=binary',
                       '-T', File.join(src, 'runtime.ld'), '-o', 'payload.bin',
                       'fixture.o', 'runtime.o')
  package = ninja_command('ruby', '-e',
                          'boot=File.binread(ARGV[0]); payload=File.binread(ARGV[1]); abort "payload exceeds 8KB" if payload.bytesize > 8192; File.binwrite(ARGV[2], (boot + payload).ljust(1_474_560, "\\0"))',
                          'boot.bin', 'payload.bin', 'runtime.img')
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule assemble_driver
      command = #{assemble_driver}
      description = NASM fixture.o
    rule assemble_boot
      command = #{assemble_boot}
      description = NASM boot.bin
    rule link_payload
      command = #{link}
      description = LLD payload.bin
    rule package_image
      command = #{package}
      description = PACK runtime.img
    #{build_rules}
    build fixture.o: assemble_driver #{ninja_path(File.join(src, 'fixture.asm'))} | #{ninja_path(nasm)}
    build boot.bin: assemble_boot #{ninja_path(File.join(src, 'boot.asm'))} | #{ninja_path(nasm)}
    build payload.bin: link_payload runtime.o fixture.o | #{ninja_path(File.join(src, 'runtime.ld'))} #{ninja_path(linker)}
    build runtime.img: package_image boot.bin payload.bin
    default runtime.img
  NINJA

  build_log, build_status = Open3.capture2e(ninja, '-C', lane)
  File.write(File.join(lane, 'build.log'), build_log)
  abort "build failed for #{lane_config[:name]}:\n#{build_log}" unless build_status.success?

  debug = File.join(lane, 'debug.log')
  qemu_args = [qemu, '-machine', 'isapc', '-cpu', '486', '-m', '2M', '-display', 'none',
               '-monitor', 'none', '-serial', 'none', '-no-reboot', '-nic', 'none',
               '-boot', 'a', '-drive', "file=#{File.join(lane, 'runtime.img')},format=raw,if=floppy,readonly=on",
               '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
               '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
  owner_path = File.join(lane, 'guest-ownership.json')
  owner = {state: 'starting', command: qemu_args, image: File.join(lane, 'runtime.img')}
  File.write(owner_path, JSON.pretty_generate(owner) + "\n")
  pid = Process.spawn(*qemu_args)
  owner[:pid] = pid
  owner[:state] = 'running'
  File.write(owner_path, JSON.pretty_generate(owner) + "\n")
  begin
    _, status = Process.wait2(pid)
  ensure
    owner[:state] = 'reaped'
    owner[:exit_status] = status&.exitstatus
    File.write(owner_path, JSON.pretty_generate(owner) + "\n")
  end
  debug_log = File.exist?(debug) ? File.binread(debug) : ''
  abort "#{lane_config[:name]}: guest exit #{status.exitstatus}; log=#{debug_log.inspect}" unless
    status.exitstatus == 33 && debug_log.include?('IA16-IRET-TAILCHAIN-PASS')
  puts "PASS #{lane_config[:name]}: IRET/tailchain, nesting, ordinary and loadds"
end
