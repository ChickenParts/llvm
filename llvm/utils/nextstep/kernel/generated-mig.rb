#!/usr/bin/env ruby
# Qualify unchanged outputs from the original guest MIG, not a substitute SDK.
require 'json'
require 'digest'
source, generated, preprocessed, release_receipt, compiler = ARGV
abort 'usage: generated-mig.rb SOURCE GENERATED PREPROCESSED RELEASE_RECEIPT CLANG' unless compiler
source = File.realpath(source)
generated = File.realpath(generated)
receipt = JSON.parse(File.read(File.join(generated, 'receipt.json')))
abort 'wrong MIG receipt format' unless receipt.fetch('format') == 'next-original-mig-v1'
sha = ->(path) { Digest::SHA256.file(path).hexdigest }
abort 'MIG compiler changed; regenerate and qualify' unless sha.call(compiler) == receipt.fetch('compiler_sha256')
abort 'MIG configuration changed; regenerate and qualify' unless sha.call(release_receipt) == receipt.fetch('release_receipt_sha256')
required = %w[kern/Makefile kernserv/Makefile kern/mach.defs kern/std_types.defs kern/mach_types.defs kernserv/kern_server.defs kernserv/kern_server_reply.defs]
abort 'wrong MIG original input set' unless receipt.fetch('original_inputs').keys.sort == required.sort
receipt.fetch('original_inputs').each do |name, hash|
  abort "changed original MIG input: #{name}" unless sha.call(File.join(source, name)) == hash
end
abort 'wrong preprocessed MIG input set' unless receipt.fetch('preprocessed_inputs').keys.sort == %w[kern_server.i kern_server_reply.i mach.i]
receipt.fetch('preprocessed_inputs').each do |name, hash|
  abort "changed preprocessed MIG input: #{name}" unless sha.call(File.join(preprocessed, name)) == hash
end
tool = receipt.fetch('migcom')
abort 'changed original migcom' unless sha.call(tool.fetch('path')) == tool.fetch('sha256')
if tool.key?('source_receipt')
  abort 'changed MIG source receipt' unless sha.call(tool.fetch('source_receipt')) == tool.fetch('source_receipt_sha256')
end
abort 'MIG generation did not succeed' unless receipt.fetch('generation_exit_status') == [0, 0, 0]
outputs = receipt.fetch('outputs')
required_outputs = %w[kern/mach_interface.h kern/mach_server.c kern/mach_user_internal.h kern/port_allocate.c kernserv/kern_server_server.c kernserv/kern_server_reply_user.c]
abort 'missing required MIG outputs' unless (required_outputs - outputs.keys).empty?
outputs.each do |name, hash|
  abort 'unsafe generated MIG path' unless name.match?(%r{\A(?:kern|kernserv)/[A-Za-z0-9_]+\.(?:c|h)\z})
  path = File.join(generated, name)
  real = File.realpath(path)
  abort 'MIG output escapes generated root' unless real.start_with?(generated + '/')
  abort "changed generated MIG output: #{name}" unless sha.call(path) == hash
end
actual = Dir.glob(File.join(generated, '{kern,kernserv}', '*.{c,h}')).map { |f| f.delete_prefix(generated + '/') }.sort
abort 'generated MIG output set changed' unless actual == outputs.keys.sort
puts "Original MIG inputs, tool and #{outputs.size} unmodified outputs verified"
