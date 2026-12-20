#!/usr/bin/env ruby
# Exercise constant and dynamic context transfers with headless guest exits.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'

abort "Usage: #{$PROGRAM_NAME} CLANG LD.LLD NEW-OUTPUT-DIRECTORY" unless ARGV.size == 3
clang, linker, output = ARGV.map { |path| File.expand_path(path) }
abort 'missing compiler or ELF linker' unless [clang, linker].all? { |path| File.file?(path) && File.executable?(path) }
abort "Output directory already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)
headers = File.expand_path('../../../../clang/lib/Headers', __dir__)
abort "missing source resource headers: #{headers}" unless File.file?(File.join(headers, 'ia16intrin.h'))
Process.setrlimit(:CORE, 0)

def command_path(path)
  Shellwords.escape(path).gsub('$', '$$')
end

guest_c = <<~'C'
  #include <ia16intrin.h>
  #ifndef TEST_DYNAMIC
  #define TEST_DYNAMIC 0
  #endif
  #ifndef TEST_FLAGS
  #define TEST_FLAGS 0xfe85
  #endif
  #ifndef TEST_SP
  #define TEST_SP 0x0010
  #endif
  #ifndef TEST_SS
  #define TEST_SS 0x3000
  #endif
  #define CONTEXT                                                               \
    ((ia16_context_t){.ax = 0x1111, .bx = 0x2222, .cx = 0x3333, .dx = 0x4444,  \
                      .si = 0x5555, .di = 0x6666, .bp = 0x7777, .ds = 0x4567,  \
                      .es = 0x5678, .ss = TEST_SS, .sp = TEST_SP, .cs = 0x2000, \
                      .ip = 0x0100, .flags = TEST_FLAGS})
  #if TEST_DYNAMIC
  volatile ia16_context_t GuestContext = CONTEXT;
  #endif
  #if TEST_DYNAMIC == 2
  static volatile unsigned evaluations;
  static ia16_context_t load_context(void) {
    ia16_context_t local = GuestContext;
    local.ax = 0x1110 + ++evaluations;
    return local;
  }
  #endif
  [[noreturn]] void entry(void) {
  #if TEST_DYNAMIC == 1
    ia16_context_transfer(GuestContext);
  #elif TEST_DYNAMIC == 2
    ia16_context_transfer(load_context());
  #elif TEST_DYNAMIC == 3
    ia16_context_t local = GuestContext;
    ia16_context_ss_ptr_t p = (ia16_context_ss_ptr_t)&local;
    ia16_context_transfer(*p);
  #elif TEST_DYNAMIC == 4
    __builtin_ia16_context_transfer(0x1111, 0x2222, 0x3333, 0x4444,
         0x5555, 0x6666, 0x7777, 0x4567, 0x5678, TEST_SS, TEST_SP,
         GuestContext.cs, GuestContext.ip, GuestContext.flags);
  #else
    ia16_context_transfer(CONTEXT);
  #endif
  }
C

start_template = <<~'ASM'
  .code16
  .section .start,"ax"
  .globl _start
  _start:
    cli
    movw $0x00ff, %ax
    outb %al, $0x21
    outb %al, $0xa1
    movw $0x1800, %ax
    movw %ax, %ss
    movw $0xf000, %sp
    movw $TEST_SS, %ax
    movw %ax, %es
    movw $0x6cc6, %es:TEST_SP
    movw $TEST_CANARY_SEED, %es:(TEST_SP+6)
    movw %cs, %ax
    movw %ax, %ds
    movw $0x2000, %ax
    movw %ax, %es
    movw $landing, %si
    movw $0x0100, %di
    movw $(landing_end-landing), %cx
    cld
    rep movsb
    movw %cs, %ax
    movw %ax, %ds
    movw %ax, %es
    callw entry
  returned:
    movb $0x12, %al
    outb %al, $0xf4
    cli
    hlt

  landing:
    movw %ax, %cs:0x0200
    movw %bx, %cs:0x0202
    movw %cx, %cs:0x0204
    movw %dx, %cs:0x0206
    movw %si, %cs:0x0208
    movw %di, %cs:0x020a
    movw %bp, %cs:0x020c
    movw %sp, %ax
    movw %ax, %cs:0x020e
    pushfw
    popw %ax
    movw %ax, %cs:0x0210
    movw %ds, %ax
    movw %ax, %cs:0x0212
    movw %es, %ax
    movw %ax, %cs:0x0214
    movw %ss, %ax
    movw %ax, %cs:0x0216
    movw %cs, %ax
    movw %ax, %cs:0x0218

    cmpw $0x1111, %cs:0x0200
    jne failed
    cmpw $0x2222, %cs:0x0202
    jne failed
    cmpw $0x3333, %cs:0x0204
    jne failed
    cmpw $0x4444, %cs:0x0206
    jne failed
    cmpw $0x5555, %cs:0x0208
    jne failed
    cmpw $0x6666, %cs:0x020a
    jne failed
    cmpw $0x7777, %cs:0x020c
    jne failed
    cmpw $TEST_SP, %cs:0x020e
    jne failed
    movw %cs:0x0210, %ax
    andw $0x7fd7, %ax
    cmpw $TEST_NORMALIZED_FLAGS, %ax
    jne failed
    cmpw $0x4567, %cs:0x0212
    jne failed
    cmpw $0x5678, %cs:0x0214
    jne failed
    cmpw $TEST_SS, %cs:0x0216
    jne failed
    cmpw $0x2000, %cs:0x0218
    jne failed
    movw $TEST_SS, %ax
    movw %ax, %es
    cmpw $0x6cc6, %es:TEST_SP
    jne failed
    cmpw $0xa55a, %es:(TEST_SP+6)
    jne failed
    movb $0x10, %al
    outb %al, $0xf4
    cli
    hlt
  failed:
    movb $0x11, %al
    outb %al, $0xf4
    cli
    hlt
  landing_end:
