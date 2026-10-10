#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check pinned MIG/RPCGEN outputs and their host-tool provenance receipts.
require 'digest'
require 'json'
require 'optparse'
require 'pathname'

def fail(message)
  abort message
end

options = {}
OptionParser.new do |parser|
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--input-manifest FILE') { |value| options[:input_manifest] = value }
end.parse!
fail 'missing generated-source test options' unless
  %i[output_dir manifest input_manifest].all? { |key| options.key?(key) }
fail 'all generated-source test paths must be absolute' unless
  options.values.all? { |path| Pathname.new(path).absolute? }
fail 'unexpected arguments' unless ARGV.empty?
options.each do |key, path|
  expected = key == :output_dir ? File.directory?(path) : File.file?(path)
  fail "missing #{key}: #{path}" unless expected
end

root = File.realpath(options.fetch(:output_dir))
expected_outputs = {}
File.readlines(options.fetch(:manifest), chomp: true).each do |line|
  next if line.empty? || line.start_with?('#')
  relative, expected = line.split('|', 2)
  fail "invalid generated C/H output hash entry: #{line.inspect}" unless
    relative && expected&.match?(/\A[0-9a-f]{64}\z/) &&
    !relative.start_with?('/') && !relative.split('/').include?('..')
  fail "duplicate generated output hash: #{relative}" if expected_outputs.key?(relative)
  expected_outputs[relative] = expected
end
fail 'generated C/H output hash manifest is empty' if expected_outputs.empty?

expected_outputs.each do |relative, expected|
  path = File.join(root, relative)
  fail "missing generated original source: #{relative}" unless File.file?(path) && !File.symlink?(path)
  actual = Digest::SHA256.file(path).hexdigest
  fail "generated original source hash changed: #{relative}: #{actual}" unless actual == expected
end
actual_outputs = Dir.glob(File.join(root, 'generated/{netinfo,mach-include,mach,target-include}/**/*'))
                    .select { |path| File.file?(path) && !File.symlink?(path) && path.match?(/\.(c|h)\z/) }
                    .map { |path| path.delete_prefix(root + File::SEPARATOR) }.sort
unless actual_outputs == expected_outputs.keys.sort
  fail "generated C/H inventory changed (missing=#{(expected_outputs.keys - actual_outputs).sort.join(',')} extra=#{(actual_outputs - expected_outputs.keys).join(',')})"
end

receipt_path = File.join(root, 'generated/receipt.json')
fail "missing host generator receipt: #{receipt_path}" unless File.file?(receipt_path)
receipt = JSON.parse(File.binread(receipt_path))
fail 'wrong generated-source receipt schema' unless receipt.fetch('schema') == 1
input_sha = Digest::SHA256.file(options.fetch(:input_manifest)).hexdigest
fail 'generated-source receipt does not pin the checked input manifest' unless
  receipt.fetch('input_manifest_sha256') == input_sha
inputs = receipt.fetch('original_inputs')
%w[source mach sdk].each do |kind|
  fail "generated-source receipt has no #{kind} inputs" unless inputs.any? { |input| input.fetch('root') == kind }
end
inputs.each do |input|
  fail "invalid generated-source input hash: #{input.inspect}" unless
    input.fetch('sha256').match?(/\A[0-9a-f]{64}\z/)
end

%w[host_cc host_cpp].each do |key|
  tool = receipt.fetch(key)
  fail "host #{key} version or hash is missing" if tool.fetch('version').empty? ||
    !tool.fetch('sha256').match?(/\A[0-9a-f]{64}\z/)
end
%w[rpcgen migcom].each do |key|
  tool = receipt.fetch(key)
  path = tool.fetch('path')
  fail "host #{key} binary is missing: #{path}" unless File.file?(path) && File.executable?(path)
  fail "host #{key} binary hash differs from its receipt" unless
    Digest::SHA256.file(path).hexdigest == tool.fetch('sha256')
  fail "host #{key} command was not recorded" unless tool.fetch('command').is_a?(Array)
