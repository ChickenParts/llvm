#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest';require 'json';require 'fileutils';require 'open3';require 'shellwords';require 'rubygems/package'
require_relative '../native-vm/bundle'
module Next31ColorBundle
 module_function
 def sha(p) = Digest::SHA256.file(p).hexdigest
 def inside(a,b) = a==b || b.start_with?(a+'/')
 def context(config,profile,output,link_receipt)
  $native_vm_mode='check'
  c=NativeVM.context(File.realpath(config));base=NativeVM.check(c)
  dir=File.realpath(profile);pin=JSON.parse(File.read(dir+'/profile-receipt.json'))
  text,status=Open3.capture2e(RbConfig.ruby,__dir__+'/stage.rb','--source-root',c['source_root'],'--output-dir',dir,'--verify')
  raise text unless status.success?
  link_receipt=File.realpath(link_receipt)
  link=JSON.parse(File.read(link_receipt))
  raise 'unbound server/profile pairing' unless link['format']=='next31-color-server-link-v1' &&
    link.fetch('source_profile')==pin && link.fetch('server')=={'path'=>c['server'],'sha256'=>c['server_sha256']}
  producer=File.realpath(__dir__+'/replay-link.rb')
  raise 'unrecognized link producer' unless link.fetch('producer')=={'path'=>producer,'sha256'=>sha(producer)}
  %w[compile_provenance link_plan].each do |key|
    entry=link.fetch(key)
    raise "changed #{key}" unless sha(entry.fetch('path'))==entry.fetch('sha256')
  end
  compile=JSON.parse(File.read(link.fetch('compile_provenance').fetch('path')))
  plan=JSON.parse(File.read(link.fetch('link_plan').fetch('path')))
  raise 'link compile/profile mismatch' unless compile.fetch('next31_color_profile')==pin && plan.fetch('calibrated_color_profile')==pin
  raise 'link input receipt mismatch' unless plan.fetch('actual_link_inputs')==link.fetch('inputs')
  %w[inputs logs].each{|key|link.fetch(key).each{|p,h|raise "changed link #{key}: #{p}" unless sha(p)==h}}
  out=File.expand_path(output)
  raise 'dedicated /mnt/build/llvm output required' unless out.start_with?('/mnt/build/llvm/')
  protected=[c['build'],c['source_root'],dir,File.realpath(__dir__),c['server'],config,link_receipt]
  raise 'output overlaps inputs' if protected.any?{|p|inside(out,p)||inside(p,out)}
  cursor='/'
  out.split('/').reject(&:empty?).each{|p|cursor=File.join(cursor,p);raise 'output symlink' if File.symlink?(cursor)}
  {'native'=>c,'base'=>base,'profile'=>pin,'output'=>out,'config'=>File.realpath(config),'profile_dir'=>dir,'link_receipt'=>link_receipt}
 end
 def expected(c)
  native=c['native'];root=native['build']+'/payload/nextvm/'
  files=c['base'].fetch('payload').to_h{|p,h|[p,File.binread(root+p)]}
  oldcmd='{(makevm.ps) run} stopped {handleerror abort} if (PS.VM) makevm'
  newcmd='{(makevm.ps) run (../../initialize-next31.ps) run} stopped {handleerror abort} if (PS.VM) makevm'
  flags=native['recipe']['vmflags']+['-K',native['recipe']['stream_key'],'-V',native['recipe']['version'],'-e']
  before=Shellwords.join(flags+[oldcmd]);after=Shellwords.join(flags+[newcmd])
  raise 'unexpected original generation launcher' unless files['generate.sh'].scan(before).size==1
  files['generate.sh']=files['generate.sh'].sub(before,after)
  before="./PS -e '1 2 add == (NEXT_NATIVE_VM_RESTORE_PASS) print flush quit'"
  cmd='1 2 add == (NEXT_NATIVE_VM_RESTORE_PASS\n) print flush {(../../probe-next31.ps) run} stopped {(NEXT31_COLOR_PROBE_FAILED\n) print flush} if quit'
  raise 'unexpected original restore launcher' unless files['restore.sh'].scan(before).size==1
  files['restore.sh']=files['restore.sh'].sub(before,Shellwords.join(['./PS','-e',cmd]))
  %w[initialize.ps probe.ps].each do |p|
   files[p=='initialize.ps' ? 'initialize-next31.ps' : 'probe-next31.ps']=File.binread(__dir__+'/'+p)
  end
  raise 'initializer does not match compiled source profile' unless Digest::SHA256.hexdigest(files['initialize-next31.ps'])==c['profile'].fetch('helpers').fetch('initialize.ps')
  files
 end
 def identity(c,files)
  {'format'=>'next31-calibrated-color-vm-bundle-v1',
   'native_config'=>c['config'],'base_bundle_sha256'=>sha(c['native']['build']+'/bundle-receipt.json'),
   'source_profile'=>c['profile'],'server'=>{'path'=>c['native']['server'],'sha256'=>c['native']['server_sha256']},
   'server_link_receipt'=>{'path'=>c['link_receipt'],'sha256'=>sha(c['link_receipt'])},
   'helper_sha256'=>sha(__FILE__),'probe_sha256'=>sha(__dir__+'/probe.ps'),
   'payload'=>files.to_h{|p,data|[p,Digest::SHA256.hexdigest(data)]}}
 end
 def write(c,rel,data)
  NativeVM.write({'build'=>c['output']},rel,data)
 end
 def check(c)
  files=expected(c);record=JSON.parse(File.read(c['output']+'/bundle-receipt.json'))
  raise 'profile bundle identity changed' unless record.reject{|k,_|k=='archive'}==identity(c,files)
  files.each{|p,data|path=NativeVM.safe(c['output'],'payload/nextvm/'+p);raise "profile payload changed: #{p}" unless File.binread(path)==data}
  actual=Dir.glob(c['output']+'/payload/nextvm/**/*',File::FNM_DOTMATCH).select{|p|File.file?(p)||File.symlink?(p)}.map{|p|p.delete_prefix(c['output']+'/payload/nextvm/')}.sort
  raise 'unexpected profile payload membership' unless actual==files.keys.sort
  path=NativeVM.safe(c['output'],'nextvm.tar')
  raise 'profile archive changed' unless record.fetch('archive')=={'path'=>path,'sha256'=>sha(path)}
  record
 end
 def bundle(c)
  FileUtils.mkdir_p(c['output'])
  raise 'unexpected output files' unless (Dir.children(c['output'])-%w[payload nextvm.tar bundle-receipt.json imported acceptance.json]).empty?
  files=expected(c)
  files.each{|p,data|write(c,'payload/nextvm/'+p,data)}
  path=NativeVM.safe(c['output'],'nextvm.tar')
  text,status=Open3.capture2e(c['native']['tar'],'--format=ustar','-cf',path,'-C',c['output']+'/payload','nextvm')
  raise text unless status.success?
  record=identity(c,files).merge('archive'=>{'path'=>path,'sha256'=>sha(path)})
  write(c,'bundle-receipt.json',JSON.pretty_generate(record)+"\n");check(c)
  puts "Explicit fixed calibrated-color VM bundle prepared: #{path}"
 end
 def read_entries(archive,allowed)
  entries={}
  File.open(archive,'rb') do |f|
   Gem::Package::TarReader.new(f) do |tar|
    tar.each do |e|
     n=e.full_name
     next if (e.directory? || (e.file? && n.end_with?('/'))) && e.header.size==0 && allowed.any?{|p|('nextvm/'+p).start_with?(n.end_with?('/') ? n : n+'/')}
     raise "invalid member #{n}" unless e.file? && n.start_with?('nextvm/')
     n=n.delete_prefix('nextvm/')
     raise "unexpected/duplicate member #{n}" unless allowed.include?(n) && !entries.key?(n)
     entries[n]=e.read
    end
   end
  end
  entries
 end
 def import(c,archive)
  record=check(c);archive=File.realpath(archive)
  raise 'result archive overlaps output' if inside(c['output'],archive)
  before=sha(archive);base='source/DEVELOP-mc68020/'
  extras=%w[makevm.log PS.VM results.txt restore.log restore-results.txt].map{|p|base+p}
  allowed=record.fetch('payload').keys+extras;entries={}
  raise 'oversized result archive' if File.size(archive)>64*1024*1024
  entries=read_entries(archive,allowed)
  record.fetch('payload').each{|p,h|raise "guest payload changed: #{p}" unless Digest::SHA256.hexdigest(entries.fetch(p))==h}
  raise 'VM generation failed' unless entries.fetch(base+'results.txt').lines.first=="VM_GENERATOR_RESULT=0\n"
  log=entries.fetch(base+'makevm.log')
  raise 'missing generation evidence' unless ['Saving VM to file PS.VM','Done.','NEXT31_COLOR_INITIALIZED'].all?{|m|log.include?(m)}
  raise 'VM restore failed' unless entries.fetch(base+'restore-results.txt')=="VM_RESTORE_RESULT=0\n"
  restore=entries.fetch(base+'restore.log')
  raise 'semantic probe failed' unless restore.lines.include?("3\n") && restore.include?('NEXT_NATIVE_VM_RESTORE_PASS') && restore.include?('NEXT31_COLOR_PROBE_PASS') && !restore.include?('NEXT31_COLOR_PROBE_FAILED') && !restore.include?('NEXT31_COLOR_ASSERT_FAILED')
  vm=entries.fetch(base+'PS.VM');raise 'empty VM' if vm.empty?
  check(c);raise 'result changed during import' unless before==sha(archive)
  extras.each{|p|write(c,'imported/'+File.basename(p),entries.fetch(p))}
  result={'format'=>'next31-calibrated-color-vm-acceptance-v1','status'=>'PASS','bundle_sha256'=>sha(c['output']+'/bundle-receipt.json'),'result_archive'=>{'path'=>archive,'sha256'=>before},'server'=>record['server'],'vm'=>{'bytes'=>vm.bytesize,'sha256'=>Digest::SHA256.hexdigest(vm)},'scope'=>'Fixed default-space native generation/restore and color semantic checks only; desktop and arbitrary CIE support not claimed'}
  write(c,'acceptance.json',JSON.pretty_generate(result)+"\n");puts JSON.pretty_generate(result)
 end
end
if $PROGRAM_NAME==__FILE__
 begin
  mode,config,profile,output,link_receipt,archive=ARGV
  raise 'usage: bundle.rb bundle|check|import NATIVE_CONFIG SOURCE_PROFILE OUTPUT LINK_RECEIPT [RESULT_TAR]' unless %w[bundle check import].include?(mode) && link_receipt && (mode=='import')==!archive.nil? && ARGV.size==(mode=='import' ? 6 : 5)
  c=Next31ColorBundle.context(config,profile,output,link_receipt)
  case mode
  when 'bundle' then Next31ColorBundle.bundle(c)
  when 'check' then Next31ColorBundle.check(c);puts 'Color profile bundle identity verified'
  when 'import' then Next31ColorBundle.import(c,archive)
  end
 rescue StandardError=>e
  warn "next31 color VM: #{e.message}";exit 1
 end
end
