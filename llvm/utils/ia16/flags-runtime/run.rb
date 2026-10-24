#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'shellwords'

options = {
  nasm: ENV.fetch('NASM', 'nasm'),
  ld: ENV.fetch('IA16_LD', 'ld'),
  ninja: ENV.fetch('NINJA', 'ninja'),
}
OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb --llvm-build DIR --header-root DIR --output DIR [--nasm PATH] [--ld PATH] [--ninja PATH]'
  parser.on('--llvm-build DIR', 'LLVM build containing bin/clang and bin/llvm-objcopy') do |value|
    options[:llvm_build] = value
  end
  parser.on('--header-root DIR', 'Directory containing the candidate ia16intrin.h') do |value|
    options[:header_root] = value
  end
  parser.on('--output DIR', 'Build output directory below /mnt/build/llvm') do |value|
    options[:output] = value
  end
  parser.on('--nasm PATH', 'NASM executable (defaults to $NASM or nasm)') do |value|
    options[:nasm] = value
  end
  parser.on('--ld PATH', 'GNU ld executable (defaults to $IA16_LD or ld)') do |value|
    options[:ld] = value
  end
  parser.on('--ninja PATH', 'Ninja executable (defaults to $NINJA or ninja)') do |value|
    options[:ninja] = value
  end
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
%i[llvm_build header_root output].each do |key|
  abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
end

root = File.expand_path(__dir__)
llvm_build = File.expand_path(options.fetch(:llvm_build))
header_root = File.expand_path(options.fetch(:header_root))
output = File.expand_path(options.fetch(:output))
llvm_root = '/mnt/build/llvm'
unless output.start_with?("#{llvm_root}/")
  abort "use an output directory below #{llvm_root}: #{output}"
end
abort "LLVM build does not exist: #{llvm_build}" unless File.directory?(llvm_build)
abort "header root does not exist: #{header_root}" unless File.directory?(header_root)
overlaps = lambda do |left, right|
  left == right || left.start_with?("#{right}/") || right.start_with?("#{left}/")
end
if [llvm_build, header_root, root].any? { |input| overlaps.call(output, input) }
  abort 'output directory must not overlap the LLVM build, candidate header root, or fixture sources'
end

clang = File.join(llvm_build, 'bin/clang')
objcopy = File.join(llvm_build, 'bin/llvm-objcopy')
nm = File.join(llvm_build, 'bin/llvm-nm')
header = File.join(header_root, 'ia16intrin.h')
abort "missing Clang executable: #{clang}" unless File.file?(clang) && File.executable?(clang)
abort "missing llvm-objcopy executable: #{objcopy}" unless
  File.file?(objcopy) && File.executable?(objcopy)
abort "missing llvm-nm executable: #{nm}" unless File.file?(nm) && File.executable?(nm)
abort "missing candidate IA16 header: #{header}" unless File.file?(header)

def resolve_executable(command)
  candidate = if command.include?(File::SEPARATOR)
                File.expand_path(command)
              else
                ENV.fetch('PATH', '').split(File::PATH_SEPARATOR)
                   .map { |directory| File.join(directory, command) }
                   .find { |path| File.file?(path) && File.executable?(path) }
              end
  abort "executable not found: #{command}" unless
    candidate && File.file?(candidate) && File.executable?(candidate)
  candidate
end

nasm = resolve_executable(options.fetch(:nasm))
linker_path = resolve_executable(options.fetch(:ld))
ninja_executable = resolve_executable(options.fetch(:ninja))

files = {
  flags_c: File.join(root, 'flags.c'),
  start_asm: File.join(root, 'start.asm'),
  guard_asm: File.join(root, 'flags-386-guard.asm'),
  boot_asm: File.join(root, 'boot.asm'),
  floppy_linker: File.join(root, 'floppy.ld'),
  com_linker: File.join(root, 'com.ld'),
  floppy_packer: File.join(root, 'pack-floppy.rb'),
  run_helper: File.join(root, 'run.rb'),
  readme: File.join(root, 'README.md'),
}
files.each do |name, path|
  abort "missing fixture input #{name}: #{path}" unless File.file?(path)
