#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
manifest, checker, source, kernel, sdk = ARGV
abort 'missing contract arguments' unless sdk
expected = %w[ld pass1 objects sections cstring_literals symbols fvmlibs layout specs pass2 generic_reloc rld sets ld_vers 4byte_literals 8byte_literals literal_pointers]
m = JSON.parse(File.read(manifest))
abort 'wrong original member order' unless m.fetch('names') == expected
args = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sdk-root', sdk]
_, err, status = Open3.capture3(*args)
abort "valid inputs rejected: #{err}" unless status.success?
require 'tmpdir'
Dir.mktmpdir do |dir|
  broken = File.join(dir, 'manifest.json')
  altered = Marshal.load(Marshal.dump(m))
  altered.fetch('inputs').first['sha256'] = '0' * 64
  File.write(broken, JSON.generate(altered))
  changed_args = args.dup; changed_args[3] = broken
  _, _, st = Open3.capture3(*changed_args)
  abort 'changed source pin accepted' if st.success?
  altered = Marshal.load(Marshal.dump(m))
  altered.fetch("names")[0], altered.fetch("names")[1] = altered.fetch("names")[1], altered.fetch("names")[0]
  File.write(broken, JSON.generate(altered))
  _, _, st = Open3.capture3(*changed_args)
  abort "changed recipe order accepted" if st.success?
  altered = Marshal.load(Marshal.dump(m))
  altered.fetch("inputs").reject! { |i| i["path"] == "cc-31.1/ld/ld.c" }
  File.write(broken, JSON.generate(altered))
  _, _, st = Open3.capture3(*changed_args)
  abort "missing source pin accepted" if st.success?
end
puts 'RLD input contract verified'