ASM

packer = File.join(output, 'pack.rb')
File.write(packer, <<~'RUBY')
  boot, program, image = ARGV
  sector = File.binread(boot)
  payload = File.binread(program)
  abort 'invalid boot sector' unless sector.bytesize == 512 && sector.byteslice(510, 2) == "\x55\xaa".b
  abort 'payload exceeds boot loader read range' unless payload.bytesize <= 120 * 512
  File.binwrite(image, (sector + payload).ljust(1474560, "\0"))
RUBY

boot_source = File.binread(File.join(__dir__, 'boot.asm'))
lanes = [
  { name: 'constant-wrap-o0', opt: 'O0', model: 'tiny', dynamic: 0, flags: 0xfe85, sp: 0x0010 },
  { name: 'constant-normal-oz', opt: 'Oz', model: 'small', dynamic: 0, flags: 0x0c85, sp: 0xe000 },
  { name: 'dynamic-wrap-o0', opt: 'O0', model: 'small', dynamic: 1, flags: 0x0c85, sp: 0x0010 },
  { name: 'dynamic-wrap-oz', opt: 'Oz', model: 'tiny', dynamic: 1, flags: 0xfe85, sp: 0x0010 },
  { name: 'dynamic-odd-o2', opt: 'O2', model: 'small', dynamic: 1, flags: 0x0e85, sp: 0xe001 },
  { name: 'dynamic-value-oz', opt: 'Oz', model: 'small', dynamic: 2, flags: 0x0c85, sp: 0xe000 },
  { name: 'dynamic-ss-oz', opt: 'Oz', model: 'small', dynamic: 3, flags: 0x0e85, sp: 0xe000, ss: 0x1800 },
  { name: 'dynamic-scalar-oz', opt: 'Oz', model: 'tiny', dynamic: 4, flags: 0xfe85, sp: 0xe000 },
  { name: 'dynamic-full-lto', opt: 'Oz', model: 'small', dynamic: 2, flags: 0x0e85, sp: 0xe000, lto: '-flto=full' },
  { name: 'dynamic-thin-lto', opt: 'Oz', model: 'small', dynamic: 3, flags: 0x0c85, sp: 0xe000, lto: '-flto=thin' },
  { name: 'negative-canary', opt: 'Oz', model: 'small', dynamic: 0, flags: 0x0c85, sp: 0xe000, seed: 0x5aa5, exit: 35 }
]
results = []
lanes.each do |lane_config|
  lane = File.join(output, lane_config.fetch(:name))
  FileUtils.mkdir_p(lane)
  File.write(File.join(lane, 'guest.c'), guest_c)
  File.write(File.join(lane, 'start.S'), start_template)
  File.write(File.join(lane, 'boot.asm'), boot_source)
  File.write(File.join(lane, 'runtime.ld'), <<~LD)
    ENTRY(_start)
    SECTIONS {
     . = 0;
     .text : { *(.start) *(.text*) }
     .rodata : { *(.rodata*) }
     .data : { *(.data*) }
     .bss : { *(.bss*) *(COMMON) }
     /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
     ASSERT(. < 0xe000, "guest payload exceeds boot loader capacity")
    }
  LD
  ninja = <<~NINJA
    compiler = #{command_path(clang)}
    linker = #{command_path(linker)}
    nasm = /usr/bin/nasm
    ruby = #{command_path(RbConfig.ruby)}
    packer = ../pack.rb
    common = -ffreestanding -fno-builtin -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables -isystem #{command_path(headers)}
    rule start
      command = $compiler --target=ia16-none-elf -march=8086 -mmemory-model=#{lane_config.fetch(:model)} -#{lane_config.fetch(:opt)} $common -DTEST_CANARY_SEED=#{lane_config.fetch(:seed, 0xa55a)} -DTEST_SP=#{lane_config.fetch(:sp)} -DTEST_SS=#{lane_config.fetch(:ss, 0x3000)} -DTEST_NORMALIZED_FLAGS=#{(lane_config.fetch(:flags) & 0x0fd5) | 2} -c $in -o $out
      description = Assemble context guest
    rule context
      command = $compiler --target=ia16-none-elf -march=8086 -mmemory-model=#{lane_config.fetch(:model)} -#{lane_config.fetch(:opt)} $common -std=gnu23 #{lane_config.fetch(:lto, '')} -DTEST_SP=#{lane_config.fetch(:sp)} -DTEST_SS=#{lane_config.fetch(:ss, 0x3000)} -DTEST_FLAGS=#{lane_config.fetch(:flags)} -DTEST_DYNAMIC=#{lane_config.fetch(:dynamic)} -c $in -o $out
      description = Compile context guest
    rule elf
      command = $linker -m elf_ia16 -T runtime.ld start.o guest.o -o program.elf
      description = Link context guest ELF
    rule binary
      command = $linker -m elf_ia16 -T runtime.ld --oformat=binary start.o guest.o -o program.bin
      description = Link context guest image
    rule boot
      command = $nasm -f bin $in -o $out
      description = Assemble boot loader
    rule pack
      command = $ruby $packer boot.bin program.bin boot.img
      description = Pack headless guest image
    build start.o: start start.S
    build guest.o: context guest.c
    build program.elf: elf start.o guest.o | runtime.ld
    build program.bin: binary start.o guest.o | runtime.ld
    build boot.bin: boot boot.asm
    build boot.img: pack boot.bin program.bin | $packer
    default boot.img
  NINJA
  File.write(File.join(lane, 'build.ninja'), ninja)
  build_output, build_status = Open3.capture2e('ninja', '-C', lane, 'boot.img')
  File.write(File.join(lane, 'build.log'), build_output)
  abort "Ninja build failed for #{lane_config.fetch(:name)}:\n#{build_output}" unless build_status.success?
  qemu = [ENV.fetch('QEMU', 'qemu-system-i386'), '-cpu', '486', '-m', '16', '-drive', "file=#{File.join(lane, 'boot.img')},format=raw,if=floppy",
          '-boot', 'a', '-display', 'none', '-serial', 'none', '-monitor', 'none', '-no-reboot',
          '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
  ownership_path = File.join(lane, 'guest-ownership.json')
  ownership = { state: 'running', command: qemu, started_utc: Time.now.utc.to_s }
  status = nil
  File.open(File.join(lane, 'qemu.log'), 'w') do |log|
    pid = Process.spawn(*qemu, out: log, err: [:child, :out], pgroup: true)
    ownership[:pid] = pid
    File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
    begin
      _, status = Process.wait2(pid)
    ensure
      unless status
        begin
          Process.kill('TERM', -pid)
        rescue Errno::ESRCH
          # The owned guest exited while the runner was interrupted.
        end
        begin
          _, status = Process.wait2(pid)
        rescue Errno::ECHILD
          # The child was already reaped.
        end
      end
      ownership[:state] = 'reaped'
      ownership[:exit] = status&.exitstatus
      ownership[:signal] = status&.termsig
      File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
    end
  end
  expected = lane_config.fetch(:exit, 33)
  abort "Guest check failed for #{lane_config.fetch(:name)} (exit #{status&.exitstatus}); see #{lane}/qemu.log" unless status&.exitstatus == expected
  results << { lane: lane_config.fetch(:name), result: 'passed', qemu_exit: status.exitstatus,
               expected_exit: expected, image_sha256: Digest::SHA256.file(File.join(lane, 'boot.img')).hexdigest,
               canary_offset: (lane_config.fetch(:sp) + 6) & 0xffff,
               canary: lane_config.fetch(:seed, 0xa55a), flags: lane_config.fetch(:flags) }
  puts "PASS #{lane_config.fetch(:name)}: expected guest exit #{expected}"
end

File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
puts "PASS: #{results.size} context-transfer guest lanes"