end

def shell_args(args)
  args.map { |arg| Shellwords.escape(arg.to_s).gsub('$', '$$') }.join(' ')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def receipt_symbol(nm, object, output_directory)
  command = [nm, '--defined-only', '--format=posix', object]
  output, status = Open3.capture2(*command)
  abort "llvm-nm failed for #{object}: #{status.exitstatus}" unless status.success?
  symbols_path = File.join(output_directory, "#{File.basename(object)}.symbols")
  File.write(symbols_path, output)
  fields = output.lines.map(&:split).find do |line|
    line.length >= 4 && line[0] == 'flags_runtime_receipt'
  end
  abort "#{object} has no flags_runtime_receipt symbol" unless fields
  size_bytes = Integer(fields[3], 16)
  abort "#{object} has an unexpected receipt size: #{size_bytes}" unless size_bytes == 96
  {
    'name' => fields[0],
    'vma' => format('0x%x', Integer(fields[2], 16)),
    'size_bytes' => size_bytes,
    'command' => command,
    'symbols_path' => File.basename(symbols_path),
    'symbols_sha256' => Digest::SHA256.file(symbols_path).hexdigest,
  }
end

FileUtils.mkdir_p(output)
compile_base = [clang, '-target', 'ia16-none-elf', '-march=8086',
                '-mmemory-model=small', '-std=c23', '-ffreestanding',
                '-fno-builtin', '-fno-stack-protector', '-fno-pic',
                '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
                '-I', header_root, '-mllvm', '-verify-machineinstrs']
assemble_elf = shell_args([nasm, '-f', 'elf32'])
assemble_com = shell_args([nasm, '-f', 'elf32', '-D', 'DOS_COM=1'])
assemble_bin = shell_args([nasm, '-f', 'bin'])
linker = shell_args([linker_path, '-m', 'elf_i386'])
objcopy_command = shell_args([objcopy, '-O', 'binary'])
pack_command = shell_args([RbConfig.ruby, files.fetch(:floppy_packer)])

ninja = +<<~NINJA
  rule compile_O0
    command = #{shell_args(compile_base + ['-O0', '-c'])} $in -o $out
  rule compile_O2
    command = #{shell_args(compile_base + ['-O2', '-c'])} $in -o $out
  rule compile_Oz
    command = #{shell_args(compile_base + ['-Oz', '-c'])} $in -o $out
  rule assembly_O0
    command = #{shell_args(compile_base + ['-O0', '-S'])} $in -o $out
  rule assembly_O2
    command = #{shell_args(compile_base + ['-O2', '-S'])} $in -o $out
  rule assembly_Oz
    command = #{shell_args(compile_base + ['-Oz', '-S'])} $in -o $out
  rule nasm_elf
    command = #{assemble_elf} $in -o $out
  rule nasm_com
    command = #{assemble_com} $in -o $out
  rule nasm_bin
    command = #{assemble_bin} $in -o $out
  rule link_floppy
    command = #{linker} -T #{shell_args([files.fetch(:floppy_linker)])} -Map $out.map $in -o $out
  rule link_com
    command = #{linker} -T #{shell_args([files.fetch(:com_linker)])} -Map $out.map $in -o $out
  rule objcopy
    command = #{objcopy_command} $in $out
  rule pack_floppy
    command = #{pack_command} $in $out

  build start-floppy.o: nasm_elf #{ninja_path(files.fetch(:start_asm))} | #{ninja_path(nasm)}
  build start-com.o: nasm_com #{ninja_path(files.fetch(:start_asm))} | #{ninja_path(nasm)}
  build flags-386-guard.o: nasm_elf #{ninja_path(files.fetch(:guard_asm))} | #{ninja_path(nasm)}
  build boot.bin: nasm_bin #{ninja_path(files.fetch(:boot_asm))} | #{ninja_path(nasm)}

NINJA

