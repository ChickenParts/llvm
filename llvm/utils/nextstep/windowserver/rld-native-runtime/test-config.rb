#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
source, parent, cmake, sdk, toolchain, compiler = ARGV
abort 'missing arguments' unless compiler
Dir.mktmpdir('rld-native-config-', File.dirname(parent)) do |dir|
  inputs = File.join(dir, 'inputs'); FileUtils.mkdir_p(inputs)
  startup = File.join(inputs, 'startup.o'); archive = File.join(inputs, 'lib.a'); receipt = File.join(inputs, 'receipt.json')
  [startup, archive, receipt].each { |p| File.write(p, File.basename(p)) }
  sha = ->(p) { Digest::SHA256.file(p).hexdigest }
  plan = {'format'=>'next-original-rld-native-runtime-v1', 'startup'=>startup, 'archives'=>[archive], 'inputs'=>[startup, archive].to_h { |p| [p,sha.call(p)] }, 'receipts'=>{receipt=>sha.call(receipt)}, 'linker_sha256'=>sha.call(File.join(toolchain, 'bin/ld64.lld'))}
  path=File.join(inputs,'plan.json'); File.write(path,JSON.generate(plan))
  build=File.join(dir,'build')
  args=[cmake,'-G','Ninja','-S',source,'-B',build,"-DNEXT_SYSROOT=#{sdk}","-DNEXT_TOOLCHAIN=#{toolchain}","-DNEXT_CLANG=#{compiler}","-DNEXT_NATIVE_RLD_LINK_PLAN=#{path}"]
  _, err, st=Open3.capture3(*args); abort "valid plan configure rejected: #{err}" unless st.success?
  result=File.join(build,'rld-native-runtime/rld-native.json'); File.write(result,'stale')
  plan['linker_sha256']='0'*64; File.write(path,JSON.generate(plan))
  _, _, st=Open3.capture3(*args); abort 'invalid plan configured' if st.success?
  abort 'stale receipt survives invalid reconfiguration' if File.exist?(result)
  plan["linker_sha256"] = sha.call(File.join(toolchain, "bin/ld64.lld")); File.write(path, JSON.generate(plan))
  _, err, st=Open3.capture3(*args); abort "restored plan configure rejected: #{err}" unless st.success?
  File.write(result, "stale"); File.unlink(path)
  _, _, st=Open3.capture3(*args); abort "missing plan configured" if st.success?
  abort "stale receipt survives missing plan" if File.exist?(result)
  File.write(path, JSON.generate(plan))
  sentinel = File.join(dir, "sentinel"); File.write(sentinel, "unchanged")
  executable = File.join(build, "rld-native-runtime/rld-native"); File.symlink(sentinel, executable)
  _, _, st=Open3.capture3(*args)
  abort "output symlink accepted" if st.success? || File.read(sentinel) != "unchanged"

end
puts 'native RLD plan reconfiguration invalidates stale receipt'
