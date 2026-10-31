#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
root = ARGV.fetch(0)
helper = File.join(__dir__, 'privexec-fix.rb')
paths = %w[sys/proc.h bsd/init_main.c bsd/kern_fork.c bsd/kern_prot.c bsd/init_sysent.c kern/ipc_tt.c vm/vm_unix.c]
Dir.mktmpdir('next-privexec-test-') do |dir|
  output = File.join(dir, 'out')
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper, root, output)
  raise "overlay failed: #{stdout}#{stderr}" unless status.success?
  receipt = JSON.parse(File.read(File.join(output, 'receipt.json')))
  paths.each do |path|
    before = File.binread(File.join(root, path))
    after = File.binread(File.join(output, path))
    raise "missing change #{path}" if before == after
    record = receipt.fetch('files').fetch(path)
    raise "bad receipt #{path}" unless record.fetch('original_sha256') == Digest::SHA256.hexdigest(before) && record.fetch('corrected_sha256') == Digest::SHA256.hexdigest(after)
  end
  _, _, verify_status = Open3.capture3(RbConfig.ruby, helper, root, output, '--verify')
  raise 'verification failed on intact output' unless verify_status.success?
  File.open(File.join(output, 'bsd/kern_prot.c'), 'ab') { |f| f.write("\n") }
  _, _, verify_status = Open3.capture3(RbConfig.ruby, helper, root, output, '--verify')
  raise 'accepted tampered generated output' if verify_status.success?
  bad = File.join(dir, 'bad'); FileUtils.mkdir_p(bad)
  paths.each do |path|
    dest = File.join(bad, path); FileUtils.mkdir_p(File.dirname(dest)); FileUtils.cp(File.join(root,path),dest)
  end
  File.open(File.join(bad,'bsd/kern_prot.c'),'ab'){|f|f.write("\n")}
  _, _, status = Open3.capture3(RbConfig.ruby, helper, bad, File.join(dir,'bad-out'))
  raise 'accepted altered archived source' if status.success?
FileUtils.cp(File.join(root, 'bsd/kern_prot.c'), File.join(bad, 'bsd/kern_prot.c'))
File.open(File.join(bad, 'vm/vm_unix.c'), 'ab') { |f| f.write("\n") }
_, _, status = Open3.capture3(RbConfig.ruby, helper, bad, File.join(dir, 'bad-vm-out'))
raise 'accepted altered archived lookup source' if status.success?
  _, _, status = Open3.capture3(RbConfig.ruby, helper, root, root)
  raise 'accepted archive as output' if status.success?
end
puts 'privexec overlay integrity checks passed'