%w[O0 O2 Oz].each do |opt|
  lower = opt.downcase
  ninja << <<~NINJA
    build #{opt}/flags.o: compile_#{opt} #{ninja_path(files.fetch(:flags_c))} | #{ninja_path(clang)} #{ninja_path(header)}
    build #{opt}/flags.s: assembly_#{opt} #{ninja_path(files.fetch(:flags_c))} | #{ninja_path(clang)} #{ninja_path(header)}
    build #{opt}/floppy.elf: link_floppy #{opt}/flags.o start-floppy.o flags-386-guard.o | #{ninja_path(files.fetch(:floppy_linker))} #{ninja_path(linker_path)}
    build #{opt}/floppy.bin: objcopy #{opt}/floppy.elf | #{ninja_path(objcopy)}
    build #{opt}/floppy.img: pack_floppy boot.bin #{opt}/floppy.bin | #{ninja_path(files.fetch(:floppy_packer))}
    build #{opt}/flags-com.elf: link_com #{opt}/flags.o start-com.o flags-386-guard.o | #{ninja_path(files.fetch(:com_linker))} #{ninja_path(linker_path)}
    build #{opt}/flags.com: objcopy #{opt}/flags-com.elf | #{ninja_path(objcopy)}
    build flags-#{lower}: phony #{opt}/floppy.img #{opt}/flags.com #{opt}/flags.s
  NINJA
end
ninja << "build all: phony flags-o0 flags-o2 flags-oz\ndefault all\n"
File.write(File.join(output, 'build.ninja'), ninja)

build_command = [ninja_executable, '-C', output, 'all']
build_log, build_status = Open3.capture2e(*build_command)
File.write(File.join(output, 'build.log'), build_command.shelljoin + "\n" + build_log)
abort "Ninja image build failed (#{build_status.exitstatus}); see #{File.join(output, 'build.log')}" unless
  build_status.success?

rows = %w[O0 O2 Oz].map do |opt|
  floppy = File.join(output, opt, 'floppy.img')
  com = File.join(output, opt, 'flags.com')
  floppy_elf = File.join(output, opt, 'floppy.elf')
  com_elf = File.join(output, opt, 'flags-com.elf')
  floppy_bytes = File.binread(floppy)
  com_bytes = File.binread(com)
  abort "bad floppy image size for #{opt}: #{floppy_bytes.bytesize}" unless
    floppy_bytes.bytesize == 1_474_560
  abort "COM image overlaps the private stack for #{opt}: #{com_bytes.bytesize} bytes" if
    com_bytes.bytesize > 0xfc00
  {
    'optimization' => opt,
    'floppy_image' => {
      'path' => File.join(opt, 'floppy.img'),
      'sha256' => Digest::SHA256.hexdigest(floppy_bytes),
      'size_bytes' => floppy_bytes.bytesize,
    },
    'com_image' => {
      'path' => File.join(opt, 'flags.com'),
      'sha256' => Digest::SHA256.hexdigest(com_bytes),
      'size_bytes' => com_bytes.bytesize,
    },
    'floppy_elf_sha256' => Digest::SHA256.file(floppy_elf).hexdigest,
    'com_elf_sha256' => Digest::SHA256.file(com_elf).hexdigest,
    'floppy_map_sha256' => Digest::SHA256.file("#{floppy_elf}.map").hexdigest,
    'com_map_sha256' => Digest::SHA256.file("#{com_elf}.map").hexdigest,
    'floppy_receipt_symbol' => receipt_symbol(nm, floppy_elf,
                                               File.join(output, opt)),
    'com_receipt_symbol' => receipt_symbol(nm, com_elf,
                                            File.join(output, opt)),
    'assembly' => {
      'path' => File.join(opt, 'flags.s'),
      'sha256' => Digest::SHA256.file(File.join(output, opt, 'flags.s')).hexdigest,
    },
  }
end

source_hashes = files.to_h do |name, path|
  [name.to_s, Digest::SHA256.file(path).hexdigest]
