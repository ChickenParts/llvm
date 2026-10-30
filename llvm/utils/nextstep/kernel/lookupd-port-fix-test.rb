#!/usr/bin/env ruby
require 'digest'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

source = ARGV.fetch(0) do
  abort 'usage: lookupd-port-fix-test.rb ORIGINAL_SYSCALL_SW'
end
abort 'usage: lookupd-port-fix-test.rb ORIGINAL_SYSCALL_SW' unless ARGV.one?

def check(condition, message)
  raise message unless condition
end

helper = File.join(__dir__, 'lookupd-port-fix.rb')
original = File.binread(source)
original_digest = Digest::SHA256.hexdigest(original)
check(original_digest == 'd9057acb481a661aafc54e0a74848b53a6de2acd1ff5ca8c9343f1a0babf8e2e',
      'test input is not the pinned mk-108.1 syscall_sw.c')

Dir.mktmpdir('next-lookupd-port-fix-') do |root|
  output = File.join(root, 'syscall_sw.c')
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper, source, output)
  check(status.success?, "transformer failed: #{stdout}#{stderr}")
  check(Digest::SHA256.hexdigest(File.binread(source)) == original_digest,
        'transformer changed the archived input')

  corrected = File.binread(output)
  check(corrected.scan('port_reference(port);').one?,
        'generated source must retain only the query-copyout reference')
  check(corrected.scan("\tkern_port_t port;").one? &&
        corrected.scan("\tregister kern_port_t port;").empty?,
        'generated source must allow object_copyin to take the port address')
  check(corrected.scan("port_name_t\n_lookupd_port(name)").one?,
        'generated source does not contain exactly one lookupd trap')
  check(corrected.scan("FN(_lookupd_port, 1),\t\t\t/* 35 */").one?,
        'generated source does not contain exactly one trap-35 entry')
  check(corrected.scan("FN(kern_invalid, 0),\t\t\t/* 35 */").empty?,
        'generated source retained the invalid trap-35 entry')

  receipt = JSON.parse(File.read(output + '.receipt.json'))
  check(receipt.fetch('issue') == 'https://github.com/ChickenParts/llvm/issues/275',
        'receipt has the wrong issue')
  check(receipt.dig('original', 'sha256') == original_digest,
        'receipt has the wrong original digest')
  check(receipt.dig('corrected', 'sha256') == Digest::SHA256.hexdigest(corrected),
        'receipt has the wrong corrected digest')

  changed = File.join(root, 'changed.c')
  File.binwrite(changed, original + "\n")
  _bad_stdout, bad_stderr, bad_status =
    Open3.capture3(RbConfig.ruby, helper, changed, File.join(root, 'bad-output.c'))
  check(!bad_status.success? && bad_stderr.include?('unexpected original syscall_sw.c'),
        'transformer accepted a changed input')

  %i[symlink link].each do |link_type|
    archive_copy = File.join(root, "archive-#{link_type}.c")
    File.binwrite(archive_copy, original)
    alias_output = File.join(root, "alias-#{link_type}.c")
    File.public_send(link_type, archive_copy, alias_output + '.receipt.json')
    _alias_stdout, _alias_stderr, alias_status =
      Open3.capture3(RbConfig.ruby, helper, archive_copy, alias_output)
    check(!alias_status.success?, "transformer accepted a #{link_type} receipt alias")
    check(Digest::SHA256.hexdigest(File.binread(archive_copy)) == original_digest,
          "transformer changed the #{link_type} archive copy")
  end

  alias_failures = []
  %i[symlink link].each do |link_type|
    alias_output = File.join(root, "mutual-#{link_type}.c")
    sentinel = 'existing output must remain unchanged'
    File.binwrite(alias_output, sentinel) if link_type == :link
    File.public_send(link_type, alias_output, alias_output + '.receipt.json')
    _alias_stdout, _alias_stderr, alias_status =
      Open3.capture3(RbConfig.ruby, helper, source, alias_output)
    unchanged = link_type == :link ? File.binread(alias_output) == sentinel : !File.exist?(alias_output)
    alias_failures << link_type unless !alias_status.success? && unchanged
  end
  check(alias_failures.empty?, "transformer accepted or corrupted mutual aliases: #{alias_failures.join(', ')}")
end

puts 'lookupd-port source repair checks passed'
