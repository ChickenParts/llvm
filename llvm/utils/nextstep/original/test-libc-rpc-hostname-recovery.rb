#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run outside Ninja, against a disposable configured build directory.
require 'open3'
require 'rbconfig'

abort 'expected configured build directory' unless ARGV.size == 1
root = File.realpath(ARGV.fetch(0))
output = File.join(root, 'libc-rpc-hostname')
evidence = File.join(output, 'gethostname.o.json')
receipt = File.join(output, 'receipt.json')
validator = File.join(__dir__, 'validate-provider-outputs.rb')
abort 'output validation failed' unless system(RbConfig.ruby, validator,
  '--root', root, '--directory', output, '--path', evidence, '--path', receipt)
abort 'build the hostname target before this recovery test' unless File.file?(evidence) && File.file?(receipt)
File.unlink(evidence)
out, err, status = Open3.capture3('ninja', '-C', root, 'nextstep-original-libc-rpc-hostname')
abort "missing evidence recovery failed: #{out}#{err}" unless status.success? &&
  File.file?(evidence) && File.file?(receipt) && out.include?('Generating libc-rpc-hostname/gethostname.o')
puts 'Verified Ninja regenerates missing hostname object evidence and receipt'
