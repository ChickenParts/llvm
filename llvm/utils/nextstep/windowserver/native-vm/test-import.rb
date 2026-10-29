#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Synthetic tar fixtures exercise the parser only; they are not guest evidence.
require 'json'
require 'fileutils'
require 'open3'
require 'tmpdir'
require 'rubygems/package'
config_path=ARGV.fetch(0)
config=JSON.parse(File.read(config_path))
Dir.mktmpdir('native-vm-import-',File.dirname(config.fetch('build'))) do |tmp|
  build=tmp+'/build'; FileUtils.mkdir_p(build); config['build']=build
  path=tmp+'/config.json'; File.write(path,JSON.generate(config))
  helper=File.join(__dir__,'bundle.rb')
  run=->(mode,*args) { Open3.capture3(RbConfig.ruby,helper,mode,path,*args) }
  _,err,status=run.call('bundle'); abort "import fixture setup failed: #{err}" unless status.success?
  record=JSON.parse(File.read(build+'/bundle-receipt.json'))
  data=record.fetch('payload').to_h { |rel,h| ['nextvm/'+rel,File.binread(build+'/payload/nextvm/'+rel)] }
  base='nextvm/source/DEVELOP-mc68020/'
  data.merge!(base+'makevm.log'=>"Saving VM to file PS.VM ... Done.\nExiting PS\n",
    base+'PS.VM'=>'synthetic parser fixture, not a generated VM',base+'results.txt'=>"VM_GENERATOR_RESULT=0\n",
    base+'restore-results.txt'=>"VM_RESTORE_RESULT=0\n",base+'restore.log'=>"3\nNEXT_NATIVE_VM_RESTORE_PASS")
  tar=tmp+'/results.tar'
  write_tar=->(entries) do
    File.open(tar,'wb') do |f|
      Gem::Package::TarWriter.new(f) do |t|
        entries.each { |name,bytes| t.add_file_simple(name,0o644,bytes.bytesize) { |out| out.write(bytes) } }
      end
    end
  end
  write_tar.call(data)
  _,err,status=run.call('import',tar); abort "valid parser fixture rejected: #{err}" unless status.success?
  acceptance=build+'/acceptance.json'
  abort 'parser success receipt absent' unless JSON.parse(File.read(acceptance)).fetch('status')=='PASS'
  mutations={
    'payload corruption'=>->(d) { d['nextvm/source/product/errs.ps']+='corrupted' },
    'missing payload'=>->(d) { d.delete('nextvm/source/product/errs.ps') },
    'generation failure'=>->(d) { d[base+'results.txt']="VM_GENERATOR_RESULT=1\n" },
    'restore failure'=>->(d) { d[base+'restore-results.txt']="VM_RESTORE_RESULT=1\n" },
    'missing arithmetic marker'=>->(d) { d[base+'restore.log']='NEXT_NATIVE_VM_RESTORE_PASS' },
    'empty VM'=>->(d) { d[base+'PS.VM']='' },
    'unexpected path'=>->(d) { d['nextvm/../unexpected']='must not be extracted' }
  }
  mutations.each do |name,mutate|
    altered=data.transform_values(&:dup); mutate.call(altered); write_tar.call(altered)
    File.write(acceptance,'stale')
    _,err,status=run.call('import',tar)
    abort "#{name} accepted or stale success survives: #{err}" if status.success? || File.exist?(acceptance)
  end
  File.open(tar,'wb') do |f|
    Gem::Package::TarWriter.new(f) do |t|
      (data.to_a+[data.first]).each { |name,bytes| t.add_file_simple(name,0o644,bytes.bytesize) { |out| out.write(bytes) } }
    end
  end
  _,err,status=run.call('import',tar); abort "duplicate member accepted: #{err}" if status.success?
  write_tar.call(data)
  _,err,status=run.call('import',tar); abort "parser recovery failed: #{err}" unless status.success?
end
puts 'Synthetic result parser: payload/status/marker/VM/path/duplicate mutations rejected; recovery passes (no runtime claim)'