end
source_hashes['ia16intrin.h'] = Digest::SHA256.file(header).hexdigest

receipt = {
  'schema_version' => 1,
  'build_command' => build_command,
  'compiler' => clang,
  'llvm_nm' => nm,
  'compiler_flags' => compile_base.drop(1),
  'header_root' => header_root,
  'input_sha256' => source_hashes,
  'build_ninja_sha256' => Digest::SHA256.file(File.join(output, 'build.ninja')).hexdigest,
  'build_log_sha256' => Digest::SHA256.file(File.join(output, 'build.log')).hexdigest,
  'images' => rows,
  'status_codes' => {
    'floppy_out_f4_al' => {
      '0x10' => { 'meaning' => 'full pass', 'qemu_debug_exit' => 33 },
      '0x11' => { 'meaning' => 'limited: no 386 FLAGS support', 'qemu_debug_exit' => 35 },
      '0x12' => { 'meaning' => 'limited: AC bit not writable', 'qemu_debug_exit' => 37 },
      '0x13' => { 'meaning' => 'limited: ID/CPUID not available', 'qemu_debug_exit' => 39 },
      '0x14' => { 'meaning' => 'boot read failed', 'qemu_debug_exit' => 41 },
      '0x20' => { 'meaning' => '16-bit FLAGS test failed', 'qemu_debug_exit' => 65 },
      '0x21' => { 'meaning' => '32-bit EFLAGS restoration failed', 'qemu_debug_exit' => 67 },
      '0x22' => { 'meaning' => 'CPUID leaf-0 result invalid after ID-bit support', 'qemu_debug_exit' => 69 },
      '0x24' => { 'meaning' => 'segment preservation check failed', 'qemu_debug_exit' => 73 },
      '0x25' => { 'meaning' => 'stack/canary check failed', 'qemu_debug_exit' => 75 },
      '0x27' => { 'meaning' => 'TF/IF/DF preservation or DOS entry check failed', 'qemu_debug_exit' => 79 },
    },
    'com_dos_errorlevel' => {
      '0' => 'full pass',
      '1' => 'limited: no 386 FLAGS support',
      '2' => 'limited: AC bit not writable',
      '3' => 'limited: ID/CPUID not available',
      '32' => '16-bit FLAGS test failed',
      '33' => '32-bit EFLAGS restoration failed',
      '34' => 'CPUID leaf-0 result invalid after ID-bit support',
      '36' => 'segment preservation check failed',
      '37' => 'stack/canary check failed',
      '39' => 'TF/IF/DF preservation or DOS entry check failed',
    },
  },
  'expected_cpu_results' => {
    'DOSBox-X COM' => {
      '8086' => 'limited-no-386; must not enter an arch=i386 helper',
      '80186' => 'limited-no-386; must not enter an arch=i386 helper',
      '286' => 'limited-no-386; must not enter an arch=i386 helper',
      '386' => 'limited-no-ac on classic 386; record observed AC/ID bits',
      '486' => 'pass if ID toggles, otherwise limited-no-cpuid; never assume CPUID',
      'pentium' => 'full pass including CPUID leaf 0',
    },
    'QEMU floppy' => {
      '486' => 'pass or a capability-specific limited result based on measured bits',
      'pentium' => 'full pass including CPUID leaf 0',
    },
  },
  'guest_runs' => [],
  'guest_run_owner' => 'root launches DOSBox-X/QEMU and records observed guest results',
  'restricted_execution' => 'No CPL3/V86 claim from this real-mode unit; see the separate restricted-mode fixture.',
}
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt) + "\n")
guest_receipt = {
  'schema_version' => 1,
  'build_receipt' => 'receipt.json',
  'status' => 'awaiting root-owned DOSBox-X/QEMU runs',
  'runs' => [],
}
File.write(File.join(output, 'guest-receipt.json'),
  JSON.pretty_generate(guest_receipt) + "\n")
puts "Built O0/O2/Oz floppy and COM images in #{output}; guest execution is not started by this helper."
