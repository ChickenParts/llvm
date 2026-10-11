#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--source-root PATH') { |value| options[:source_root] = value }
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--llvm-mc PATH') { |value| options[:llvm_mc] = value }
  parser.on('--llvm-objdump PATH') { |value| options[:llvm_objdump] = value }
  parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
  parser.on('--llvm-ar PATH') { |value| options[:llvm_ar] = value }
  parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
  parser.on('--gnu-as PATH') { |value| options[:gnu_as] = value }
  parser.on('--gnu-objdump PATH') { |value| options[:gnu_objdump] = value }
end.parse!

abort 'mach traps adapter test: missing --helper' unless options[:helper]
%i[source_root manifest clang llvm_mc llvm_objdump llvm_nm llvm_ar sysroot].each do |key|
  abort "mach traps adapter test: missing --#{key.to_s.tr('_', '-')}" unless options[key]
end
helper = File.expand_path(options.fetch(:helper))

def fail_with(message)
  abort "mach traps adapter test: #{message}"
end

source_root = File.realpath(options.fetch(:source_root))
manifest_rows = File.readlines(options.fetch(:manifest), chomp: true)
  .reject { |line| line.empty? || line.start_with?('#') }
inputs = manifest_rows.filter_map do |line|
  fields = line.split('|')
  fields if fields.first == 'input'
end
expected_inputs = [
  ['input', 'libc-34.1/libc/mach/Makefile',
    'a0627823eeacca0fd997e95357658ff6bd4955c28343607128bb17cd2dd7d52c'],
  ['input', 'libc-34.1/libc/mach/mach_traps.s',
    'bd98e8071dbbe47051edde59d16f1de7cd90c5381d0323e5a8a5d9dfc987af90'],
  ['input', '../NeXTMach/mk-108.1/kern/syscall_sw.h',
    '26c4259731d17f9af944d72d39fb592221acb918be83ba0e86e449198b0c4985'],
  ['input', '../NeXTMach/mk-108.1/machine/syscall_sw.h',
    'ba6c23502c4fe0f67046c894224a63274a147f78773d53a34f54babed5100b9f']
]
fail_with('pinned source manifest differs from the archived recipe inputs') unless
  inputs == expected_inputs
inputs.each do |_kind, relative_path, expected_sha256|
  input_path = File.realpath(File.join(source_root, relative_path))
  actual_sha256 = Digest::SHA256.file(input_path).hexdigest
  fail_with("pinned source hash changed for #{relative_path}") unless
    actual_sha256 == expected_sha256
end

makefile = File.binread(File.join(source_root, 'libc-34.1/libc/mach/Makefile'))
sfiles = makefile.lines.grep(/\ASFILES\s*=/)
fail_with('archived mach Makefile no longer lists exactly mach_traps.s') unless
  sfiles.length == 1 && sfiles.first.split('=', 2).last.split == ['mach_traps.s']
cflags = makefile.lines.grep(/\ACFLAGS\s*=/)
std_copts = makefile.lines.grep(/\ASTD_COPTS\s*=/)
fail_with('archived mach Makefile CFLAGS or STD_COPTS changed') unless
  cflags.length == 1 && cflags.first.split('=', 2).last.split ==
    %w[$(CDEFS) -I.. -I../../../usr.include] &&
  std_copts.length == 1 && std_copts.first.split('=', 2).last.split == %w[-O -g]
fail_with('archived mach assembler preprocessing flags changed') unless
  makefile.include?('$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s') &&
  makefile.include?('$(AS) x.s -o $@')

trap_rows = manifest_rows.filter_map do |line|
  fields = line.split('|')
  fields if fields.first == 'trap'
end
expected_traps = [
  %w[trap task_self -10 0], %w[trap thread_reply -11 0],
  %w[trap task_notify -12 0], %w[trap thread_self -13 0],
  %w[trap msg_send_old -14 3], %w[trap msg_receive_old -15 3],
  %w[trap msg_rpc_old -16 5], %w[trap msg_send_trap -20 4],
  %w[trap msg_receive_trap -21 5], %w[trap msg_rpc_trap -22 6],
  %w[trap task_by_pid 33 1], %w[trap init_process -41 0],
  %w[trap map_fd -43 5], %w[trap mach_swapon -45 4],
  %w[trap kern_timestamp -51 1], %w[trap host_self -55 1],
  %w[trap host_priv_self -56 1], %w[trap swtch_pri -59 1],
  %w[trap swtch -60 0], %w[trap thread_switch -61 3]
]
fail_with('pinned trap table differs from the archived syscall_sw.h calls') unless
  trap_rows == expected_traps

