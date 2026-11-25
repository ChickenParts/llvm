# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'shellwords'
require 'json'
abort 'usage: ruby run.rb TOOLCHAIN OUTPUT [--baseline]' unless (2..3).cover?(ARGV.size)
compiler, out = ARGV.take(2).map { |p| File.expand_path(p) }
linker = ENV.fetch('IA16_LINKER', "#{compiler}/bin/ld.lld")
objcopy = ENV.fetch('IA16_OBJCOPY', "#{compiler}/bin/llvm-objcopy")
root = File.expand_path(__dir__)
boot = File.expand_path('../interrupt-runtime/boot.asm', __dir__)
resource_dir, resource_status = Open3.capture2("#{compiler}/bin/clang", '-print-resource-dir')
resource_dir = resource_dir.strip
abort "missing Clang resource directory: #{resource_dir}" unless
  resource_status.success? && File.directory?(resource_dir)
headers = ENV['IA16_HEADERS']
abort "missing IA16 headers directory: #{headers}" if headers && !File.directory?(headers)
def command(*args)
  args.map { |arg| Shellwords.escape(arg.to_s).gsub('$', '$$') }.join(' ')
end
def path(s)
  s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end
rows = []
arches = ARGV[2] == '--baseline' ? %w[8086] : %w[8086 i386 function386]
models = ENV.fetch('IA16_MODELS', 'tiny small medium compact large').split
valid_models = %w[tiny small medium compact large]
abort "unsupported memory model in #{models.inspect}" unless
  models.any? && (models - valid_models).empty?
arches.product(models, %w[O0 O2 Oz]).each do |arch, model, opt|
  lane = "#{out}/#{arch}-#{model}-#{opt}"
  FileUtils.mkdir_p(lane)
  cc = ["#{compiler}/bin/clang", '-resource-dir', resource_dir,
        '--target=ia16-none-elf', "-march=#{arch == 'i386' ? 'i386' : '8086'}",
        "-mmemory-model=#{model}", "-#{opt}", '-ffreestanding', '-fno-builtin',
        '-fno-stack-protector', '-fno-asynchronous-unwind-tables',
        '-fstack-usage', '-mllvm', '-verify-machineinstrs']
  cc << "-I#{headers}" if headers
  cc << '-DWIDE_FUNCTION' if arch == 'function386'
  nasm_flags = []
  nasm_flags << '-DWIDE' unless arch == '8086'
  nasm_flags << '-DDATA_FAR' if %w[compact large].include?(model)
  cc << '-DBASELINE' if ARGV[2] == '--baseline'
  File.write("#{lane}/build.ninja", <<~NINJA)
    rule compile
      command = #{command(*cc, '-c', "#{root}/calls.c", '-o', 'calls.o')}
    rule asmout
      command = #{command(*cc, '-S', "#{root}/calls.c", '-o', 'calls.s')}
    rule fixture
      command = #{command('nasm', *nasm_flags, '-f', 'elf32', "#{root}/start.asm", '-o', 'start.o')}
    rule boot
      command = #{command('nasm', '-f', 'bin', boot, '-o', 'boot.bin')}
    rule link
      command = #{command(linker, '-m', 'elf_ia16', '-T', "#{root}/runtime.ld", 'start.o', 'calls.o', '-o', 'runtime.elf')}
    rule binary
      command = #{command(objcopy, '-O', 'binary', 'runtime.elf', 'runtime.bin')}
    build calls.o: compile #{path(root + '/calls.c')} | #{path(compiler + '/bin/clang')}
    build calls.s: asmout #{path(root + '/calls.c')} | #{path(compiler + '/bin/clang')}
    build start.o: fixture #{path(root + '/start.asm')}
    build boot.bin: boot #{path(boot)}
    build runtime.elf: link start.o calls.o | #{path(root + '/runtime.ld')} #{path(linker)}
    build runtime.bin: binary runtime.elf | #{path(objcopy)}
    default runtime.bin boot.bin calls.s
  NINJA
  log, status = Open3.capture2e('ninja', '-C', lane)
  File.write("#{lane}/build.log", log)
  abort log unless status.success?
  payload = File.binread("#{lane}/runtime.bin")
  abort 'boot payload exceeds 8192 bytes' if payload.bytesize > 8192
  File.binwrite("#{lane}/runtime.img", (File.binread("#{lane}/boot.bin") + payload).ljust(1474560, "\0"))
  args = [ENV.fetch('QEMU_I386', 'qemu-system-i386'), '-machine', 'pc', '-cpu', '486',
          '-m', '16M', '-display', 'none', '-serial', 'none', '-monitor', 'none',
          '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
          '-drive', "file=#{lane}/runtime.img,format=raw,if=floppy", '-boot', 'a']
  log = nil
  status = nil
  Open3.popen2e(*args) do |input, stream, waiter|
    input.close
    owner = {pid: waiter.pid, image: "#{lane}/runtime.img", command: args,
             state: 'running'}
    File.write("#{lane}/guest-ownership.json", JSON.pretty_generate(owner) + "\n")
    begin
      log = stream.read
      status = waiter.value
    ensure
      if waiter.alive?
        Process.kill('TERM', waiter.pid)
        waiter.join
      end
      owner[:state] = 'reaped'
      File.write("#{lane}/guest-ownership.json", JSON.pretty_generate(owner) + "\n")
    end
  end
  File.write("#{lane}/qemu.log", args.shelljoin + "\n" + log)
  abort "FAIL #{arch}-#{model}-#{opt}: QEMU exit #{status.exitstatus}" unless status.exitstatus == 33
  rows << {arch: arch, model: model, opt: opt, exit: 33,
           payload_bytes: payload.bytesize}
  puts "PASS #{arch}-#{model}-#{opt}: BIOS clobbers, foreign SS, IF=0/1, DF clear; #{arch == '8086' ? 'all six API cases, both AX+FLAGS carry results' : 'compact upper-register preservation and AX+FLAGS results'}"
end
File.write("#{out}/results.json", JSON.pretty_generate(rows) + "\n")
