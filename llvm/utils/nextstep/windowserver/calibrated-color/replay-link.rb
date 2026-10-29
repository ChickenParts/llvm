#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run as a Ninja rule: bind the exact final executable to its verified source
# profile, CMake compile provenance and frozen qualified-runtime link replay.
require 'json';require 'digest';require 'open3';require_relative '../native-vm/bundle'
plan_path,profile,receipt=ARGV
abort 'usage: replay-link.rb PLAN SOURCE_PROFILE RECEIPT' unless ARGV.size==3
sha=->(p){Digest::SHA256.file(p).hexdigest}
plan_path=File.realpath(plan_path);profile=File.realpath(profile)
plan=JSON.parse(File.read(plan_path));pin=JSON.parse(File.read(profile+'/profile-receipt.json'))
abort 'plan/profile mismatch' unless plan.fetch('calibrated_color_profile')==pin
compile_path=File.dirname(profile)+'/generated/provenance.json'
compile=JSON.parse(File.read(compile_path))
abort 'compile/profile mismatch' unless compile.fetch('next31_color_profile')==pin
text,status=Open3.capture2e(RbConfig.ruby,__dir__+'/stage.rb','--source-root',pin.fetch('source_root'),'--output-dir',profile,'--verify')
abort text unless status.success?
inputs=plan.fetch('actual_link_inputs')
outputs=%w[partial_argv final_argv].flat_map do |key|
 plan.fetch(key).each_cons(2).filter_map{|flag,value|value if %w[-o -map].include?(flag)}
end
abort 'generated outputs cannot be immutable inputs' unless (inputs.keys & outputs).empty?
check_inputs=-> {inputs.each{|p,h|abort "changed link input #{p}" unless sha.call(p)==h}}
check_inputs.call
archive=File.dirname(profile)+'/lib/libnextstep-windowserver-graphics.a'
abort 'profile graphics archive absent from link' unless inputs.key?(archive) && plan.fetch('partial_argv').include?(archive)
final=plan.fetch('final_argv');output=File.expand_path(final.fetch(final.index('-o')+1));root=File.dirname(output)
abort 'private output required' unless root.start_with?('/mnt/build/llvm/') && File.realpath(root)==root && File.dirname(File.expand_path(receipt))==root
NativeVM.safe(root,File.basename(output));NativeVM.safe(root,File.basename(receipt))
logs={}
%w[partial final].each do |kind|
 argv=plan.fetch(kind+'_argv');abort 'unpinned linker' unless inputs.key?(argv.first)
 stdout,stderr,status=Open3.capture3(*argv)
 path=NativeVM.write({'build'=>root},kind+'.log',stdout+stderr);logs[path]=sha.call(path)
 abort "#{kind} link failed: #{path}" unless status.success?
end
check_inputs.call
record={'format'=>'next31-color-server-link-v1','source_profile'=>pin,
 'compile_provenance'=>{'path'=>compile_path,'sha256'=>sha.call(compile_path)},
 'link_plan'=>{'path'=>plan_path,'sha256'=>sha.call(plan_path)},
 'producer'=>{'path'=>File.realpath(__FILE__),'sha256'=>sha.call(__FILE__)},
 'inputs'=>inputs,'logs'=>logs,'server'=>{'path'=>output,'sha256'=>sha.call(output)}}
NativeVM.write({'build'=>root},File.basename(receipt),JSON.pretty_generate(record)+"\n")
puts "Bound calibrated-color server/profile link receipt: #{receipt}"
