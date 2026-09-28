# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'fileutils'
require 'open3'
require 'shellwords'
require 'json'
abort "usage: ruby run.rb TOOLCHAIN OUTPUT-DIRECTORY" unless ARGV.size == 2
compiler,out=ARGV.map { |p| File.expand_path(p) }
root=File.expand_path(__dir__)
source=File.expand_path('../interrupt-runtime', __dir__)
FileUtils.mkdir_p(out)
def command(*args); args.map { |x| Shellwords.escape(x.to_s).gsub('$','$$') }.join(' '); end
def ninja_path(path); path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:'); end
rows=[]
%w[O0 O2 Os Oz].each do |opt|
 lane=File.join(out,opt); FileUtils.mkdir_p(lane)
 cc=["#{compiler}/bin/clang",'-target','ia16-none-elf','-march=8086','-mmemory-model=small',"-#{opt}",'-ffreestanding','-fno-strict-aliasing','-fno-asynchronous-unwind-tables','-fno-stack-protector','-mllvm','-verify-machineinstrs']
 File.write("#{lane}/build.ninja", <<~NINJA)
 rule compile
   command = #{command(*cc,'-c',"#{root}/compare.c",'-o','compare.o')}
 rule asmout
   command = #{command(*cc,'-S',"#{root}/compare.c",'-o','compare.s')}
 rule fixture
   command = #{command('nasm','-f','elf32',"#{root}/start.asm",'-o','start.o')}
 rule boot
   command = #{command('nasm','-f','bin',"#{source}/boot.asm",'-o','boot.bin')}
 rule link
   command = #{command('ld','-m','elf_i386','-T',"#{source}/runtime.ld",'start.o','compare.o','-o','runtime.elf')}
 rule binary
   command = #{command("#{compiler}/bin/llvm-objcopy",'-O','binary','runtime.elf','runtime.bin')}
 build compare.o: compile #{ninja_path(root + '/compare.c')} | #{ninja_path(compiler + '/bin/clang')}
 build compare.s: asmout #{ninja_path(root + '/compare.c')} | #{ninja_path(compiler + '/bin/clang')}
 build start.o: fixture #{ninja_path(root + '/start.asm')}
 build boot.bin: boot #{ninja_path(source + '/boot.asm')}
 build runtime.elf: link start.o compare.o | #{ninja_path(source + '/runtime.ld')}
 build runtime.bin: binary runtime.elf
 default runtime.bin boot.bin compare.s
 NINJA
 log,status=Open3.capture2e('ninja','-C',lane); File.write("#{lane}/build.log",log); abort log unless status.success?
 data=File.binread("#{lane}/runtime.bin"); abort 'oversized payload' if data.bytesize>8192
 File.binwrite("#{lane}/runtime.img",(File.binread("#{lane}/boot.bin")+data).ljust(1474560,"\0"))
 asm=File.read("#{lane}/compare.s")
 matches=asm.scan(/\bcmpl\s+\$(?:20|21),\s*%ss:/).size
 abort "optimized compare absent #{opt}" if opt!='O0' && matches<2
 args=[ENV.fetch('QEMU_I386', 'qemu-system-i386'),'-machine','pc','-cpu','486','-m','16M','-display','none','-serial','none','-monitor','none','-no-reboot','-device','isa-debug-exit,iobase=0xf4,iosize=0x04','-drive',"file=#{lane}/runtime.img,format=raw,if=floppy",'-boot','a']
 output,status=Open3.capture2e(*args); File.write("#{lane}/qemu.log",args.shelljoin+"\n"+output)
 abort "FAIL #{opt}: exit #{status.exitstatus}" unless status.exitstatus==33
 rows << {opt:opt,exit:status.exitstatus,optimized_compares:matches,payload_bytes:data.bytesize}
 puts "PASS compare #{opt}: 21 calls at SS:fffc, full high-half/segment/stack/guard checks; cmpl=#{matches}"
end
File.write("#{out}/results.json",JSON.pretty_generate(rows)+"\n")
