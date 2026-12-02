#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require 'socket'

negative = ARGV.delete('--negative')
ldt = ARGV.delete('--ldt')
control_reads = ARGV.delete('--control-reads')
int31 = ARGV.find { |arg| arg.start_with?('--int31=') }
ARGV.delete(int31) if int31
optimization = int31 ? int31.delete_prefix('--int31=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(optimization) &&
       !(int31 && negative) && !(ldt && (int31 || negative)) &&
       !(control_reads && (negative || int31 || ldt))
  abort 'Usage: run.rb [--negative | --int31=O0|O2|Oz | --ldt | --control-reads] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end
toolchain, image, out = ARGV.map { |p| File.expand_path(p) }
root = File.realpath(File.join(__dir__, '../../../..'))
abort 'Output already exists' if File.exist?(out)
FileUtils.mkdir_p(out)
clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
headerdir = File.join(root, 'clang/lib/Headers')
monitor = File.join(__dir__, 'monitor.c')
client_name = if control_reads
                'control-client.c'
              elsif ldt
                'ldt-client.c'
              elsif int31
                'int31-client.c'
              else
                'client.c'
              end
client = File.join(__dir__, client_name)
script = File.join(__dir__, ldt ? 'ldt-runtime.ld' : 'runtime.ld')
finish = File.join(__dir__, 'finish.c')
finish_script = File.join(__dir__, 'finish.ld')
inputs = [clang, ld, image, monitor, client, script, finish, finish_script, File.join(headerdir, 'ia16intrin.h'),
          File.join(headerdir, 'x86contextintrin.h'), __FILE__]
client_headers = "-I#{headerdir}"
monitor_headers = "-I#{headerdir}"
if int31
  resource, status = Open3.capture2(clang, '-print-resource-dir')
  abort 'Cannot locate Clang resource directory' unless status.success?
  include_dir = File.join(resource.strip, 'include')
  shipped_header = File.join(include_dir, 'x86interruptintrin.h')
  source_header = File.join(headerdir, 'x86interruptintrin.h')
  abort 'Compilers must ship the current protected interrupt header' unless
    File.file?(shipped_header) && FileUtils.compare_file(shipped_header, source_header)
  inputs.concat([source_header, shipped_header])
  client_headers = "-I#{Shellwords.escape(include_dir)} #{client_headers}"
end
if ldt || control_reads
  resource, status = Open3.capture2(clang, '-print-resource-dir')
  abort 'Cannot locate Clang resource directory' unless status.success?
  include_dir = File.join(resource.strip, 'include')
  shipped_headers = %w[ia16intrin.h x86contextintrin.h x86interruptintrin.h].map do |name|
    File.join(include_dir, name)
  end
  abort 'Compiler must ship IA16, X86 context and interrupt headers' unless
    shipped_headers.all? { |path| File.file?(path) }
  if control_reads
    abort 'Installed control-register headers differ from source' unless
      shipped_headers.all? { |path| FileUtils.compare_file(path, File.join(headerdir, File.basename(path))) }
  end
  inputs.concat(shipped_headers)
  # Suppress Clang's default header search order so source-tree headers cannot
  # shadow the installed candidate resource headers in this acceptance lane.
  client_headers = "-nostdinc -I#{Shellwords.escape(include_dir)}"
  monitor_headers = "-nostdinc -I#{Shellwords.escape(include_dir)}"
end
monitor_define = if control_reads
                   '-DIA16_TRANSFER_CONTROL_READS'
                 elsif int31
                   '-DIA16_TRANSFER_INT31'
                 elsif ldt
                   '-DIA16_TRANSFER_LDT'
                 elsif negative
                   '-DIA16_TRANSFER_NEGATIVE'
                 else
                   ''
                 end
hashes = inputs.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
abort 'Paths with spaces are unsupported' if [toolchain, image, out, root].any? { |p| p.match?(/\s/) }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule monitor
    command = #{clang} --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-builtin -fno-stack-protector -Oz #{monitor_define} #{monitor_headers} -c #{monitor} -o $out
  rule client
    command = #{clang} --target=i386-unknown-none-elf -march=#{control_reads ? 'i386' : 'i486'} -std=gnu23 -ffreestanding -fno-builtin -fno-stack-protector -fno-pic -fno-pie -fomit-frame-pointer -mgeneral-regs-only -Werror=excessive-regsave -#{optimization} #{client_headers} -c #{client} -o $out
  rule monitor_ir
    command = #{clang} --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-builtin -Oz #{monitor_define} #{monitor_headers} -S -emit-llvm #{monitor} -o $out
  rule client_ir
    command = #{clang} --target=i386-unknown-none-elf -march=#{control_reads ? 'i386' : 'i486'} -std=gnu23 -ffreestanding -fno-builtin -fno-pic -fno-pie -fomit-frame-pointer -mgeneral-regs-only -#{optimization} #{client_headers} -S -emit-llvm #{client} -o $out
  rule finish
    command = #{clang} --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-builtin -fno-stack-protector -Oz -I#{headerdir} -c #{finish} -o $out
  rule finish_link
    command = #{ld} -m elf_ia16 --oformat=binary -T #{finish_script} $in -o $out
  rule link
    command = #{ld} -m elf_ia16 --oformat=binary -T #{script} --Map=$out.map $in -o $out
  build monitor.o: monitor #{monitor}
  build monitor.ll: monitor_ir #{monitor}
  build client.ll: client_ir #{client}
  build client.o: client #{client}
  build PROBE.COM: link monitor.o client.o | #{script}
  build finish.o: finish #{finish}
  build PASS.COM: finish_link finish.o | #{finish_script}
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out, 'PROBE.COM', 'PASS.COM', 'monitor.ll', 'client.ll')
{ 'monitor.ll' => '@llvm.x86.ia16.context.transfer32',
  'client.ll' => '@llvm.x86.context.transfer32' }.each do |name, intrinsic|
  ir = File.read(File.join(out, name))
  abort "Assembly or missing intrinsic in #{name}" if ir.match?(/\basm\b/) || !ir.include?(intrinsic)
