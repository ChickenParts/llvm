#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'fileutils'
require 'open3'
require 'tmpdir'
require_relative 'bundle'
config=JSON.parse(File.read(ARGV.fetch(0)))
original_server=config.fetch('server')
original_source=config.fetch('source_root')
failures=[]
Dir.mktmpdir('native-vm-freshness-',File.dirname(config.fetch('build'))) do |tmp|
  build=tmp+'/build'; FileUtils.mkdir_p(build); config['build']=build
  path=tmp+'/config.json'; File.write(path,JSON.generate(config))
  helper=File.join(__dir__,'bundle.rb')
  _,err,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
  abort "freshness fixture setup failed: #{err}" unless status.success?
  acceptance=build+'/acceptance.json'; File.write(acceptance,'old success')
  config['server']=build+'/payload/nextvm/source/DEVELOP-mc68020/PS'
  File.write(path,JSON.generate(config))
  _,_,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
  if status.success? || File.exist?(acceptance) || File.exist?(build+'/bundle-receipt.json')
    failures << 'rejected overlapping input preserves stale success receipts'
  end
  %w[acceptance.json bundle-receipt.json].each do |input_name|
    config['server']=original_server; File.write(path,JSON.generate(config))
    _,err,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
    abort "input-alias fixture failed: #{err}" unless status.success?
    File.write(acceptance,'owned acceptance fixture')
    input=build+'/'+input_name; bytes=File.binread(input)
    config['server']=input; File.write(path,JSON.generate(config))
    _,_,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
    failures << "rejected receipt-as-input was removed: #{input_name}" if status.success? || !File.file?(input) || File.binread(input)!=bytes
  end
[build,tmp].each do |new_source|
  config['server']=original_server; config['source_root']=original_source
  File.write(path,JSON.generate(config))
  _,err,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
  abort "source-overlap fixture failed: #{err}" unless status.success?
  File.write(acceptance,'owned acceptance fixture')
  preserved=%w[bundle-receipt.json acceptance.json].to_h { |n| [build+'/'+n,File.binread(build+'/'+n)] }
  config['source_root']=new_source; File.write(path,JSON.generate(config))
  _,_,status=Open3.capture3(RbConfig.ruby,helper,'bundle',path)
  if status.success? || preserved.any? { |p,bytes| !File.file?(p) || File.binread(p)!=bytes }
    failures << 'rejected source-root overlap mutated newly selected source contents'
  end
end
config['source_root']=original_source
  # Only new launcher fixtures have their paths substituted. A preexisting VM
  # must be refused before any target executable can run.
  cwd=tmp+'/guest'; FileUtils.mkdir_p(cwd)
  File.write(cwd+'/PS.VM','preexisting fixture, not executable')
  File.write(cwd+'/results.txt',"VM_GENERATOR_RESULT=0\n")
  File.write(cwd+'/makevm.log',"Saving VM to file PS.VM ... Done.\nExiting PS\n")
  File.write(cwd+'/restore-results.txt',"VM_RESTORE_RESULT=0\n")
  recipe=NextstepWindowServerPSVMBundle.parse_develop_recipe!(config.fetch('source_root')+'/product/Makefile')
  scripts=NativeVM.launchers({'recipe'=>recipe})
  export=tmp+'/native-vm-results.tar'
  scripts.each do |name,data|
    File.write(tmp+'/'+name,data.gsub('/private/tmp/nextvm/source/DEVELOP-mc68020',cwd).
      gsub('/private/tmp/native-vm-results.tar',export).gsub('cd /private/tmp ',"cd #{tmp} "))
  end
  File.write(export,'stale exported success')
  _,_,status=Open3.capture3('/bin/sh',tmp+'/generate.sh')
  unless status.exitstatus==91 && File.read(cwd+'/results.txt')=="VM_GENERATOR_RESULT=NOT_RUN\n" && File.read(cwd+'/makevm.log').empty?
    failures << 'refused generation rerun preserves old successful generation evidence'
  end
  failures << 'refused generation leaves a stale export tar' if File.exist?(export)
  File.write(export,'stale exported success')
  _,_,status=Open3.capture3('/bin/sh',tmp+'/restore.sh')
  unless status.exitstatus==91 && File.read(cwd+'/restore-results.txt')=="VM_RESTORE_RESULT=NOT_RUN\n"
    failures << 'restore does not require fresh successful generation evidence'
  end
  failures << 'refused restore leaves a stale export tar' if File.exist?(export)
  # Exercise real tar failure in a new shell-launcher fixture. Replace only the
  # target invocation with the shell no-op; no M68k executable runs on the host.
  File.write(cwd+'/results.txt',"VM_GENERATOR_RESULT=0\n")
  launcher=File.read(tmp+'/restore.sh').sub('./PS -e',': -e')
  File.write(tmp+'/restore.sh',launcher)
  out,_,status=Open3.capture3('/bin/sh',tmp+'/restore.sh')
  if status.success? || out.include?('NEXT_NATIVE_VM_COMPLETE') || File.exist?(export)
    failures << 'failed tar export reports completion or leaves an export candidate'
  end
end
abort failures.join("\n") unless failures.empty?
puts 'Receipt/input preservation and generation/restore/export freshness verified without target execution'
