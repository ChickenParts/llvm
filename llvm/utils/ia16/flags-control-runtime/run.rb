#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'

abort 'usage: ruby run.rb TOOLCHAIN HEADER_ROOT OUTPUT' unless ARGV.length == 3
toolchain, header_root, output = ARGV.map { |path| File.expand_path(path) }
root = File.expand_path(__dir__)
boot = File.expand_path('../flags-runtime/boot.asm', root)
guard = File.expand_path('../flags-runtime/flags-386-guard.asm', root)
packer = File.expand_path('../flags-runtime/pack-floppy.rb', root)
clang = File.join(toolchain, 'bin/clang')
lld = File.join(toolchain, 'bin/ld.lld')
objcopy = File.join(toolchain, 'bin/llvm-objcopy')
header = File.join(header_root, 'ia16intrin.h')

abort "toolchain does not exist: #{toolchain}" unless File.directory?(toolchain)
abort "header root does not exist: #{header_root}" unless File.directory?(header_root)
[clang, lld, objcopy, header, boot, guard, packer].each do |path|
  abort "missing input: #{path}" unless File.file?(path)
end
unless output.start_with?('/mnt/build/llvm/')
  abort "output must be below /mnt/build/llvm: #{output}"
end
if [toolchain, header_root, root].any? do |input|
     output == input || output.start_with?("#{input}/") || input.start_with?("#{output}/")
   end
  abort 'output must not overlap the toolchain, header root, or fixture sources'
end
FileUtils.mkdir_p(output)

def shell_args(args)
  args.map { |arg| Shellwords.escape(arg.to_s).gsub('$', '$$') }.join(' ')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def audit_df_window(path, optimization, width)
  lines = File.readlines(path)
  marker = "FLAGS_CONTROL_DF#{width}"
  first = lines.index { |line| line.include?("#{marker}_BEGIN") }
  last = lines.index { |line| line.include?("#{marker}_END") }
  abort "#{optimization}: missing #{marker} assembly markers" unless first && last && last >= first

  instructions = lines[first..last].filter_map do |line|
    text = line.strip
    next if text.empty? || text.start_with?('#', '.')
    text.split(/\s+/, 2).first.downcase
  end
  forbidden = /\A(?:call\w*|rep\w*|movs[bwldq]?|stos[bwldq]?|std)\z/i
  bad = instructions.find { |instruction| instruction.match?(forbidden) }
  abort "#{optimization}: #{bad} in DF window #{marker}" if bad

  popf = width == 16 ? 'popfw' : 'popfl'
  capture = width == 16 ? %w[pushfw popw cld] : %w[pushfl popl movl cld]
  set_index = instructions.rindex(popf)
  abort "#{optimization}: missing #{popf} in #{marker}" unless set_index
  following = instructions[(set_index + 1), capture.length]
  unless following && following.zip(capture).all? { |actual, expected| actual == expected }
    abort "#{optimization}: expected #{capture.join(' ')} immediately after #{popf} in #{marker}, got #{following.inspect}"
  end
end

optimizations = %w[O0 O2 Oz]
optimizations.each { |opt| FileUtils.mkdir_p(File.join(output, opt)) }
compile_flags = [clang, '--target=ia16-none-elf', '-march=8086',
                 '-mmemory-model=small', '-std=gnu23', '-ffreestanding',
                 '-fno-builtin', '-fno-stack-protector', '-fno-pic',
                 '-fno-asynchronous-unwind-tables', '-Werror', '-mllvm',
                 '-verify-machineinstrs', '-I', header_root]

