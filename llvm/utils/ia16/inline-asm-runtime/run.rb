#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'open3'
require 'shellwords'

out = File.expand_path(ENV.fetch('OUT_DIR'))
clang = File.realpath(ENV.fetch('CLANG'))
linker = File.expand_path(ENV.fetch('LD_LLD'))
objcopy = File.realpath(ENV.fetch('OBJCOPY'))
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
models = ENV.fetch('MODELS', 'tiny small medium compact large').split
optimizations = ENV.fetch('OPTIMIZATIONS', 'O0 O2').split
ltos = ENV.fetch('LTO_MODES', 'none full thin').split
FileUtils.mkdir_p(out)

source = File.expand_path(__dir__)
inputs = %w[boot.asm fixture.c start.S runtime.ld direct.ll].map { |f| File.join(source, f) }
manifest = ["clang #{clang} sha256=#{Digest::SHA256.file(clang).hexdigest}",
            "linker #{linker} sha256=#{Digest::SHA256.file(linker).hexdigest}",
            "objcopy #{objcopy} sha256=#{Digest::SHA256.file(objcopy).hexdigest}"]
inputs.each { |f| manifest << "source #{f} sha256=#{Digest::SHA256.file(f).hexdigest}" }
manifest << "qemu #{IO.popen([qemu, '--version'], &:read).lines.first.strip}"
manifest << "nasm #{IO.popen(['nasm', '-v'], &:read).strip}"
manifest << "objdump #{IO.popen(['objdump', '--version'], &:read).lines.first.strip}"
File.write(File.join(out, 'provenance.txt'), manifest.join("\n") + "\n")

def edge(output, inputs, command)
  "build #{output}: run #{inputs.join(' ')}\n  cmd = #{command.shelljoin.gsub('$', '$$')}\n"
end

def run!(*command)
  system(*command) || abort("command failed (#{$?.exitstatus}): #{command.shelljoin}")
end

rules = ["rule run\n  command = $cmd\n"]
targets = []
boot = File.join(out, 'boot.bin')
rules << edge(boot, [inputs[0]], ['nasm', '-f', 'bin', inputs[0], '-o', boot])
targets << boot
models.each do |model|
  model_ir = File.join(out, "#{model}-direct.ll")
  ir = File.read(inputs[4]).gsub("__IA16_MODEL__", model)
  File.write(model_ir, ir) unless File.exist?(model_ir) && File.read(model_ir) == ir
  optimizations.each do |opt|
   ltos.each do |lto|
    prefix = File.join(out, "#{model}-#{opt}-#{lto}")
    flags = [clang, '--target=ia16-none-elf', '-march=8086', "-mmemory-model=#{model}",
             "-#{opt}", '-ffreestanding', '-fno-builtin', '-fno-pic',
             '-fno-unwind-tables', '-fno-asynchronous-unwind-tables']
    far_global = %w[tiny small medium].include?(model) ? ['-DEXPLICIT_FAR_GLOBAL'] : []
    lto_flag = lto == 'none' ? [] : ["-flto=#{lto}"]
    rules << edge("#{prefix}-fixture.o", [inputs[1], clang],
                  [*flags, *far_global, *lto_flag, '-c', inputs[1], '-o', "#{prefix}-fixture.o"])
    start_flags = %w[medium large].include?(model) ? ['-DFAR_CODE'] : []
    rules << edge("#{prefix}-start.o", [inputs[2], clang],
                  [*flags, *start_flags, '-c', inputs[2], '-o', "#{prefix}-start.o"])
    rules << edge("#{prefix}-direct.o", [model_ir, clang],
                  [*flags, *lto_flag, "-c", model_ir, "-o", "#{prefix}-direct.o"])
    objects = ["#{prefix}-start.o", "#{prefix}-fixture.o", "#{prefix}-direct.o"]
    rules << edge("#{prefix}.elf", [*objects, inputs[3], linker],
                  [linker, '-m', 'elf_ia16', '-T', inputs[3], *objects, '-o', "#{prefix}.elf"])
    rules << edge("#{prefix}.text", ["#{prefix}.elf", objcopy],
                  [objcopy, '--dump-section', ".text=#{prefix}.text", "#{prefix}.elf", '/dev/null'])
    targets << "#{prefix}.text"
   end
  end
