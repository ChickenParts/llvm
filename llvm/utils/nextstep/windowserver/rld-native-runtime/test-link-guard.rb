#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'tmpdir'
helper, build, sdk, linker, nm, readobj = ARGV
abort 'missing arguments' unless readobj
caller = File.join(build, 'rld-native-runtime/rld-native.o')
mod = File.join(build, 'rld-native-runtime/rld-module-reloc.o')
Dir.mktmpdir('rld-native-guard-', File.dirname(build)) do |dir|
  startup = File.join(dir, 'startup.o'); archive = File.join(dir, 'lib.a'); receipt = File.join(dir, 'receipt.json')
  [startup, archive, receipt].each { |p| File.write(p, File.basename(p)) }
  hash = ->(p) { Digest::SHA256.file(p).hexdigest }
  plan = {'format'=>'next-original-rld-native-runtime-v1', 'startup'=>startup, 'archives'=>[archive], 'inputs'=>[startup,archive].to_h { |p| [p,hash.call(p)] }, 'receipts'=>{receipt=>hash.call(receipt)}, 'linker_sha256'=>hash.call(linker)}
  path = File.join(dir, 'plan.json'); File.write(path, JSON.generate(plan))
  output = File.join(build, 'rld-native-runtime/guard-test')
  sidecar = caller+'.json'; original = File.binread(sidecar)
  begin
    altered = JSON.parse(original); altered.fetch('argv').insert(1, '-fgnu-zero-ifdef')
    File.write(sidecar, JSON.generate(altered))
    File.write(output, 'stale'); File.write(output+'.json', 'stale')
    _, err, st = Open3.capture3(RbConfig.ruby, helper, '--link', build, output, path, sdk, linker, nm, readobj, caller, mod)
    abort "forged compiler argv accepted or wrong failure: #{err}" if st.success? || !err.include?('compile argv mismatch')
    abort 'stale link outputs remain' if File.exist?(output) || File.exist?(output+'.json')
  ensure
    File.binwrite(sidecar, original)
    File.unlink(output) if File.file?(output)
    File.unlink(output+'.json') if File.file?(output+'.json')
  end
end
puts 'native RLD forged compile argv and stale output checks passed'
