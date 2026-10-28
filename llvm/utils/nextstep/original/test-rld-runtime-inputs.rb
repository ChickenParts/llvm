#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
require 'fileutils'
require 'open3'
require 'tmpdir'
checker, manifest, source, kernel = ARGV
abort 'missing inputs' unless kernel
args = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel]
_, err, st = Open3.capture3(*args)
abort "original inputs rejected: #{err}" unless st.success?
Dir.mktmpdir('rld-runtime-inputs-') do |tmp|
  path = File.join(tmp, 'manifest.json'); m = JSON.parse(File.read(manifest))
  m.fetch('inputs').first['sha256'] = '0'*64
  File.write(path, JSON.generate(m)); bad = args.dup; bad[3] = path
  _, _, st = Open3.capture3(*bad); abort 'modified input pin accepted' if st.success?
  m = JSON.parse(File.read(manifest)); copy = File.join(tmp,"source")
  m.fetch("inputs").select { |i| i.fetch("root") == "source" }.each do |i|
    target = File.join(copy,i.fetch("path")); FileUtils.mkdir_p(File.dirname(target)); FileUtils.cp(File.join(source,i.fetch("path")),target)
  end
  recipe=File.join(copy,"libc-34.1/libc/next/gen/Makefile"); bytes=File.binread(recipe); changed=bytes.sub("rindex.s setjmp.s", "rindex.s removed.s")
  abort "recipe fixture did not change" if bytes == changed
  File.binwrite(recipe,changed)
  m.fetch("inputs").find { |i| i["root"] == "source" && i["path"] == "libc-34.1/libc/next/gen/Makefile" }["sha256"] = Digest::SHA256.hexdigest(changed)
  File.write(path,JSON.generate(m)); bad[bad.index(source)] = copy
  _,err,st=Open3.capture3(*bad); abort "repinned missing recipe member accepted: #{err}" if st.success? || !err.include?("missing source or recipe")
  bad[bad.index(copy)] = source
  m = JSON.parse(File.read(manifest)); m.fetch('definitions').fetch('setjmp').first[0] = 'A'
  File.write(path, JSON.generate(m)); _, _, st = Open3.capture3(*bad); abort 'modified symbol kind accepted' if st.success?
end
puts 'RLD runtime source and kind mutations rejected'
