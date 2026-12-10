#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort "usage: ruby #{$PROGRAM_NAME} TOOLCHAIN DOS_IMAGE OUTPUT" unless ARGV.size == 3
toolchain, image, output = ARGV.map { |x| File.expand_path(x) }
root = File.realpath(File.join(__dir__, '../../../..'))
FileUtils.mkdir_p(File.dirname(output))
Dir.mkdir(output) # Claim a fresh output directory; never overwrite another run.
clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
objcopy = File.join(toolchain, 'bin/llvm-objcopy')
objdump = File.join(toolchain, 'bin/llvm-objdump')
nm = File.join(toolchain, 'bin/llvm-nm')
filecheck = File.join(toolchain, 'bin/FileCheck')
probe = File.join(__dir__, 'probe.c')
script = File.join(__dir__, 'runtime.ld')
header = File.join(root, 'clang/lib/Headers/ia16intrin.h')
codegen_test = File.join(root, 'clang/test/CodeGen/X86/ia16-interrupt-pm16.c')
abort 'paths with spaces are not supported in the Ninja graph' if [root, output, toolchain].any? { |p| p.match?(/\s/) }
%w[clang ld objcopy objdump nm FileCheck].zip([clang, ld, objcopy, objdump, nm, filecheck]).each do |name, path|
  abort "missing #{name}: #{path}" unless File.executable?(path)
end
qemu_request = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
qemu = if qemu_request.include?(File::SEPARATOR)
         File.expand_path(qemu_request)
       else
         resolved, status = Open3.capture2('which', qemu_request)
         abort "missing QEMU executable: #{qemu_request}" unless status.success?
         File.expand_path(resolved.strip)
       end
abort "missing QEMU executable: #{qemu}" unless File.executable?(qemu)
def resolve_tool(request)
  path = if request.include?(File::SEPARATOR)
           File.expand_path(request)
         else
           resolved, status = Open3.capture2('which', request)
           abort "missing executable: #{request}" unless status.success?
           File.expand_path(resolved.strip)
         end
  abort "missing executable: #{path}" unless File.executable?(path)
  path
end
ninja = resolve_tool(ENV.fetch('NINJA_BIN', 'ninja'))
mcopy = resolve_tool(ENV.fetch('MCOPY_BIN', 'mcopy'))
inputs = { 'image' => image, 'header' => header, 'probe' => probe,
           'codegen_test' => codegen_test, 'runner' => __FILE__,
           'linker_script' => script, 'clang' => clang, 'ld' => ld,
           'objcopy' => objcopy, 'objdump' => objdump, 'nm' => nm, 'FileCheck' => filecheck,
           'ninja' => ninja, 'mcopy' => mcopy, 'qemu' => qemu }
input_hashes = inputs.transform_values { |path| Digest::SHA256.file(path).hexdigest }

def run!(*args)
  puts "$ #{Shellwords.join(args)}"
  system(*args) || abort("command failed: #{Shellwords.join(args)}")
end

bindir = File.join(toolchain, 'bin')
graph = ["clang = #{clang}", "ld = #{ld}", "objcopy = #{objcopy}",
         "filecheck = #{filecheck}", "test = #{codegen_test}",
         "bindir = #{bindir}", "headerdir = #{File.dirname(header)}",
         "probe = #{probe}", "script = #{script}",
         'rule cc', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 -ffreestanding -fno-stack-protector -fno-builtin $opt $extra $lto -I$headerdir -c $probe -o $out',
         'rule ir', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 -ffreestanding -fno-stack-protector -fno-builtin $opt $extra $lto -I$headerdir -S -emit-llvm $probe -o $out',
         'rule codegen', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-stack-protector -I$headerdir $opt -S $test -o $out',
         'rule filecheck', '  command = $filecheck --input-file=$in $test && touch $out',
         'rule link', '  command = $ld -m elf_ia16 -T $script -Map=$out.map $in -o $out',
         'rule link_lto', '  command = $clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 -ffreestanding -fno-stack-protector -fno-builtin -flto -fuse-ld=lld -B$bindir -nostdlib -Wl,-T,$script -Wl,-m,elf_ia16 -Wl,--oformat=elf -Wl,-Map,$out.map $in -o $out',
         'rule raw', '  command = $objcopy -O binary $in $out']
lanes = { 'o0' => ['-O0', '', '', 1], 'oz' => ['-Oz', '', '', 1],
          'lto' => ['-Oz', '', '-flto', 1],
          'negative' => ['-Oz', '-DIA16_NEGATIVE_COMPARE', '', 9] }
