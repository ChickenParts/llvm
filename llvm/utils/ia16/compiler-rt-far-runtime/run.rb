#!/usr/bin/env ruby
# Link and execute near-model compiler-rt calls across MZ segment origins.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require_relative '../mz-runtime/check_mz'

options = {
  freedos: ENV['FREEDOS_IMAGE'],
  medium_archive: nil,
  large_archive: nil,
  small_archive: nil,
}
parser = OptionParser.new do |opts|
  opts.banner = "Usage: #{$PROGRAM_NAME} TOOLCHAIN OUTPUT-DIRECTORY [options]"
  opts.on('--freedos IMAGE', 'Bootable FreeDOS floppy image') { |value| options[:freedos] = value }
  opts.on('--medium-archive ARCHIVE', 'Medium IA-16 compiler-rt builtins archive') do |value|
    options[:medium_archive] = value
  end
  opts.on('--large-archive ARCHIVE', 'Large IA-16 compiler-rt builtins archive') do |value|
    options[:large_archive] = value
  end
  opts.on('--small-archive ARCHIVE', 'Small IA-16 compiler-rt builtins archive') do |value|
    options[:small_archive] = value
  end
end
parser.parse!
abort parser.to_s unless ARGV.size == 2

toolchain, output = ARGV.map { |path| File.expand_path(path) }
output = File.expand_path(output)
freedos = options[:freedos] && File.expand_path(options[:freedos])
medium_archive = options[:medium_archive] && File.expand_path(options[:medium_archive])
large_archive = options[:large_archive] && File.expand_path(options[:large_archive])
small_archive = options[:small_archive] && File.expand_path(options[:small_archive])
abort 'pass --freedos IMAGE or set FREEDOS_IMAGE' unless freedos
abort 'pass --medium-archive ARCHIVE' unless medium_archive
abort 'pass --large-archive ARCHIVE' unless large_archive
abort 'pass --small-archive ARCHIVE' unless small_archive

source = __dir__
shared_mz = File.expand_path('../mz-runtime', source)
clang = File.join(toolchain, 'bin/clang')
lld = File.join(toolchain, 'bin/ld.lld')
readobj = File.join(toolchain, 'bin/llvm-readobj')
objdump = File.join(toolchain, 'bin/llvm-objdump')
nasm = ENV.fetch('NASM', 'nasm')
mcopy = ENV.fetch('MCOPY', 'mcopy')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')

def fail_with(message)
  abort message
end

