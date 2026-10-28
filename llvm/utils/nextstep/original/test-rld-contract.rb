#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
require 'fileutils'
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
  copied_source = File.join(dir, "source")
  m.fetch("inputs").select { |i| i.fetch("root") == "source" }.each do |input|
    path = input.fetch("path")
    target = File.join(copied_source, path)
    FileUtils.mkdir_p(File.dirname(target))
    FileUtils.cp(File.join(source, path), target)
  end
  recipe_args = args.dup; recipe_args[recipe_args.index(source)] = copied_source
  _, err, st = Open3.capture3(*recipe_args)
  abort "copied original inputs rejected: #{err}" unless st.success?
  recipe = File.join(copied_source, "cc-31.1/ld/Makefile")
  bytes = File.binread(recipe)
  changed = bytes.sub("CFILES = ld.c pass1.c", "CFILES = pass1.c ld.c")
  abort "recipe fixture did not change" if changed == bytes
  File.binwrite(recipe, changed)
  altered = Marshal.load(Marshal.dump(m))
  entry = altered.fetch("inputs").find { |i| i["root"] == "source" && i["path"] == "cc-31.1/ld/Makefile" }
  entry["sha256"] = Digest::SHA256.hexdigest(changed)
  File.write(broken, JSON.generate(altered))
  recipe_args[3] = broken
  _, err, st = Open3.capture3(*recipe_args)
  abort "repinned reordered recipe accepted or wrong failure: #{err}" if st.success? || !err.include?("recipe member order mismatch")
  altered = Marshal.load(Marshal.dump(m))
  altered.fetch("inputs").reject! { |i| i["path"] == "cc-31.1/ld/ld.c" }
  File.write(broken, JSON.generate(altered))
  _, _, st = Open3.capture3(*changed_args)
  abort "missing source pin accepted" if st.success?
end
puts 'RLD input contract verified'
