#!/usr/bin/env ruby
require 'json'; require 'digest'; require 'shellwords'; require 'optparse'; require 'fileutils'
options = {}
OptionParser.new do |p|
  p.on('--output PATH') { |v| options[:output] = File.expand_path(v) }
  p.on('--runtime-receipt PATH') { |v| options[:plan] = File.expand_path(v) }
  p.on('--toolchain PATH') { |v| options[:toolchain] = File.expand_path(v) }
  p.on('--sysroot PATH') { |v| options[:sysroot] = File.expand_path(v) }
end.parse!
abort 'required: --output --runtime-receipt --toolchain --sysroot' unless %i[output plan toolchain sysroot].all? { |k| options[k] }
r=options.fetch(:output); FileUtils.mkdir_p(r); source=__dir__; plan=options.fetch(:plan)
p=JSON.parse(File.read(plan)); spath=p.fetch('link_plan').fetch('path')
abort 'link plan drift' unless Digest::SHA256.file(spath).hexdigest==p.fetch('link_plan').fetch('sha256')
sp=JSON.parse(File.read(spath)); sp.fetch('receipts').each{|f,h| next if f.include?('/sound-providers/'); abort "receipt drift #{f}" unless Digest::SHA256.file(f).hexdigest==h}
startup=p.fetch('inputs').keys.find{|x|File.basename(x)=='pscrt0.o'}
abort 'runtime receipt has no startup object' unless startup
archives=p.fetch('inputs').keys.select{|x|x.end_with?('.a') && !File.basename(x).start_with?('libnextstep-windowserver-') && File.basename(x)!='libnext-original-sound-providers.a'}
([startup]+archives).each{|f|abort "runtime drift #{f}" unless Digest::SHA256.file(f).hexdigest==p.fetch('inputs').fetch(f)}
tools=File.join(options.fetch(:toolchain), 'bin')
flags=["--sysroot=#{options.fetch(:sysroot)}", *%w[--target=m68k-next-nextstep -mcpu=M68040 -msoft-float -std=gnu89 -O0 -fno-builtin -fno-pic -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables]]
cmds={
 'fixture.o'=>[tools+'/clang',*flags,'-c',source+'/privexec-acceptance.c','-o',r+'/fixture.o'],
 'probe.o'=>[tools+'/llvm-mc','-triple=m68k-next-nextstep','-mcpu=M68040','-filetype=obj',source+'/privexec-probe.s','-o',r+'/probe.o'],
 'fixture'=>[tools+'/ld64.lld','-arch','m68k','-static','-e','start','-seglinkedit','-segprot','__LINKEDIT','rwx','r','-o',r+'/fixture',startup,r+'/fixture.o',r+'/probe.o',*archives]
}
def ninja_escape(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end
lines=cmds.map.with_index{|(out,c),i|deps=out=='fixture' ? [r+'/fixture.o',r+'/probe.o',startup,*archives] : [c[c.index('-c') ? c.index('-c')+1 : c.index('-filetype=obj')+1],c[0]]; "rule c#{i}\n  command = #{c.shelljoin}\nbuild #{ninja_escape(r+'/'+out)}: c#{i} #{deps.map{|d|ninja_escape(d)}.join(' ')}\n"}.join("\n")
File.write(r+'/build.ninja',lines+"\ndefault #{ninja_escape(r+'/fixture')}\n")
File.write(r+'/INPUTS.json',JSON.pretty_generate({plan:plan,plan_sha256:Digest::SHA256.file(plan).hexdigest,commands:cmds,tool_hashes:cmds.values.map(&:first).uniq.to_h{|x|[x,Digest::SHA256.file(x).hexdigest]},source_hashes:Dir.glob(source+'/*').to_h{|x|[x,Digest::SHA256.file(x).hexdigest]}})+"\n")
