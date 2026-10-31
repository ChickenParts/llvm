#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'fileutils'
def reject_symlink_components(path)
  cursor = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    cursor = File.join(cursor, part)
    abort "refusing symlink: #{cursor}" if File.symlink?(cursor)
  end
end
output, pswrap, appkit, runner = ARGV
abort 'expected output, pswrap, AppKit source, and guest runner' unless ARGV.size == 4
[output, output + '.provenance.json', output + '.provenance.json.sha256'].each do |path|
  reject_symlink_components(path)
  abort "unsafe package entry: #{path}" if File.exist?(path) && !File.file?(path)
end
expected = {
  'publicWraps.psw' => '6b30b147b13d874c5e70ce791a258b22bed3b566b7b5faa257163ee892452c0c',
  'textWraps.psw' => 'd61393cc19a1dec019b7ff15b9477827f9fe5253e2347b4682483f83da1fc5d5',
  'graphicOps.pswm' => '8f3d3e7d8eb7f2474e386fd0069cf94475442441156355422c5c5eb00d746474',
  'privateWraps.pswm' => 'c3b4226c58910958a8ef197d97cac7917f5244272ebbf8eb3ce8622587995dc3',
  'image.pswm' => '559a9c0194f2f94ba5381a3a80270e43a5584628187098267e727cb42b5948ad',
  'imageWraps.pswm' => '06a2463c22df5fd24e287b408f14324093f9ce7736635c5a3a742f3d8a131784',
  'packagesWraps.pswm' => '781c7f9dbe50ad43ae23cbdaf4d50369090fe973c2fc3b78c935d3b0832b5fc2',
  'wsMemoryWraps.pswm' => 'a48c1a8ddd9ea132f24b5cad3c560adc86378e38f21283d084bbb9e89311dd3f'
}
hash = ->(p) { Digest::SHA256.file(p).hexdigest }
expected.each { |name, h| abort "AppKit wrap input changed: #{name}" unless hash.call(File.join(appkit, name)) == h }
abort 'pswrap receipt invalid' unless system('ruby', File.join(__dir__, 'check-appkit-receipts.rb'), '--check', pswrap)
inputs = [pswrap, runner, *expected.keys.map { |name| File.join(appkit, name) }].map { |p| File.realpath(p) }.to_h { |p| [p, hash.call(p)] }
stage = File.join(File.dirname(output), 'pswrap-guest-payload')
reject_symlink_components(stage)
payload = File.join(stage, 'payload')
reject_symlink_components(payload)
FileUtils.mkdir_p(payload)
abort 'unexpected guest payload entries' unless (Dir.children(payload) - expected.keys - %w[pswrap run.sh]).empty?
(expected.keys + %w[pswrap run.sh]).each do |name|
  path = File.join(payload, name)
  abort "unsafe payload entry: #{path}" if File.symlink?(path) || (File.exist?(path) && !File.file?(path))
end
expected.each_key { |name| FileUtils.cp(File.join(appkit, name), File.join(stage, 'payload', name)) }
FileUtils.cp(pswrap, File.join(stage, 'payload/pswrap'), preserve: true)
FileUtils.cp(runner, File.join(stage, 'payload/run.sh'))
abort 'tar failed' unless system('tar', '-cf', output, '-C', stage, 'payload')
abort 'input changed while packaging' unless inputs.all? { |p, h| hash.call(p) == h }
File.write(output + '.provenance.json', JSON.pretty_generate('inputs' => inputs, 'output_sha256' => hash.call(output)) + "\n")
abort 'package receipt failed' unless system('ruby', File.join(__dir__, 'check-appkit-receipts.rb'), '--seal', output)