lanes.each do |name, (opt, extra, lto, _expected)|
  link_rule = lto.empty? ? 'link' : 'link_lto'
  graph += ["build #{name}.o: cc $probe | #{header}", "  opt = #{opt}", "  extra = #{extra}", "  lto = #{lto}",
            "build #{name}.ll: ir $probe | #{header}", "  opt = #{opt}", "  extra = #{extra}", "  lto = #{lto}",
            "build #{name}.elf: #{link_rule} #{name}.o | $script",
            "build #{name}.com: raw #{name}.elf"]
end
graph += ["build codegen-o0.s: codegen $test | #{header}", "  opt = -O0",
          'build codegen-o0.ok: filecheck codegen-o0.s | $test',
          "build codegen-oz.s: codegen $test | #{header}", "  opt = -Oz",
          'build codegen-oz.ok: filecheck codegen-oz.s | $test']
File.write(File.join(output, 'build.ninja'), graph.join("\n") + "\n")
run!(ninja, '-C', output,
     *lanes.keys.flat_map { |n| ["#{n}.com", "#{n}.ll", "#{n}.elf"] },
     'codegen-o0.ok', 'codegen-oz.ok')
lanes.each_key do |name|
  ir = File.read(File.join(output, "#{name}.ll"))
  abort "#{name}: inline assembly found in LLVM IR" if ir.match?(/\basm\b/)
  abort "#{name}: missing native mode intrinsic" unless ir.include?('@llvm.x86.ia16.mode.switch')
  elf = File.join(output, "#{name}.elf")
  disassembly, status = Open3.capture2(objdump, '-d', '--mattr=+16bit-mode', elf)
  abort "#{name}: linked disassembly failed" unless status.success?
  File.write(File.join(output, "#{name}.dis"), disassembly)
  symbols, status = Open3.capture2(nm, '--defined-only', '--format=posix', '--print-size', elf)
  abort "#{name}: symbol lookup failed" unless status.success?
  match = symbols.match(/^pm_nmi\s+[Tt]\s+(\h+)\s+(\h+)$/i)
  abort "#{name}: cannot locate PM NMI handler" unless match && match[2].to_i(16) > 0
  start, size = match.captures.map { |field| field.to_i(16) }
  handler, status = Open3.capture2(objdump, '-d', '--mattr=+16bit-mode',
                                  "--start-address=#{start}", "--stop-address=#{start + size}",
                                  elf)
  abort "#{name}: handler disassembly failed" unless status.success?
  abort "#{name}: PM NMI handler did not return with IRETW" unless handler.match?(/\biretw\b/i)
  abort "#{name}: PM NMI handler unexpectedly calls out" if handler.match?(/\bcall[lw]?\b/i)
  abort "#{name}: PM NMI handler has an explicit DS memory reference" if handler.match?(/%ds:/i)
  memory = handler.lines.select { |line| line.include?('(') }
  bad_memory = memory.reject { |line| line.match?(/\(%bp\)|%ss:/i) }
  abort "#{name}: PM NMI handler has a non-SS memory operand: #{bad_memory.join}" unless bad_memory.empty?
