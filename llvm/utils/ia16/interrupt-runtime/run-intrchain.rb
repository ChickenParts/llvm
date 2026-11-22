# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort 'usage: ruby run-intrchain.rb TOOLCHAIN OUTPUT' unless ARGV.length == 2

toolchain = File.expand_path(ARGV[0])
output_root = File.expand_path(ARGV[1])
source_root = File.expand_path(__dir__)

def resolve_executable(name)
  return File.expand_path(name) if name.include?(File::SEPARATOR)

  ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).each do |directory|
    candidate = File.join(directory, name)
    return candidate if File.file?(candidate) && File.executable?(candidate)
  end
  abort "missing executable on PATH: #{name}"
end

clang = File.join(toolchain, 'bin', 'clang')
linker = File.join(toolchain, 'bin', 'ld.lld')
objcopy = File.join(toolchain, 'bin', 'llvm-objcopy')
nasm = resolve_executable(ENV.fetch('NASM', 'nasm'))
ninja = resolve_executable(ENV.fetch('NINJA', 'ninja'))
qemu = resolve_executable(ENV.fetch('QEMU_I386', 'qemu-system-i386'))
[clang, linker, objcopy].each do |tool|
  abort "missing executable: #{tool}" unless File.executable?(tool)
end

def ninja_command(*args)
  Shellwords.join(args.map(&:to_s)).gsub('$', '$$')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

available_profiles = [
  {name: 'af-positive', input: '0x0757', returned: '0x0456'},
  {name: 'af-return-set', input: '0x0747', returned: '0x0456'},
  {name: 'default', input: '0x0747', returned: '0x0446'}
]
selected_names = ENV['IA16_FLAGS_PROFILES']&.split(',')&.map(&:strip)&.reject(&:empty?)
if selected_names
  unknown_names = selected_names - available_profiles.map { |profile| profile[:name] }
  abort "unknown FLAGS profile(s): #{unknown_names.join(', ')}" unless unknown_names.empty?
  abort 'IA16_FLAGS_PROFILES selected no profiles' if selected_names.empty?
  abort 'duplicate FLAGS profile in IA16_FLAGS_PROFILES' unless selected_names.uniq == selected_names
  profiles = selected_names.map do |name|
    available_profiles.find { |profile| profile[:name] == name }
  end
else
  profiles = available_profiles
end
modes = [
  {name: 'direct-ss', define: nil},
  {name: 'plain-local', define: 'PLAIN_LOCAL_POINTER'},
  {name: 'opaque-ss', define: 'OPAQUE_SS_POINTER'}
]
optimizations = %w[0 2 z]
results = []
results_name = selected_names ? "results-#{selected_names.join('-')}.json" : 'results.json'
results_path = File.join(output_root, results_name)