end
ninja_file = File.join(out, 'build.ninja')
rules << "build all: phony #{targets.join(' ')}\n"
File.write(ninja_file, rules.join)
Dir.chdir(out) { run!('ninja', '-f', ninja_file, '-j2', 'all') }

supported_8086 = %w[
  adc add and call cbw clc cld cli cmc cmp cwd daa das dec div hlt idiv
  imul in inc int int3 into iret ja jae jb jbe jc jcxz je jg jge jl jle
  jna jnae jnb jnbe jnc jne jng jnge jnl jnle jno jnp jns jnz jo jp
  jpe jpo js jz jmp lahf lds lea les lock lodsb lodsw loop loope loopne
  loopnz loopz mov movsb movsw mul neg nop not or out pop popf push pushf
  rcl rcr rep repe repne repnz repz ret retf rol ror sahf sal sar sbb
  scasb scasw shl shr stc std sti stosb stosw sub test wait xchg xlat xor
]

def audit_8086!(elf, supported)
  disassembly, errors, result = Open3.capture3('objdump', '-d', '-Mintel,addr16,data16', elf)
  abort "#{elf}: disassembly failed: #{errors}" unless result.success?
  instructions = disassembly.each_line.filter_map do |line|
    match = line.match(/^\s*[0-9a-f]+:\s+(?:[0-9a-f]{2}\s+)+\s*([a-z][a-z0-9]*)\s*(.*)$/i)
    [match[1].downcase, match[2].strip] if match
  end
  abort "#{elf}: empty disassembly" if instructions.empty?
  invalid = instructions.reject { |mnemonic, _| supported.include?(mnemonic) }
  invalid.concat(instructions.select do |mnemonic, operands|
    operands.match?(/\b(?:eax|ebx|ecx|edx|esi|edi|ebp|esp)\b/i) ||
      (mnemonic == 'push' && operands.match?(/\A(?:0x[0-9a-f]+|[0-9]+)\b/i)) ||
      (%w[rol ror rcl rcr shl sal shr sar].include?(mnemonic) &&
        operands.match?(/,\s*(?:0x[2-9a-f][0-9a-f]*|[2-9][0-9]*|1[0-9]+)\s*\z/i)) ||
      (mnemonic == 'imul' && operands.split(',').length > 2)
  end)
  abort "#{elf}: post-8086 instructions: #{invalid.uniq.inspect}" unless invalid.empty?
  File.write("#{elf}.disassembly", disassembly)
end

models.each do |model|
  optimizations.each do |opt|
   ltos.each do |lto|
    prefix = File.join(out, "#{model}-#{opt}-#{lto}")
    audit_8086!("#{prefix}.elf", supported_8086)
    code = File.binread("#{prefix}.text")
    abort "#{prefix}: code exceeds 8192 bytes" if code.bytesize > 8192
    image = (File.binread(boot) + code.ljust(8192, "\0")).ljust(1_474_560, "\0")
    disk, debug = "#{prefix}.img", "#{prefix}.debug"
    File.binwrite(disk, image)
    FileUtils.rm_f(debug)
    command = [qemu, '-machine', 'isapc', '-cpu', '486', '-m', '2M', '-display', 'none',
               '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a',
               '-drive', "file=#{disk},format=raw,if=floppy,readonly=on",
               '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
               '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
    File.write("#{prefix}.command", command.shelljoin + "\n")
    pid = Process.spawn(*command)
    File.write("#{prefix}.pid", "#{pid}\n")
    begin
      _, status = Process.wait2(pid)
    rescue Exception
      Process.kill('TERM', pid) rescue nil
      Process.wait(pid) rescue nil
      raise
    end
    trace = File.binread(debug)
    File.write("#{prefix}.result", "pid=#{pid} exit=#{status.exitstatus} trace=#{trace.inspect}\n")
    abort "#{model} #{opt} #{lto}: exit #{status.exitstatus}, trace #{trace.inspect}" unless status.exitstatus == 33 && trace == 'P'
    puts "#{model} #{opt} #{lto}: PASS (reaped pid #{pid})"
   end
  end
end