end
mig = receipt.fetch('migcom')
%w[source_hashes adapter_hashes host_include_hashes].each do |field|
  fail "MIG receipt lacks #{field}" unless mig.fetch(field).is_a?(Hash) && !mig.fetch(field).empty?
end
host_root = File.dirname(mig.fetch('path'))
mig.fetch('adapter_hashes').each do |relative, expected|
  path = File.join(host_root, 'mig-src', relative)
  fail "missing staged MIG adapter input: #{relative}" unless File.file?(path)
  fail "staged MIG adapter input hash changed: #{relative}" unless
    Digest::SHA256.file(path).hexdigest == expected
end
mig.fetch('host_include_hashes').each do |relative, expected|
  path = File.join(host_root, 'mig-src/host-include', relative)
  fail "missing staged MIG host include: #{relative}" unless File.file?(path)
  fail "staged MIG host include hash changed: #{relative}" unless
    Digest::SHA256.file(path).hexdigest == expected
end

generated = receipt.fetch('generated')
fail "unexpected number of pinned generation recipes: #{generated.length}" unless generated.length == 43
generated.each do |recipe, record|
  relative = record.fetch('path')
  fail "generated recipe path is not output-relative: #{recipe}" if relative.start_with?('/')
  path = File.join(root, relative)
  fail "missing generated receipt output: #{recipe}: #{relative}" unless File.file?(path)
  actual = Digest::SHA256.file(path).hexdigest
  fail "generated receipt output hash mismatch: #{recipe}" unless actual == record.fetch('sha256')
end

client = File.read(File.join(root, 'generated/netinfo/ni_prot_clnt.c'))
fail 'original NetInfo client static initialization adapter changed' unless
  client.scan(/static [A-Za-z0-9_]+ res = \{ 0 \};/).length == 29
xdr = File.read(File.join(root, 'generated/netinfo/ni_prot_xdr.c'))
fail 'RPCGEN output does not use the relative ni_prot.h include' unless
  xdr.include?("#include \"ni_prot.h\"") && !xdr.include?('/home/')
fail 'original libc/mach KERNHDR outputs changed' unless
  File.binread(File.join(root, 'generated/mach/exc.h')) == "#import <kern/exc.h>\n" &&
  File.binread(File.join(root, 'generated/mach/mach_host.h')) == "#import <kern/mach_host.h>\n"
syslog = File.read(File.join(root, 'generated/target-include/sys/syslog.h'))
fail 'staged SDK syslog declaration does not match archived NetInfo API' unless
  syslog.include?('extern void syslog(int priority, char *message, ...);') &&
  !syslog.include?('extern void syslog(int priority, const char *message, ...);')
rpc_types = File.read(File.join(root, 'generated/target-include/rpc/types.h'))
fail 'staged NeXTMach RPC malloc declaration conflicts with original libc stdlib.h' unless
  rpc_types.include?("#include <stddef.h>\nextern void *malloc(size_t);") &&
  !rpc_types.include?('extern char *malloc();')
pwd = File.read(File.join(root, 'generated/target-include/pwd.h'))
fail 'staged original pwd.h declaration does not match archived getpwnam implementation' unless
  pwd.include?('struct passwd *getpwnam(char *name);') &&
  !pwd.include?('struct passwd *getpwnam(const char *name);')
mach_exception = File.read(File.join(root, 'generated/target-include/mach_exception.h'))
fail 'staged mach_exception.h return declarations do not match archived definitions' unless
  mach_exception.match?(/^const char \*mach_exception_string\(/) &&
  mach_exception.match?(/^const char \*mach_NeXT_exception_string\(/) &&
  !mach_exception.match?(/^char[ \t]+\*mach_(?:NeXT_)?exception_string\(/)
subtypes = File.read(File.join(root, 'generated/target-include/nextstep/mach_subtype_compat.h'))
fail 'staged Mach subtype names changed from the pinned NeXTMach header' unless
  subtypes.include?('#define CPU_SUBTYPE_AT386 1') &&
  subtypes.include?('#define CPU_SUBTYPE_EXL 2')

puts "Verified #{expected_outputs.length} pinned original libc MIG/RPCGEN files and complete host-tool provenance"