end
objdump = File.join(toolchain, 'bin/llvm-objdump')
disassembly, status = Open3.capture2(objdump, '-d', File.join(out, 'client.o'))
abort 'Client disassembly failed' unless status.success?
if int31
  abort 'Interrupt handler did not call the ordinary C dispatcher' unless
    File.read(File.join(out, 'client.ll')).match?(/\bcall\b[^\n]*@dispatch\(/)
  abort 'Client did not emit INT31 and IRETD' unless
    disassembly.match?(/\bcd 31\s+int\b/i) && disassembly.match?(/\biret[ld]?\b/i)
elsif ldt
  monitor_disassembly, monitor_status = Open3.capture2(objdump, '-d', File.join(out, 'monitor.o'))
  abort 'Monitor disassembly failed' unless monitor_status.success?
  [monitor_disassembly, disassembly].each do |dump|
    abort 'LLDT/SLDT did not lower to instructions' unless
      dump.match?(/\blldt(?:w|l)?\b/i) && dump.match?(/\bsldt(?:w|l)?\b/i)
  end
  abort 'LDT client did not emit INT3 and IRETD' unless
    disassembly.match?(/\bint3\b/i) && disassembly.match?(/\biret[ld]?\b/i)
elsif control_reads
  ir = File.read(File.join(out, 'client.ll'))
  abort 'CR0/CR4 reads are missing from client IR' unless
    ir.include?('@llvm.x86.read.cr0()') && ir.include?('@llvm.x86.read.cr4()')
  abort 'CR0/CR4 reads used inline assembly' if ir.match?(/\basm\b/)
  abort 'Client did not emit both control-register MOVs' unless
    disassembly.match?(/\bmovl?\s+%cr0,/i) && disassembly.match?(/\bmovl?\s+%cr4,/i)
else
  abort 'Client entry is not a first-instruction INT3' unless
    disassembly.match?(/<client_entry>:\s*\n\s*[0-9a-f]+:\s+cc\s+int3\b/i)
end
disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
bat = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(bat, "@ECHO OFF\r\nPROBE.COM\r\nPASS.COM\r\n")
[['PROBE.COM', File.join(out, 'PROBE.COM')], ['PASS.COM', File.join(out, 'PASS.COM')], ['AUTOEXEC.BAT', bat], ['FDAUTO.BAT', bat]].each do |name, path|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, path, "::#{name}")
end
if control_reads
  map = File.read(File.join(out, 'PROBE.COM.map'))
  symbol_address = lambda do |name|
    match = map.match(/^\s*([0-9a-f]+)\s+[0-9a-f]+\s+[0-9a-f]+\s+\d+\s+#{Regexp.escape(name)}\s*$/i)
    abort "Link map is missing #{name}" unless match
    Integer(match[1], 16)
  end
  symbols = %w[control_start monitor_resume control_pause control_checkpoint
               control_release control_cr0_before control_cr0_changed
               control_cr0_restored control_cr4_before control_cr4_changed
               control_bad control_visits].to_h do |name|
    [name, symbol_address.call(name)]
  end
  server = TCPServer.new('127.0.0.1', 0)
  port = server.addr[1]
  server.close
  gdb_script = File.join(out, 'control-reads.gdb')
  client_offset = ->(name) { symbols.fetch(name) - 0x10000 }
  monitor_offset = ->(name) { symbols.fetch(name) }
  File.write(gdb_script, <<~GDB)
    set pagination off
    set confirm off
    target remote 127.0.0.1:#{port}
    set $dos_base = CONTROL_DOS_LINEAR_BASE
    set $pause_addr = $dos_base + #{client_offset.call('control_pause')}
    set $resume_addr = $dos_base + #{monitor_offset.call('monitor_resume')}
    set $checkpoint_addr = $dos_base + #{client_offset.call('control_checkpoint')}
    set $release_addr = $dos_base + #{client_offset.call('control_release')}
    set $cr0_before_addr = $dos_base + #{client_offset.call('control_cr0_before')}
    set $cr0_changed_addr = $dos_base + #{client_offset.call('control_cr0_changed')}
    set $cr0_restored_addr = $dos_base + #{client_offset.call('control_cr0_restored')}
    set $cr4_before_addr = $dos_base + #{client_offset.call('control_cr4_before')}
    set $cr4_changed_addr = $dos_base + #{client_offset.call('control_cr4_changed')}
    set $bad_addr = $dos_base + #{client_offset.call('control_bad')}
    set $visits_addr = $dos_base + #{client_offset.call('control_visits')}
    set {unsigned char}($dos_base + #{monitor_offset.call('control_start')}) = 1
  GDB
  File.open(gdb_script, 'a') do |gdb|
    2.times do |slot|
      gdb.write(<<~GDB)
        hbreak *$pause_addr
        continue
        delete $bpnum
        set $stage = *(unsigned int *)$checkpoint_addr
        set $before = *(unsigned int *)($cr0_before_addr + #{slot * 4})
        set $cr4_before = *(unsigned int *)($cr4_before_addr + #{slot * 4})
        if $stage != #{slot * 2 + 1} || $before != $cr0 || ($cr0 & 1) == 0 || $cr4_before != $cr4
          printf "Initial control-register read mismatch at stage %u\\n", $stage
          quit 1
        end
        set $original_cr0 = $cr0
        set $cr0 = $cr0 ^ 0x20
        set {unsigned char}$release_addr = $stage
        printf "GDB_TOGGLE checkpoint=%u CR0=%08x CR4=%08x\\n", $stage, $cr0, $cr4
        stepi
        hbreak *$pause_addr
        continue
        delete $bpnum
        set $stage = *(unsigned int *)$checkpoint_addr
        set $changed = *(unsigned int *)($cr0_changed_addr + #{slot * 4})
        set $cr4_changed = *(unsigned int *)($cr4_changed_addr + #{slot * 4})
        if $stage != #{slot * 2 + 2} || $changed != $cr0 || $cr0 != ($before ^ 0x20) || $cr4_changed != $cr4 || $cr4_before != $cr4
          printf "Live control-register read mismatch at stage %u\\n", $stage
          quit 1
        end
        set $cr0 = $original_cr0
        set {unsigned char}$release_addr = $stage
        printf "GDB_RESTORE checkpoint=%u CR0=%08x CR4=%08x\\n", $stage, $cr0, $cr4
        stepi
      GDB
    end
    gdb.write(<<~GDB)
      hbreak *$resume_addr
      continue
      delete $bpnum
      set $entry_count = *(unsigned int *)$visits_addr
      if $entry_count != 2 || *(unsigned int *)$bad_addr != 0
        printf "Client acceptance mismatch at entry %u\\n", $entry_count
        quit 1
      end
      if *(unsigned int *)$cr0_restored_addr != *(unsigned int *)$cr0_before_addr || *(unsigned int *)($cr0_restored_addr + 4) != *(unsigned int *)($cr0_before_addr + 4)
        printf "CR0 did not restore its original value\\n"
        quit 1
      end
      printf "CONTROL_GUEST_DEBUGGER_PASS entries=%u\\n", $entry_count
      detach
    GDB
  end
  debugcon = File.join(out, 'debugcon.log')
  gdb_log = File.join(out, 'gdb.log')
  qemu_log = File.join(out, 'qemu.log')
  command = ['qemu-system-i386', '-name', "llvm-issue386-control-#{Process.pid}",
             '-machine', 'pc', '-cpu', 'pentium', '-m', '16', '-display', 'none',
             '-serial', 'none', '-monitor', 'none', '-no-reboot', '-boot', 'a',
             '-nic', 'none', '-drive', "file=#{disk},format=raw,if=floppy",
             '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-debugcon', 'stdio', '-gdb', "tcp:127.0.0.1:#{port}"]
  read_pipe, write_pipe = IO.pipe
  pid = Process.spawn(*command, out: write_pipe, err: qemu_log)
  write_pipe.close
  debug_output = +''
  reaped = false
  receipt = {pid: pid, command: command, inputs: hashes, state: 'running', gdb: gdb_script}
  begin
    until (ready = debug_output.match(/^CONTROL_READY ([0-9a-f]{4})\r?\n/i))
      debug_output << read_pipe.readpartial(4096)
    end
    real_base = Integer(ready[1], 16) << 4
    File.write(gdb_script, File.read(gdb_script).sub('CONTROL_DOS_LINEAR_BASE', real_base.to_s))
    File.write(debugcon, debug_output)
    File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
    gdb_status = system('gdb', '-q', '-batch', '-x', gdb_script,
                        out: gdb_log, err: [:child, :out])
    receipt[:gdb_success] = !!gdb_status
    abort 'GDB control-register guest oracle failed' unless gdb_status &&
      File.read(gdb_log).include?('CONTROL_GUEST_DEBUGGER_PASS entries=2')
    debug_output << read_pipe.read
    File.write(debugcon, debug_output)
    _, qemu_status = Process.wait2(pid)
    reaped = true
    receipt[:qemu_exit_status] = qemu_status.exitstatus
    abort 'Guest did not reach the expected terminal return' unless qemu_status.exitstatus == 1
    abort 'Input changed during acceptance' unless
      inputs.all? { |path| Digest::SHA256.file(path).hexdigest == hashes[path] }
    receipt[:state] = 'passed'
    receipt[:control_register_reads] = true
    File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
    ps, ps_status = Open3.capture2('ps', '-eo', 'args')
    abort 'Could not inspect guest ownership' unless ps_status.success?
    abort 'Owned QEMU remains' if ps.lines.any? { |line| line.include?('qemu-system') && line.include?(disk) }
    puts 'PASS i386 CR0/CR4 live reads and externally observed CR0.NE change'
  ensure
    read_pipe.close unless read_pipe.closed?
    unless reaped
      begin
        Process.kill('TERM', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
      end
    end
  end
  exit 0
end
trace = File.join(out, 'qemu-int.log')
command = ['qemu-system-i386', '-name', "llvm-issue#{ldt ? 372 : (int31 ? 371 : 358)}-#{Process.pid}", '-machine', 'pc',
           '-cpu', '486', '-m', '16', '-display', 'none', '-serial', 'none', '-monitor', 'none',
           '-no-reboot', '-boot', 'a', '-nic', 'none', '-drive', "file=#{disk},format=raw,if=floppy",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-d', 'int', '-D', trace]
pid = Process.spawn(*command, out: File.join(out, 'qemu.log'), err: [:child, :out])
receipt = {pid: pid, command: command, inputs: hashes, state: 'running'}
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
reaped = false
begin
  _, status = Process.wait2(pid)
  reaped = true
  receipt[:exit_status] = status.exitstatus
ensure
  unless reaped
    begin
      Process.kill('TERM', pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
  File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
end
ps, ps_status = Open3.capture2('ps', '-eo', 'args')
abort 'Could not inspect guest ownership' unless ps_status.success?
abort 'Owned QEMU remains' if ps.lines.any? { |s| s.include?('qemu-system') && s.include?(disk) }
abort "Guest exited #{receipt[:exit_status]}, expected 1" unless receipt[:exit_status] == 1
# QEMU logs the interrupt before the handler executes, so this checks the
# incoming registers without introducing assembly into either guest source.
log = File.read(trace)
vector = int31 ? '31' : '03'
events = log.split(/(?=\s*\d+: v=#{vector}\s)/).select { |s| s.match?(/\A\s*\d+: v=#{vector}\s/) }
events.select! { |s| s.match?(/cpl=0\s+IP=0028:0001[0-9a-f]{4}/i) }
count = int31 ? 6 : 2
abort "Expected #{count} client INT#{vector} entries, found #{events.size}" unless events.size == count
expected = { 'EDX' => '456789ab', 'ESI' => '56789abc', 'EDI' => '6789abcd',
             'EBP' => '789abcde' }
int31_inputs = [%w[12340000 23450000 34560001], %w[12340001 23450027 34560000],
                %w[12340000 23450000 34560000]]
events.each_with_index do |event, index|
  if ldt
    segments = %w[DS ES SS].to_h do |name|
      match = event.match(/^\s*#{name}\s*=\s*([0-9a-f]{4})\s+([0-9a-f]{8})/i)
      abort "Missing #{name} descriptor in LDT trace" unless match
      [name, match.captures.map { |value| value.to_i(16) }]
    end
    abort 'DS, ES and SS did not all load the TI=1 selector' unless
      segments.values.all? { |selector, _base| selector == 0x0c }
    segment_bases = segments.values.map(&:last).uniq
    abort 'DS, ES and SS did not use the same LDT base' unless segment_bases.size == 1
    cs = event.match(/^\s*CS\s*=\s*([0-9a-f]{4})\s+([0-9a-f]{8})/i)
    ldt_state = event.match(/^\s*LDT=\s*([0-9a-f]{4})\s+([0-9a-f]{8})\s+([0-9a-f]{8})/i)
    gdt_state = event.match(/^\s*GDT=\s*([0-9a-f]{8})\s+([0-9a-f]{8})/i)
    idt_state = event.match(/^\s*IDT=\s*([0-9a-f]{8})\s+([0-9a-f]{8})/i)
    abort 'Missing active GDT, IDT, CS or LDTR state in LDT trace' unless
      cs && ldt_state && gdt_state && idt_state
    cs_base = cs[2].to_i(16)
    ldt_selector, ldt_base, ldt_limit = ldt_state.captures.map { |value| value.to_i(16) }
    gdt_base, gdt_limit = gdt_state.captures.map { |value| value.to_i(16) }
    idt_base, idt_limit = idt_state.captures.map { |value| value.to_i(16) }
    abort 'Wrong live LDT selector or descriptor-table limits' unless
      ldt_selector == 0x38 && ldt_limit == 0x0f && gdt_limit == 0x3f && idt_limit == 0x1f
    abort 'Private GDT/LDT/IDT bases were not distinct and present' unless
      [gdt_base, ldt_base, idt_base].all?(&:positive?) && [gdt_base, ldt_base, idt_base].uniq.size == 3
    expected_data_base = (cs_base + 0x1000) & 0xffff_ffff
    abort 'LDT data base did not differ from GDT code base by 0x1000' unless
      segment_bases.first == expected_data_base
  end
  if int31
    regs = expected.merge(%w[EAX EBX ECX].zip(int31_inputs.fetch(index % 3)).to_h)
  elsif !ldt
    regs = expected.merge('EAX' => negative ? '12345679' : '12345678',
                          'EBX' => '23456789', 'ECX' => '3456789a')
  else
    regs = {}
  end
  regs.each { |reg, value| abort "Bad #{reg}" unless event.match?(/\b#{reg}=#{value}\b/i) }
  if ldt
    abort 'LDT alias stack pointer lost its high word' unless
      event.match?(/\bESP=0001[0-9a-f]{4}\b/i)
  else
    abort 'ESP did not retain its high word' unless event.match?(/\bESP=0001[0-9a-f]{4}\b/i)
  end
  flags = event[/\bEFL=([0-9a-f]+)\b/i, 1]
  abort 'EFLAGS mismatch' unless flags && (int31 ? (flags.to_i(16) & 0x641) == 0x41 : flags == '00000047')
end
abort 'Input changed during acceptance' unless inputs.all? { |p| Digest::SHA256.file(p).hexdigest == hashes[p] }
receipt[:negative_control] = !!negative
receipt[:int31_optimization] = optimization if int31
receipt[:ldt_roundtrip] = true if ldt
receipt[:state] = 'passed'
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
if ldt
  puts 'PASS C-only live LDT selector and aliased data access'
elsif int31
  puts "PASS C-only INT31 register dispatch at -#{optimization}"
else
  puts(negative ? 'PASS negative register control rejected' :
       'PASS IA16/i386 context transfer and protected interrupt')
end