profiles.product(modes, optimizations).each do |profile, mode, optimization|
  lane = File.join(output_root, profile[:name], "#{mode[:name]}-O#{optimization}")
  FileUtils.mkdir_p(lane)

  cflags = [
    clang, '--target=ia16-none-elf', '-march=8086', '-mmemory-model=small',
    '-std=gnu23', "-O#{optimization}", '-ffreestanding',
    '-fno-stack-protector', '-Werror',
    "-DCHAIN_INPUT_FLAGS=#{profile[:input]}",
    "-DCHAIN_RETURN_FLAGS=#{profile[:returned]}"
  ]
  cflags << "-D#{mode[:define]}" if mode[:define]

  c_source = File.join(source_root, 'intrchain.c')
  asm_source = File.join(source_root, 'intrchain.asm')
  boot_source = File.join(source_root, 'boot.asm')
  linker_script = File.join(source_root, 'runtime.ld')
  fixture_defines = [
    "-DCHAIN_INPUT_FLAGS=#{profile[:input]}",
    "-DCHAIN_RETURN_FLAGS=#{profile[:returned]}"
  ]

  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule compile_object
      command = #{ninja_command(*cflags, '-c', c_source, '-o', 'runtime.o')}
      description = CLANG runtime.o
    rule emit_ir
      command = #{ninja_command(*cflags, '-S', '-emit-llvm', c_source, '-o', 'runtime.ll')}
      description = CLANG runtime.ll
    rule emit_assembly
      command = #{ninja_command(*cflags, '-S', c_source, '-o', 'runtime.s')}
      description = CLANG runtime.s
    rule assemble_fixture
      command = #{ninja_command(nasm, '-f', 'elf32', *fixture_defines, asm_source, '-o', 'intrchain-fixture.o')}
      description = NASM intrchain-fixture.o
    rule assemble_boot
      command = #{ninja_command(nasm, '-f', 'bin', boot_source, '-o', 'boot.bin')}
      description = NASM boot.bin
    rule link
      command = #{ninja_command(linker, '-m', 'elf_ia16', '-T', linker_script, 'intrchain-fixture.o', 'runtime.o', '-o', 'runtime.elf')}
      description = LLD runtime.elf
    rule binary
      command = #{ninja_command(objcopy, '-O', 'binary', 'runtime.elf', 'runtime.bin')}
      description = OBJCOPY runtime.bin
    build runtime.o: compile_object #{ninja_path(c_source)} | #{ninja_path(clang)}
    build runtime.ll: emit_ir #{ninja_path(c_source)} | #{ninja_path(clang)}
    build runtime.s: emit_assembly #{ninja_path(c_source)} | #{ninja_path(clang)}
    build intrchain-fixture.o: assemble_fixture #{ninja_path(asm_source)} | #{ninja_path(nasm)}
    build boot.bin: assemble_boot #{ninja_path(boot_source)} | #{ninja_path(nasm)}
    build runtime.elf: link runtime.o intrchain-fixture.o | #{ninja_path(linker_script)} #{ninja_path(linker)}
    build runtime.bin: binary runtime.elf | #{ninja_path(objcopy)}
    default runtime.bin boot.bin runtime.ll runtime.s
  NINJA

  build_log, build_status = Open3.capture2e(ninja, '-C', lane)
  File.write(File.join(lane, 'build.log'), build_log)
  abort "build failed for #{profile[:name]} #{mode[:name]} O#{optimization}:\n#{build_log}" unless build_status.success?

  payload = File.binread(File.join(lane, 'runtime.bin'))
  abort "runtime payload too large in #{lane}: #{payload.bytesize} bytes" if payload.bytesize > 8192
  image_path = File.join(lane, 'runtime.img')
  File.binwrite(image_path,
                (File.binread(File.join(lane, 'boot.bin')) + payload).ljust(1_474_560, "\0"))

  qemu_args = [
    qemu, '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
    '-serial', 'none', '-monitor', 'none', '-no-reboot', '-nic', 'none',
    '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
    '-drive', "file=#{image_path},format=raw,if=floppy", '-boot', 'a'
  ]
  qemu_log = nil
  qemu_status = nil
  owner = {
    pid: nil, command: qemu_args, image: image_path, profile: profile[:name],
    mode: mode[:name], optimization: optimization, state: 'starting'
  }
  ownership_path = File.join(lane, 'guest-ownership.json')
  File.write(ownership_path, JSON.pretty_generate(owner) + "\n")
  Open3.popen2e(*qemu_args) do |input, stream, waiter|
    input.close
    owner[:pid] = waiter.pid
    owner[:state] = 'running'
    File.write(ownership_path, JSON.pretty_generate(owner) + "\n")
    begin
      qemu_log = stream.read
      qemu_status = waiter.value
    ensure
      if waiter.alive?
        Process.kill('TERM', waiter.pid)
        waiter.join
      end
      owner[:state] = 'reaped'
      owner[:exit_status] = qemu_status.exitstatus if qemu_status
      File.write(ownership_path, JSON.pretty_generate(owner) + "\n")
    end
  end
  File.write(File.join(lane, 'qemu.log'), qemu_args.shelljoin + "\n" + qemu_log)
  unless qemu_status.exitstatus == 33
    abort "FAIL #{profile[:name]} #{mode[:name]} O#{optimization}: QEMU exit #{qemu_status.exitstatus}; see #{lane}/qemu.log"
  end

  results << {
    profile: profile[:name], mode: mode[:name], optimization: "O#{optimization}",
    input_flags: profile[:input], returned_flags: profile[:returned],
    exit: qemu_status.exitstatus, payload_bytes: payload.bytesize
  }
  File.write(results_path, JSON.pretty_generate(results) + "\n")
  puts "PASS #{profile[:name]} #{mode[:name]} O#{optimization}: input #{profile[:input]}, returned #{profile[:returned]}"
end