def run_command(label, output, *command, expected: 0)
  stdout, stderr, status = Open3.capture3(*command)
  code = status.exitstatus
  File.write(File.join(output, "#{label}.log"),
             "$ #{command.join(' ')}\n#{stdout}#{stderr}\n[exit #{code.inspect}]\n")
  good = expected == :failure ? !status.success? : code == expected
  return [stdout, stderr, code] if good
  fail_with("#{label} exited #{code.inspect}, expected #{expected}; see #{File.join(output, "#{label}.log")}")
end

def verify_relocation_contract!(text, symbol, far:)
  if far
    %W[R_386_16 R_386_SUB16 R_386_SEG16].each do |type|
      fail_with("far object lacks #{type} for #{symbol}") unless
        text.match?(/\b#{Regexp.escape(type)}\s+#{Regexp.escape(symbol)}(?:!|\s|$)/)
    end
    fail_with("far object also contains a near call to #{symbol}") if
      text.match?(/\bR_386_PC16\s+#{Regexp.escape(symbol)}(?:\s|$)/)
  else
    fail_with("near object lacks the expected PC16 call to #{symbol}") unless
      text.match?(/\bR_386_PC16\s+#{Regexp.escape(symbol)}(?:\s|$)/)
  end
end

def relocation_section(text, section)
  body = text[/^\s*Section \(\d+\) #{Regexp.escape(section)} \{\n(.*?)^\s*\}/m, 1]
  fail_with("relocation dump has no #{section}") unless body
  body
end

def map_section(path, name)
  line = File.readlines(path).find do |candidate|
    fields = candidate.split
    fields.size >= 5 && fields[-1] == name && fields[0].match?(/\A[0-9a-f]+\z/i)
  end
  fail_with("link map has no output section #{name}") unless line
  fields = line.split
  { vma: Integer(fields[0], 16), lma: Integer(fields[1], 16), line: line.strip }
end

def copy_to_dos(mcopy, image, host_path, dos_name, output, label)
  run_command(label, output, mcopy, '-i', image, '-o', host_path, "::#{dos_name}")
end

def boot_guest(output, qemu, disk)
  debug_log = File.join(output, 'guest-debug.log')
  qemu_log = File.join(output, 'guest-qemu.log')
  command = [
    qemu, '-machine', 'pc', '-cpu', '486', '-m', '16', '-display', 'none',
    '-monitor', 'none', '-serial', 'none', '-no-reboot', '-device',
    'isa-debug-exit,iobase=0xf4,iosize=0x04', '-debugcon', "file:#{debug_log}",
    '-global', 'isa-debugcon.iobase=0xe9', '-drive', "file=#{disk},format=raw,if=floppy",
    '-boot', 'order=a'
  ]
  stdout, stderr, status = Open3.capture3(*command)
  code = status.exitstatus
  File.write(qemu_log, "$ #{command.join(' ')}\n#{stdout}#{stderr}\n[exit #{code.inspect}]\n")
  guest_output = File.file?(debug_log) ? File.binread(debug_log) : '(no debugcon output)'
  fail_with("QEMU exited #{code.inspect}, expected 33; guest output: #{guest_output.inspect}") unless code == 33
  fail_with("guest did not report PASS: #{guest_output.inspect}") unless guest_output.include?('PASS')
  puts "PASS FreeDOS guest: QEMU exit #{code}; output #{guest_output.inspect}"
  { qemu_exit: code, output: guest_output, disk_sha256: Digest::SHA256.file(disk).hexdigest }
end

FileUtils.mkdir_p(output)
{ 'clang' => clang, 'LLD' => lld, 'llvm-readobj' => readobj,
  'llvm-objdump' => objdump, 'FreeDOS image' => freedos,
  'medium archive' => medium_archive, 'large archive' => large_archive,
  'small archive' => small_archive }.each do |name, path|
  fail_with("missing #{name}: #{path}") unless File.file?(path)
end

flags = ['--target=ia16-pc-msdos', '-march=8086', '-mmemory-model=small', '-Oz',
         '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-pic']
start_object = File.join(output, 'start.o')
far_object = File.join(output, 'payload-far.o')
near_object = File.join(output, 'payload-near.o')
run_command('assemble-start', output, clang, *flags, '-mia16-far-runtime', '-c',
            File.join(source, 'start.S'), '-o', start_object)
run_command('compile-far-payload', output, clang, *flags, '-mia16-far-runtime', '-c',
            File.join(source, 'payload.c'), '-o', far_object)
run_command('compile-near-payload', output, clang, *flags, '-c',
            File.join(source, 'payload.c'), '-o', near_object)

far_relocs, = run_command('inspect-far-relocations', output, readobj, '--relocations', far_object)
near_relocs, = run_command('inspect-near-relocations', output, readobj, '--relocations', near_object)
helpers = %w[__lshrsi3 __ashlsi3 __ashrsi3 __lshrdi3 __ashldi3 __ashrdi3
            __muldi3 __divdi3 __moddi3 __udivdi3 __umoddi3]
helpers.each { |helper| verify_relocation_contract!(far_relocs, helper, far: true) }
helpers.each { |helper| verify_relocation_contract!(near_relocs, helper, far: false) }
%w[__lshrsi3 __ashlsi3 __ashrsi3].each do |helper|
  %w[.rel.text.core.payload .rel.text.service.payload].each do |section|
    verify_relocation_contract!(relocation_section(far_relocs, section), helper, far: true)
  end
end
verify_relocation_contract!(relocation_section(far_relocs, '.rel.text.service.entry'),
                            '__lshrsi3', far: true)

disassembly, = run_command('inspect-far-disassembly', output, objdump,
                           '--triple=ia16-unknown-elf', '-dr', far_object)
service_block = disassembly[/<service_payload>:[\s\S]*?(?=\n[0-9a-f]+ <|\z)/i]
service_entry_block = disassembly[/<mz_service_far_entry>:[\s\S]*?(?=\n[0-9a-f]+ <|\z)/i]
service_shift_block = disassembly[/<mz_service_shift>:[\s\S]*?(?=\n[0-9a-f]+ <|\z)/i]
fail_with('service payload is not a decodable near C function') unless service_block
fail_with('service payload lacks immediate far compiler-rt calls') unless
  service_block.scan(/^\s*[0-9a-f]+:\s+9a\b/im).size >= 5
fail_with('far uint32 service shift lacks a far helper call/return') unless
  service_shift_block&.scan(/^\s*[0-9a-f]+:\s+9a\b/im)&.size == 1 &&
  service_shift_block.match?(/\blretw\b/i)
fail_with('far service entry lacks a near call and RETF') unless
  service_entry_block&.match?(/\bcallw\s+/i) &&
  service_entry_block.match?(/\blretw\b/i)

far_exe = File.join(output, 'far.exe')
far_map = File.join(output, 'far.map')
FileUtils.rm_f(far_exe)
run_command('link-far', output, lld, '-m', 'elf_ia16', '--oformat=mz',
            "-T#{File.join(source, 'runtime.ld')}", "-Map=#{far_map}",
            start_object, far_object, medium_archive, '-o', far_exe)

core = map_section(far_map, '.core')
service = map_section(far_map, '.service')
runtime = map_section(far_map, '.runtime')
data = map_section(far_map, '.data')
unless core[:vma].zero? && core[:lma].zero? && service[:vma].zero? && service[:lma] == 0x800 &&
       runtime[:vma].zero? && runtime[:lma] == 0x3000 && data[:vma].zero? && data[:lma] == 0x1000
  fail_with("unexpected VMA/LMA layout: #{[core, service, runtime, data].map { |s| s[:line] }.join('; ')}")
end
map_text = File.read(far_map)
helpers.each do |helper|
  fail_with("link map did not collect #{helper} in .fartext") unless
    map_text.include?(".fartext.#{helper}")
end
header = MZRuntime::Header.verify(far_exe, cs: 0, ip: 0x28, ss: 0x100, sp: 0x2000,
                                  dgroup_origin: 0x1000, memory_paragraphs: 0x5ff)
relocation_words = MZRuntime::Header.require_segment_relocation_words(
  far_exe, required_words: [0x80, 0x100, 0x300]
)
File.write(File.join(output, 'far-header.json'), JSON.pretty_generate(header) + "\n")

near_exe = File.join(output, 'near.exe')
FileUtils.rm_f(near_exe)
near_stdout, near_stderr, near_status = run_command(
  'link-near-cross-origin', output, lld, '-m', 'elf_ia16', '--oformat=mz',
  "-T#{File.join(source, 'runtime.ld')}", "-Map=#{File.join(output, 'near.map')}",
  start_object, near_object, small_archive, '-o', near_exe, expected: :failure
)
near_error = near_stdout + near_stderr
unless near_error.match?(
  /MZ R_386_PC16 relocation from section \.service to symbol __lshr(?:si|di)3 in section \.core crosses executable segment origins/
)
  fail_with("near control did not fail with the #360 origin diagnostic; see #{File.join(output, 'link-near-cross-origin.log')}")
end
fail_with('LLD left an executable after rejecting the near cross-origin link') if File.exist?(near_exe)

parent_com = File.join(output, 'MZRUN.COM')
fallback_com = File.join(output, 'MZFAIL.COM')
run_command('assemble-parent', output, nasm, '-f', 'bin', File.join(shared_mz, 'dos-parent.asm'),
            '-o', parent_com)
run_command('assemble-fallback', output, nasm, '-f', 'bin', File.join(shared_mz, 'fallback.asm'),
            '-o', fallback_com)
disk = File.join(output, 'freedos.img')
FileUtils.cp(freedos, disk)
autoexec = File.join(output, 'FDAUTO.BAT')
File.binwrite(autoexec, "@ECHO OFF\r\nMZRUN.COM\r\nMZFAIL.COM\r\n")
copy_to_dos(mcopy, disk, parent_com, 'MZRUN.COM', output, 'install-parent')
copy_to_dos(mcopy, disk, fallback_com, 'MZFAIL.COM', output, 'install-fallback')
copy_to_dos(mcopy, disk, autoexec, 'FDAUTO.BAT', output, 'install-autoexec')
copy_to_dos(mcopy, disk, far_exe, 'MZTEST.EXE', output, 'install-executable')
guest_result = boot_guest(output, qemu, disk)

compact_lane = File.join(output, 'compact')
FileUtils.mkdir_p(compact_lane)
compact_flags = flags.reject { |flag| flag == '-mmemory-model=small' } +
                ['-mmemory-model=compact', '-mia16-far-runtime']
compact_start = File.join(compact_lane, 'start.o')
compact_payload = File.join(compact_lane, 'payload.o')
run_command('assemble-start', compact_lane, clang, *compact_flags, '-c',
            File.join(source, 'start.S'), '-o', compact_start)
run_command('compile-far-payload', compact_lane, clang, *compact_flags, '-c',
            File.join(source, 'payload.c'), '-o', compact_payload)
compact_relocs, = run_command('inspect-far-relocations', compact_lane, readobj,
                               '--relocations', compact_payload)
helpers.each { |helper| verify_relocation_contract!(compact_relocs, helper, far: true) }
compact_exe = File.join(compact_lane, 'far.exe')
compact_map = File.join(compact_lane, 'far.map')
run_command('link-far', compact_lane, lld, '-m', 'elf_ia16', '--oformat=mz',
            "-T#{File.join(source, 'runtime.ld')}", "-Map=#{compact_map}",
            compact_start, compact_payload, large_archive, '-o', compact_exe)
compact_sections = %w[.core .service .runtime .data].to_h do |name|
  [name.delete_prefix('.').to_sym, map_section(compact_map, name)]
end
unless compact_sections[:core][:vma].zero? && compact_sections[:core][:lma].zero? &&
       compact_sections[:service][:vma].zero? && compact_sections[:service][:lma] == 0x800 &&
       compact_sections[:runtime][:vma].zero? && compact_sections[:runtime][:lma] == 0x3000 &&
       compact_sections[:data][:vma].zero? && compact_sections[:data][:lma] == 0x1000
  fail_with('compact link changed the MZ segment origins')
end
compact_map_text = File.read(compact_map)
helpers.each do |helper|
  fail_with("large archive did not provide fartext for #{helper}") unless
    compact_map_text.include?(".fartext.#{helper}")
end
unless compact_map_text.include?('(.fardata.') && compact_map_text.include?('(.farbss.')
  fail_with('compact link did not collect both far data and far BSS')
end
compact_header = MZRuntime::Header.verify(compact_exe, cs: 0, ip: 0x28, ss: 0x100,
                                          sp: 0x2000, dgroup_origin: 0x1000,
                                          memory_paragraphs: 0x5ff)
compact_relocation_words = MZRuntime::Header.require_segment_relocation_words(
  compact_exe, required_words: [0x80, 0x100, 0x300]
)
compact_disk = File.join(compact_lane, 'freedos.img')
FileUtils.cp(freedos, compact_disk)
compact_autoexec = File.join(compact_lane, 'FDAUTO.BAT')
File.binwrite(compact_autoexec, "@ECHO OFF\r\nMZRUN.COM\r\nMZFAIL.COM\r\n")
copy_to_dos(mcopy, compact_disk, parent_com, 'MZRUN.COM', compact_lane, 'install-parent')
copy_to_dos(mcopy, compact_disk, fallback_com, 'MZFAIL.COM', compact_lane, 'install-fallback')
copy_to_dos(mcopy, compact_disk, compact_autoexec, 'FDAUTO.BAT', compact_lane, 'install-autoexec')
copy_to_dos(mcopy, compact_disk, compact_exe, 'MZTEST.EXE', compact_lane, 'install-executable')
compact_guest_result = boot_guest(compact_lane, qemu, compact_disk)

lto_guest_results = {}
%w[full thin].each do |lto_kind|
  lane = File.join(output, "lto-#{lto_kind}")
  FileUtils.mkdir_p(lane)
  lto_payload = File.join(lane, 'payload.o')
  lto_exe = File.join(lane, 'far.exe')
  lto_map = File.join(lane, 'far.map')
  run_command("compile-#{lto_kind}-lto-payload", lane, clang, *flags,
              '-mia16-far-runtime', "-flto=#{lto_kind}", '-c',
              File.join(source, 'payload.c'), '-o', lto_payload)
  run_command("link-#{lto_kind}-lto", lane, lld, '-m', 'elf_ia16', '--oformat=mz',
              "-T#{File.join(source, 'runtime.ld')}", "-Map=#{lto_map}",
              start_object, lto_payload, medium_archive, '-o', lto_exe)
  lto_sections = %w[.core .service .runtime .data].to_h do |name|
    [name.delete_prefix('.').to_sym, map_section(lto_map, name)]
  end
  unless lto_sections[:core][:vma].zero? && lto_sections[:core][:lma].zero? &&
         lto_sections[:service][:vma].zero? && lto_sections[:service][:lma] == 0x800 &&
         lto_sections[:runtime][:vma].zero? && lto_sections[:runtime][:lma] == 0x3000 &&
         lto_sections[:data][:vma].zero? && lto_sections[:data][:lma] == 0x1000
    fail_with("#{lto_kind} LTO changed the MZ segment origins")
  end
  lto_map_text = File.read(lto_map)
  helpers.each do |helper|
    fail_with("#{lto_kind} LTO did not preserve the far runtime provider for #{helper}") unless
      lto_map_text.include?(".fartext.#{helper}")
  end
  MZRuntime::Header.verify(lto_exe, cs: 0, ip: 0x28, ss: 0x100, sp: 0x2000,
                           dgroup_origin: 0x1000, memory_paragraphs: 0x5ff)
  lto_relocation_words = MZRuntime::Header.require_segment_relocation_words(
    lto_exe, required_words: [0x80, 0x100, 0x300]
  )
  lto_disk = File.join(lane, 'freedos.img')
  FileUtils.cp(freedos, lto_disk)
  lto_autoexec = File.join(lane, 'FDAUTO.BAT')
  File.binwrite(lto_autoexec, "@ECHO OFF\r\nMZRUN.COM\r\nMZFAIL.COM\r\n")
  copy_to_dos(mcopy, lto_disk, parent_com, 'MZRUN.COM', lane, 'install-parent')
  copy_to_dos(mcopy, lto_disk, fallback_com, 'MZFAIL.COM', lane, 'install-fallback')
  copy_to_dos(mcopy, lto_disk, lto_autoexec, 'FDAUTO.BAT', lane, 'install-autoexec')
  copy_to_dos(mcopy, lto_disk, lto_exe, 'MZTEST.EXE', lane, 'install-executable')
  lto_guest_results[lto_kind] = {
    sections: lto_sections,
    segment_relocation_words: lto_relocation_words,
    guest: boot_guest(lane, qemu, lto_disk),
  }
end

results = {
  feature: 'ia16-far-runtime',
  helpers: helpers,
  sections: { core: core, service: service, runtime: runtime, data: data },
  mz: { header: header, segment_relocation_words: relocation_words },
  no_option_control: 'rejected by the MZ R_386_PC16 cross-origin diagnostic',
  guest: guest_result,
  compact: {
    sections: compact_sections,
    header: compact_header,
    segment_relocation_words: compact_relocation_words,
    guest: compact_guest_result,
  },
  lto_guests: lto_guest_results,
}
File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
puts 'MZ compiler-rt far runtime PASS: CORE, near SERVICE, and far SERVICE reached far runtime providers'