end
manifest = { 'input_sha256' => input_hashes, 'lanes' => {} }
lanes.each do |name, (_, _, _, expected)|
  disk = File.join(output, "#{name}.img")
  FileUtils.cp(image, disk)
  autoexec = File.join(output, "#{name}.bat")
  File.binwrite(autoexec, "@ECHO OFF\r\nPROBE.COM\r\n")
  run!(mcopy, '-o', '-i', disk, File.join(output, "#{name}.com"), '::PROBE.COM')
  run!(mcopy, '-o', '-i', disk, autoexec, '::AUTOEXEC.BAT')
  run!(mcopy, '-o', '-i', disk, autoexec, '::FDAUTO.BAT')
  command = [qemu, '-name', "issue422-pm16-nmi-#{name}-#{Process.pid}", '-machine', 'pc',
             '-cpu', '486', '-m', '16', '-display', 'none', '-serial', 'none',
             '-monitor', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
             '-drive', "file=#{disk},format=raw,if=floppy", '-device',
             'isa-debug-exit,iobase=0xf4,iosize=0x04', '-debugcon',
             "file:#{File.join(output, "#{name}.debugcon.log")}", '-global',
             'isa-debugcon.iobase=0xe9', '-qmp', 'stdio']
  puts "$ #{Shellwords.join(command)}"
  qemu_input, qemu_output, qemu_error, wait_thread = Open3.popen3(*command)
  qemu_input.sync = true
  qmp_transcript = +''
  qemu_error_log = File.join(output, "#{name}.qemu-stderr.log")
  error_reader = Thread.new do
    File.open(qemu_error_log, 'wb') { |file| IO.copy_stream(qemu_error, file) }
  end
  read_qmp = lambda do
    line = qemu_output.gets
    abort "#{name}: QMP closed unexpectedly" unless line
    qmp_transcript << line
    JSON.parse(line)
  end
  qmp_command = lambda do |request|
    qemu_input.puts(JSON.generate(request))
    loop do
      response = read_qmp.call
      next if response.key?('event')
      abort "#{name}: QMP error: #{response['error']}" if response.key?('error')
      break response
    end
  end
  greeting = read_qmp.call
  abort "#{name}: missing QMP greeting" unless greeting.key?('QMP')
  qmp_command.call('execute' => 'qmp_capabilities')
  lane = { 'pid' => wait_thread.pid, 'command' => command, 'state' => 'running',
           'program_sha256' => Digest::SHA256.file(File.join(output, "#{name}.com")).hexdigest,
           'nmi_commands' => 0 }
  manifest['lanes'][name] = lane
  File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
  reaped = false
  begin
    debugcon = File.join(output, "#{name}.debugcon.log")
    loop do
      output_text = File.file?(debugcon) ? File.binread(debugcon) : ''
      break if output_text.include?('PM16_NMI_READY')
      if wait_thread.join(0)
        status = wait_thread.value
        reaped = true
        abort "#{name}: guest exited before PM NMI readiness (#{status.exitstatus})"
      end
      sleep 0.01
    end
    loop do
      output_text = File.file?(debugcon) ? File.binread(debugcon) : ''
      break if output_text.include?('PM16_NMI_RESUMED') || output_text.include?('PM16_NMI_FAIL')
      if wait_thread.join(0)
        break
      end
      qmp_command.call('execute' => 'inject-nmi')
      lane['nmi_commands'] += 1
      sleep 0.01
    end
    status = wait_thread.value
    reaped = true
    error_reader.join
    qemu_input.close unless qemu_input.closed?
    qemu_output.close unless qemu_output.closed?
    qemu_error.close unless qemu_error.closed?
    lane['exit_status'] = status.exitstatus
    lane['state'] = status.exitstatus == expected ? 'passed' : 'failed'
    lane['debugcon'] = File.file?(debugcon) ? File.binread(debugcon) : ''
    lane['qmp_log'] = qmp_transcript
    lane['assertions'] = [
      'C-only no-data, no-loadds interrupt function is linked in the PM gate',
      'QMP inject-nmi wakes the protected-mode HLT with IF clear',
      'IRETW restores CF=1, DF=1 and IF=0 after the NMI handler',
      'the guest leaves protected mode and completes DOS recovery'
    ]
  ensure
    unless reaped
      begin
        Process.kill('TERM', wait_thread.pid)
        wait_thread.join
      rescue Errno::ESRCH, Errno::ECHILD
        # The guest exited or was already reaped.
      end
    end
    error_reader.join unless error_reader.join(0)
    qemu_input.close unless qemu_input.closed?
    qemu_output.close unless qemu_output.closed?
    qemu_error.close unless qemu_error.closed?
    File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
  end
  ps, ps_status = Open3.capture2('ps', '-eo', 'args')
  abort 'could not inspect process list' unless ps_status.success?
  abort "guest still present: #{disk}" if ps.lines.any? { |line| line.include?(File.basename(qemu)) && line.include?(disk) }
  unless lane.fetch('debugcon', '').include?('PM16_NMI_RESUMED')
    abort "#{name}: guest did not report NMI resumption; see #{debugcon}"
  end
  abort "#{name}: expected one injected NMI, observed #{lane['nmi_commands']}" unless lane['nmi_commands'] == 1
  abort "#{name}: guest exit #{lane['exit_status'].inspect}, expected #{expected}" unless lane['state'] == 'passed'
end
manifest['final_input_sha256'] = inputs.transform_values { |path| Digest::SHA256.file(path).hexdigest }
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(manifest))
abort 'an input changed during the run' unless manifest['final_input_sha256'] == manifest['input_sha256']
puts 'All mode-switch guest lanes passed.'