ninja = +<<~NINJA
  rule compile_O0
    command = #{shell_args(compile_flags + ['-O0', '-c'])} $in -o $out
  rule compile_O2
    command = #{shell_args(compile_flags + ['-O2', '-c'])} $in -o $out
  rule compile_Oz
    command = #{shell_args(compile_flags + ['-Oz', '-c'])} $in -o $out
  rule assembly_O0
    command = #{shell_args(compile_flags + ['-O0', '-S'])} $in -o $out
  rule assembly_O2
    command = #{shell_args(compile_flags + ['-O2', '-S'])} $in -o $out
  rule assembly_Oz
    command = #{shell_args(compile_flags + ['-Oz', '-S'])} $in -o $out
  rule assemble_elf
    command = #{shell_args(['nasm', '-f', 'elf32'])} $in -o $out
  rule assemble_bin
    command = #{shell_args(['nasm', '-f', 'bin'])} $in -o $out
  rule link
    command = #{shell_args([lld, '-m', 'elf_ia16', '-T', File.join(root, 'runtime.ld')])} $in -o $out
  rule objcopy
    command = #{shell_args([objcopy, '-O', 'binary'])} $in $out
  rule pack_floppy
    command = #{shell_args([RbConfig.ruby, packer])} $in $out

  build start.o: assemble_elf #{ninja_path(File.join(root, 'start.asm'))}
  build flags-386-guard.o: assemble_elf #{ninja_path(guard)}
  build boot.bin: assemble_bin #{ninja_path(boot)}

NINJA

optimizations.each do |opt|
  lower = opt.downcase
  ninja << <<~NINJA
    build #{opt}/control.o: compile_#{opt} #{ninja_path(File.join(root, 'control.c'))} | #{ninja_path(header)} #{ninja_path(clang)}
    build #{opt}/control.s: assembly_#{opt} #{ninja_path(File.join(root, 'control.c'))} | #{ninja_path(header)} #{ninja_path(clang)}
    build #{opt}/runtime.elf: link start.o flags-386-guard.o #{opt}/control.o | #{ninja_path(File.join(root, 'runtime.ld'))} #{ninja_path(lld)}
    build #{opt}/runtime.bin: objcopy #{opt}/runtime.elf | #{ninja_path(objcopy)}
    build #{opt}/runtime.img: pack_floppy boot.bin #{opt}/runtime.bin | #{ninja_path(packer)}
    build flags-control-#{lower}: phony #{opt}/runtime.img #{opt}/control.s
  NINJA
end
ninja << "build all: phony flags-control-o0 flags-control-o2 flags-control-oz\ndefault all\n"
File.write(File.join(output, 'build.ninja'), ninja)

build_command = ['ninja', '-C', output, 'all']
build_log, build_status = Open3.capture2e(*build_command)
File.write(File.join(output, 'build.log'), build_command.shelljoin + "\n" + build_log)
abort "Ninja image build failed (#{build_status.exitstatus}); see #{File.join(output, 'build.log')}" unless
  build_status.success?

optimizations.each do |opt|
  assembly = File.join(output, opt, 'control.s')
  audit_df_window(assembly, opt, 16)
  audit_df_window(assembly, opt, 32)
end

rows = optimizations.map do |opt|
  image = File.join(output, opt, 'runtime.img')
  payload = File.join(output, opt, 'runtime.bin')
  image_bytes = File.binread(image)
  payload_bytes = File.binread(payload)
  {
    optimization: opt,
    image: image,
    image_sha256: Digest::SHA256.hexdigest(image_bytes),
    image_bytes: image_bytes.bytesize,
    payload_sha256: Digest::SHA256.hexdigest(payload_bytes),
    payload_bytes: payload_bytes.bytesize,
    expected_debug_exit_al: 0,
    qemu_exit_status_on_success: 1,
    qemu_launched: false
  }
end
receipt = {
  toolchain: toolchain,
  clang: clang,
  clang_version: Open3.capture2e(clang, '--version').first.lines.first.strip,
  header: header,
  header_sha256: Digest::SHA256.file(header).hexdigest,
  boot_source: boot,
  guard_source: guard,
  source: File.join(root, 'control.c'),
  source_sha256: Digest::SHA256.file(File.join(root, 'control.c')).hexdigest,
  start_sha256: Digest::SHA256.file(File.join(root, 'start.asm')).hexdigest,
  runtime_linker_sha256: Digest::SHA256.file(File.join(root, 'runtime.ld')).hexdigest,
  builds: rows
}
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt) + "\n")
puts "Built FLAGS-control O0/O2/Oz with #{clang}; see #{File.join(output, 'receipt.json')}"
