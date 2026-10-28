#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
helper = ARGV.fetch(0)
Dir.mktmpdir('rld-plan-test-') do |dir|
  sdk = File.join(dir, 'sdk'); FileUtils.mkdir_p(File.join(sdk, 'usr/lib'))
  linker = File.join(dir, 'linker'); startup = File.join(dir, 'startup.o'); archive = File.join(dir, 'lib.a'); receipt = File.join(dir, 'receipt.json')
  [linker, startup, archive, receipt].each { |p| File.write(p, File.basename(p)) }
  sha = ->(p) { Digest::SHA256.file(p).hexdigest }
  plan = {'format'=>'next-original-rld-native-runtime-v1', 'startup'=>startup, 'archives'=>[archive], 'inputs'=>[startup,archive].to_h { |p| [p,sha.call(p)] }, 'receipts'=>{receipt=>sha.call(receipt)}, 'linker_sha256'=>sha.call(linker)}
  path = File.join(dir, 'plan.json')
  check = lambda do |value, success, message|
    File.write(path, JSON.generate(value))
    _, err, status = Open3.capture3(RbConfig.ruby, helper, '--check-plan', path, sdk, linker)
    abort "#{message}: #{err}" unless status.success? == success
  end
  check.call(plan, true, 'valid plan rejected')
  annotated = Marshal.load(Marshal.dump(plan)); annotated["scope"] = "diagnostic"; annotated["experimental_standard_jump_sources"] = ["setjmp.s", "sigstack.s"]; annotated["no_aliases"] = true
  check.call(annotated, true, "valid annotated plan rejected")
  bad = Marshal.load(Marshal.dump(annotated)); bad["no_aliases"] = false; check.call(bad, false, "plan permitting aliases accepted")
  bad = Marshal.load(Marshal.dump(annotated)); bad["linker_options"] = ["-alias"]; check.call(bad, false, "unknown linker options accepted")
  bad = Marshal.load(Marshal.dump(plan)); bad['inputs'][archive] = '0'*64; check.call(bad, false, 'changed archive accepted')
  bad = Marshal.load(Marshal.dump(plan)); bad['inputs'].delete(archive); check.call(bad, false, 'unlisted archive accepted')
  bad = Marshal.load(Marshal.dump(plan)); bad['receipts'][receipt] = '0'*64; check.call(bad, false, 'changed receipt accepted')
  bad = Marshal.load(Marshal.dump(plan)); bad['linker_sha256'] = '0'*64; check.call(bad, false, 'changed linker accepted')
  bad = Marshal.load(Marshal.dump(plan)); bad['archives'] << archive; check.call(bad, false, 'duplicate archive accepted')
  sdk_archive = File.join(sdk, 'usr/lib/libsys_s.a'); File.write(sdk_archive, 'sdk')
  bad = Marshal.load(Marshal.dump(plan)); bad['archives'] = [sdk_archive]; bad['inputs'] = {startup=>sha.call(startup), sdk_archive=>sha.call(sdk_archive)}; check.call(bad, false, 'SDK archive accepted')
  copied = File.join(dir, "copied-sdk.a"); FileUtils.cp(sdk_archive, copied)
  bad = Marshal.load(Marshal.dump(plan)); bad["archives"] = [copied]; bad["inputs"] = {startup=>sha.call(startup), copied=>sha.call(copied)}; check.call(bad, false, "copied SDK archive accepted")
end
puts 'native RLD plan validation tests passed'