mc_source = ".text\ntrap #3\n"
mc_stdout, mc_stderr, mc_status = Open3.capture3(
  options.fetch(:llvm_mc), '--triple=m68k-next-nextstep', '-mcpu=M68040',
  '-show-encoding', stdin_data: mc_source
)
fail_with("LLVM MC rejected the minimal vector-3 trap: #{mc_stderr}") unless
  mc_status.success?
fail_with('LLVM MC did not encode trap #3 as the GNU-verified 0x4e43 instruction') unless
  mc_stdout.match?(/trap\s+#3\s+; encoding: \[0x4e,0x43\]/)

instruction_source = <<~'ASM'
  .text
  move.l %sp, %a0
  movem.l %d2-%d3, -(%sp)
  move.l (4,%a0), %d1
  trap #3
  movem.l (%sp)+, %d2-%d3
  rts
ASM
expected_instruction_bytes = %w[
  20 4f 48 e7 30 00 22 28 00 04 4e 43 4c df 00 0c 4e 75
]
Dir.mktmpdir('next-libc-mach-traps-mc-') do |temporary_directory|
  assembly_path = File.join(temporary_directory, 'instructions.s')
  object_path = File.join(temporary_directory, 'instructions.o')
  File.write(assembly_path, instruction_source)
  _mc_stdout, mc_stderr, mc_status = Open3.capture3(
    options.fetch(:llvm_mc), '--triple=m68k-next-nextstep', '-mcpu=M68040',
    '-filetype=obj', assembly_path, '-o', object_path
  )
  fail_with("LLVM MC rejected the syscall instruction fixture: #{mc_stderr}") unless
    mc_status.success?
  mc_dump, mc_dump_stderr, mc_dump_status = Open3.capture3(
    options.fetch(:llvm_objdump), '-d', '--mcpu=M68040', object_path
  )
  fail_with("LLVM objdump could not inspect its syscall instruction fixture: #{mc_dump_stderr}") unless
    mc_dump_status.success?
  mc_bytes = mc_dump.lines.filter_map do |line|
    match = line.match(/\A\s*[0-9a-f]+:\s+((?:[0-9a-f]{2}\s+)+)/i)
    match && match[1].split.map(&:downcase)
  end.flatten
  fail_with("LLVM MC syscall instruction bytes differ: #{mc_bytes.inspect}") unless
    mc_bytes == expected_instruction_bytes
end

if options[:gnu_as] || options[:gnu_objdump]
  fail_with('GNU assembler and objdump must be passed together') unless
    options[:gnu_as] && options[:gnu_objdump]
  Dir.mktmpdir('next-libc-mach-traps-gnu-') do |temporary_directory|
    assembly_path = File.join(temporary_directory, 'trap3.s')
    object_path = File.join(temporary_directory, 'trap3.o')
    File.write(assembly_path, mc_source)
    _stdout, gnu_as_stderr, gnu_as_status = Open3.capture3(
      options.fetch(:gnu_as), '-m68040', assembly_path, '-o', object_path
    )
    fail_with("GNU as rejected the minimal vector-3 trap: #{gnu_as_stderr}") unless
      gnu_as_status.success?
    gnu_dump, gnu_dump_stderr, gnu_dump_status = Open3.capture3(
      options.fetch(:gnu_objdump), '-d', object_path
    )
    fail_with("GNU objdump could not inspect the trap oracle: #{gnu_dump_stderr}") unless
      gnu_dump_status.success?
    fail_with('GNU as did not encode trap #3 as raw word 0x4e43') unless
      gnu_dump.match?(/\b4e43\s+trap\s+#3/)

    instruction_assembly_path = File.join(temporary_directory, 'instructions.s')
    instruction_object_path = File.join(temporary_directory, 'instructions.o')
    File.write(instruction_assembly_path, instruction_source)
    _stdout, instruction_as_stderr, instruction_as_status = Open3.capture3(
      options.fetch(:gnu_as), '-m68040', instruction_assembly_path,
      '-o', instruction_object_path
    )
    fail_with("GNU as rejected the syscall instruction fixture: #{instruction_as_stderr}") unless
      instruction_as_status.success?
    instruction_dump, instruction_dump_stderr, instruction_dump_status = Open3.capture3(
      options.fetch(:llvm_objdump), '-d', '--mcpu=M68040', instruction_object_path
    )
    fail_with("LLVM objdump could not inspect the GNU syscall instruction fixture: #{instruction_dump_stderr}") unless
      instruction_dump_status.success?
    instruction_bytes = instruction_dump.lines.filter_map do |line|
      match = line.match(/\A\s*[0-9a-f]+:\s+((?:[0-9a-f]{2}\s+)+)/i)
      match && match[1].split.map(&:downcase)
    end.flatten
    fail_with("GNU m68k instruction bytes differ: #{instruction_bytes.inspect}") unless
      instruction_bytes == expected_instruction_bytes
  end
end

Dir.mktmpdir('next-libc-mach-traps-provenance-') do |temporary_directory|
  sandbox_root = File.join(temporary_directory, 'NeXTSrc')
  sandbox_mach_root = File.join(temporary_directory, 'NeXTMach/mk-108.1')
  copy_inputs = {
    'libc-34.1/libc/mach/Makefile' =>
      'libc-34.1/libc/mach/Makefile',
    'libc-34.1/libc/mach/mach_traps.s' =>
      'libc-34.1/libc/mach/mach_traps.s',
    '../NeXTMach/mk-108.1/kern/syscall_sw.h' =>
      '../NeXTMach/mk-108.1/kern/syscall_sw.h',
    '../NeXTMach/mk-108.1/next/syscall_sw.h' =>
      '../NeXTMach/mk-108.1/next/syscall_sw.h'
  }
  copy_inputs.each do |relative_path, destination_relative|
    source_path = File.join(source_root, relative_path)
    destination_path = File.expand_path(destination_relative, sandbox_root)
    FileUtils.mkdir_p(File.dirname(destination_path))
    FileUtils.cp(source_path, destination_path)
  end
  FileUtils.mkdir_p(File.join(sandbox_root, 'libc-34.1/usr.include'))
  File.symlink('next', File.join(sandbox_mach_root, 'machine'))
  stage_dir = File.join(temporary_directory, 'stage')
  fake_clang = File.join(temporary_directory, 'clang')
  File.write(fake_clang, "#!/bin/sh\nprintf 'fake clang version 1\\n'\n")
  File.chmod(0o700, fake_clang)
  stage_command = [
    RbConfig.ruby, helper, '--action', 'stage',
    '--source-root', sandbox_root,
    '--mach-root', sandbox_mach_root,
    '--manifest', File.expand_path(options.fetch(:manifest)),
    '--output-dir', stage_dir,
    '--archive-path', File.join(temporary_directory, 'archive/libnext-original-libc-mach-traps.a'),
    '--clang', fake_clang,
    '--llvm-mc', options.fetch(:llvm_mc),
    '--llvm-objdump', options.fetch(:llvm_objdump),
    '--llvm-nm', options.fetch(:llvm_nm),
    '--llvm-ar', options.fetch(:llvm_ar),
    '--sysroot', options.fetch(:sysroot),
    '--optimization-level', '0', '--overlay-git-hash', 'a' * 40
  ]
  _stage_stdout, stage_stderr, stage_status = Open3.capture3(*stage_command)
  fail_with("could not stage the pinned input fixture: #{stage_stderr}") unless
    stage_status.success?
  inputs_json = File.join(stage_dir, 'inputs.json')
  stage_manifest = JSON.parse(File.binread(inputs_json))
  fail_with('staged inputs do not record the overlay revision') unless
    stage_manifest.fetch('overlay_git_hash') == 'a' * 40
  fail_with('staged inputs do not record the actual Clang hash') unless
    stage_manifest.dig('tools', 'clang', 'sha256') ==
      Digest::SHA256.file(fake_clang).hexdigest

  profile_stage_dir = File.join(temporary_directory, 'profile-stage')
  profile_stage_command = stage_command.dup
  profile_stage_command[profile_stage_command.index('--output-dir') + 1] =
    profile_stage_dir
  profile_archive_index = profile_stage_command.index('--archive-path') + 1
  profile_stage_command[profile_archive_index] =
    File.join(temporary_directory, 'archive/libnext-original-libc-prof-mach-traps.a')
  profile_stage_command.insert(profile_stage_command.index('--optimization-level'),
    '--profile', 'PROF')
  _profile_stdout, profile_stderr, profile_status =
    Open3.capture3(*profile_stage_command)
  fail_with("could not stage the original PROF mach_traps recipe: #{profile_stderr}") unless
    profile_status.success?
  profile_manifest = JSON.parse(File.binread(File.join(profile_stage_dir, 'inputs.json')))
  fail_with('PROF mach_traps inputs do not retain the original -O -pg recipe') unless
    profile_manifest.fetch('profile') == 'PROF' &&
    profile_manifest.dig('build_configuration', 'original_profile_copts') == %w[-O -pg]

  verify_command = [
    RbConfig.ruby, helper, '--action', 'verify-integrity',
    '--source-root', sandbox_root,
    '--mach-root', sandbox_mach_root,
    '--manifest', File.expand_path(options.fetch(:manifest)),
    '--inputs-json', inputs_json
  ]
  _verify_stdout, verify_stderr, verify_status = Open3.capture3(*verify_command)
  fail_with("unchanged staged inputs failed integrity verification: #{verify_stderr}") unless
    verify_status.success?

  changed_header = File.join(sandbox_mach_root, 'machine/syscall_sw.h')
  File.binwrite(changed_header, File.binread(changed_header) + "\n/* tampered */\n")
  _changed_stdout, changed_stderr, changed_status = Open3.capture3(*verify_command)
  fail_with('integrity verification accepted a modified pinned machine header') if
    changed_status.success?
  fail_with('modified header failure did not identify the pinned input') unless
    changed_stderr.include?('pinned source hash changed')

  File.binwrite(changed_header,
    File.binread(File.join(source_root, '../NeXTMach/mk-108.1/next/syscall_sw.h')))
  original_stat = File.stat(fake_clang)
  File.write(fake_clang, "#!/bin/sh\nprintf 'fake clang version 2\\n'\n")
  File.utime(original_stat.atime, original_stat.mtime, fake_clang)
  _compiler_stdout, compiler_stderr, compiler_status = Open3.capture3(*verify_command)
  fail_with('integrity verification accepted replaced compiler bytes with the same path and mtime') if
    compiler_status.success?
  fail_with('compiler replacement failure did not identify the changed tool bytes') unless
    compiler_stderr.include?('clang tool bytes changed')
end

preprocessed = <<~'ASM'
  # 1 "mach_traps.s"
  .globl _task_self; _task_self: movl sp,a0; ;; ;; movl \#- -10,d0; trap \#3; ;; rts
  .globl _msg_send_old; _msg_send_old: movl sp,a0; moveml \#0x3000,sp@-; movl a0@(4),d1;; movl a0@(8),d2;; movl a0@(12),d3;; movl \#- -14,d0; trap \#3; moveml sp@+,\#0xc; rts
  .globl _task_by_pid; _task_by_pid: movl sp,a0; ;; movl a0@(4),d1;; movl \#-33,d0; trap \#3; ;; rts
ASM

expected = <<~'ASM'
  .text
  .globl _task_self
  _task_self:
  move.l %sp, %a0
  move.l #10, %d0
  trap #3
  rts
  .globl _msg_send_old
  _msg_send_old:
  move.l %sp, %a0
  movem.l %d2-%d3, -(%sp)
  move.l (4,%a0), %d1
  move.l (8,%a0), %d2
  move.l (12,%a0), %d3
  move.l #14, %d0
  trap #3
  movem.l (%sp)+, %d2-%d3
  rts
  .globl _task_by_pid
  _task_by_pid:
  move.l %sp, %a0
  move.l (4,%a0), %d1
  move.l #-33, %d0
  trap #3
  rts
ASM

Dir.mktmpdir('next-libc-mach-traps-adapter-') do |temporary_directory|
  input_path = File.join(temporary_directory, 'preprocessed.s')
  output_path = File.join(temporary_directory, 'translated.s')
  File.write(input_path, preprocessed)
  _stdout, stderr, status = Open3.capture3(
    RbConfig.ruby, helper, '--action', 'translate',
    '--preprocessed', input_path, '--translated', output_path
  )
  fail_with("translator rejected pinned statements: #{stderr}") unless status.success?
  translated = File.binread(output_path)
  fail_with("translated statements differ from the pinned mapping:\n#{translated}") unless
    translated == expected

  bad_input = File.join(temporary_directory, 'unsupported.s')
  bad_output = File.join(temporary_directory, 'unsupported-translated.s')
  File.write(bad_input, ".globl _unsupported; _unsupported: unknown a0@; rts\n")
  _stdout, bad_stderr, bad_status = Open3.capture3(
    RbConfig.ruby, helper, '--action', 'translate',
    '--preprocessed', bad_input, '--translated', bad_output
  )
  fail_with('translator accepted an instruction outside the audited source grammar') if
    bad_status.success?
  fail_with('unsupported statement failure did not identify the rejected statement') unless
    bad_stderr.include?('unsupported mach_traps statement')
end

puts 'libc mach_traps adapter: syscall lowering and fail-closed grammar verified'
