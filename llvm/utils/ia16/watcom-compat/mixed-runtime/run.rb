#!/usr/bin/env ruby
# Run without program timeouts; QEMU exits through the fixture's debug port.
require 'digest'
require 'fileutils'
require 'json'

SOURCE = File.dirname(File.realpath(__FILE__))
OUTPUT = File.expand_path(ENV.fetch('RUNS'))
CLANG = File.join(ENV.fetch('IA16_BIN'), 'clang')
LINKER = ENV.fetch('IA16_LLD')
WCC = File.join(ENV.fetch('WATCOM'), 'binl64', 'wcc')
QEMU = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
FileUtils.mkdir_p(OUTPUT)
%w[shared.h l.c w.c start.asm layout.ld boot.asm].each do |file|
  FileUtils.cp(File.join(SOURCE, file), File.join(OUTPUT, file))
end

def run(*command)
  File.open(File.join(OUTPUT, 'commands.log'), 'a') do |log|
    log.puts(command.inspect)
    raise "command failed: #{command.inspect}" unless
      system(*command, out: log, err: [:child, :out])
  end
end

run('nasm', '-f', 'bin', OUTPUT + '/boot.asm', '-o', OUTPUT + '/boot.bin')
results = []
[0, 1, 2].each do |opt|
  %w[od ox].each do |watcom_opt|
    run(WCC, '-q', '-0', '-ms', '-s', '-' + watcom_opt,
        '-fo=' + OUTPUT + '/w.obj', OUTPUT + '/w.c')
    variants = %w[positive bad_value bad_register bad_stack
                  bad_llvm_long_pair bad_watcom_long_pair
                  bad_llvm_i64_transform bad_watcom_i64_transform
                  bad_llvm_i64_constant bad_watcom_i64_constant
                  bad_llvm_i64_spill_argument
                  bad_watcom_i64_spill_argument bad_llvm_cdecl bad_llvm_stdcall bad_watcom_cdecl bad_watcom_stdcall]
    variants.concat(%w[bad_llvm_far_pointer bad_watcom_far_pointer])
    variants.concat(%w[missing_modify missing_preservation]) if opt == 2
    variants.each do |variant|
      args = ['--target=ia16-pc-msdos', '-fwatcom-compat', "-O#{opt}",
              '-fno-inline', '-fno-optimize-sibling-calls']
      args << '-DIGNORE_MODIFY' if variant == 'missing_modify'
      args << '-DBAD_LLVM_LONG_PAIR' if variant == 'bad_llvm_long_pair'
      args << '-DBAD_LLVM_I64_TRANSFORM' if variant == 'bad_llvm_i64_transform'
      args << '-DBAD_LLVM_I64_CONSTANT' if variant == 'bad_llvm_i64_constant'
      args << '-DBAD_LLVM_I64_SPILL_ARGUMENT' if variant == 'bad_llvm_i64_spill_argument'
      args << '-DBAD_LLVM_CDECL' if variant == 'bad_llvm_cdecl'
      args << '-DBAD_LLVM_STDCALL' if variant == 'bad_llvm_stdcall'
      args << '-DBAD_LLVM_FAR_POINTER_RESULT' if variant == 'bad_llvm_far_pointer'
      if variant == 'missing_preservation'
        run(CLANG, *args, '-S', '-emit-llvm', OUTPUT + '/l.c', '-o', OUTPUT + '/l.ll')
        ir = File.read(OUTPUT + '/l.ll')
        raise 'preservation control found no attribute' unless ir.include?('"no_caller_saved_registers"')
        File.write(OUTPUT + '/l.ll', ir.gsub('"no_caller_saved_registers"', ''))
        run(CLANG, '--target=ia16-pc-msdos', '-O2', '-c', OUTPUT + '/l.ll', '-o', OUTPUT + '/l.o')
      else
        run(CLANG, *args, '-c', OUTPUT + '/l.c', '-o', OUTPUT + '/l.o')
      end
      w_obj = OUTPUT + '/w.obj'
      watcom_define = {
        'bad_watcom_cdecl' => 'BAD_WATCOM_CDECL',
        'bad_watcom_stdcall' => 'BAD_WATCOM_STDCALL',
        'bad_watcom_long_pair' => 'BAD_WATCOM_LONG_PAIR',
        'bad_watcom_i64_transform' => 'BAD_WATCOM_I64_TRANSFORM',
        'bad_watcom_i64_constant' => 'BAD_WATCOM_I64_CONSTANT',
        'bad_watcom_i64_spill_argument' => 'BAD_WATCOM_I64_SPILL_ARGUMENT',
        'bad_watcom_far_pointer' => 'BAD_WATCOM_FAR_POINTER_RESULT'
      }[variant]
      if watcom_define
        w_obj = OUTPUT + '/w.' + variant + '.obj'
        run(WCC, '-q', '-0', '-ms', '-s', '-' + watcom_opt,
            '-d' + watcom_define, '-fo=' + w_obj, OUTPUT + '/w.c')
      end
      flags = variant.start_with?('bad_') ? ['-D' + variant.upcase] : []
      run('nasm', '-f', 'elf32', *flags, OUTPUT + '/start.asm',
          '-o', OUTPUT + '/start.o')
      run(LINKER, '-m', 'elf_ia16', '-T', OUTPUT + '/layout.ld',
          OUTPUT + '/start.o', OUTPUT + '/l.o', w_obj,
          '-o', OUTPUT + '/runtime.elf')
      run('objcopy', '-O', 'binary', OUTPUT + '/runtime.elf', OUTPUT + '/runtime.bin')
      runtime = File.binread(OUTPUT + '/runtime.bin')
      raise 'runtime exceeds boot loader capacity' if runtime.bytesize > 8192
      data = File.binread(OUTPUT + '/boot.bin') + runtime
      File.binwrite(OUTPUT + '/runtime.img', data.ljust(1_474_560, "\0"))
      system(QEMU, '-display', 'none', '-monitor', 'none', '-serial', 'none',
             '-no-reboot', '-boot', 'a', '-nic', 'none', '-device',
             'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive',
             "file=#{OUTPUT}/runtime.img,format=raw,if=floppy",
             out: OUTPUT + '/qemu.log', err: [:child, :out])
      actual = $?.exitstatus
      expected = { 'positive' => 33, 'bad_value' => 67, 'bad_register' => 69,
                   'bad_stack' => 71, 'bad_llvm_long_pair' => 67,
                   'bad_watcom_long_pair' => 67,
                   'bad_llvm_i64_transform' => 67,
                   'bad_watcom_i64_transform' => 67,
                   'bad_llvm_i64_constant' => 67,
                   'bad_watcom_i64_constant' => 67,
                   'bad_llvm_i64_spill_argument' => 67,
                   'bad_watcom_i64_spill_argument' => 67,
                   'bad_llvm_cdecl' => 67, 'bad_llvm_stdcall' => 67,
                   'bad_watcom_cdecl' => 67, 'bad_watcom_stdcall' => 67,
                   'bad_llvm_far_pointer' => 67,
                   'bad_watcom_far_pointer' => 67,
                   'missing_modify' => 67,
                   'missing_preservation' => 67 }.fetch(variant)
      results << { llvm_opt: opt, watcom_opt: watcom_opt, variant: variant,
                   exit: actual, expected: expected }
      File.write(OUTPUT + '/results.json', JSON.pretty_generate(results) + "\n")
      raise "runtime mismatch: #{results.last.inspect}" unless actual == expected
    end
  end
end
identities = { clang: CLANG, linker: LINKER, wcc: WCC }.transform_values do |path|
  { path: path, sha256: Digest::SHA256.file(path).hexdigest }
end
File.write(OUTPUT + '/identities.json', JSON.pretty_generate(identities) + "\n")
puts "Passed #{results.length} mixed-toolchain runtime checks."
