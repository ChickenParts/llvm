#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
require 'tmpdir'
checker, manifest, source, kernel, sdk, version_root, version_sha, acceptance, acceptance_sha, build, compiler, ar, nm, profile = ARGV
abort 'missing arguments' unless profile
base = [RbConfig.ruby, checker, '--manifest', manifest, '--source-root', source, '--kernel-root', kernel, '--sdk-root', sdk, '--version-root', version_root, '--version-sha256', version_sha, '--version-acceptance', acceptance, '--version-acceptance-sha256', acceptance_sha, '--build-root', build, '--compiler', compiler, '--ar', ar, '--nm', nm, '--receipt', File.join(build, 'rld-providers/receipt.json'), '--profile', profile]
_, err, status = Open3.capture3(*base)
abort "valid archive rejected: #{err}" unless status.success?
%w[--version-sha256 --version-acceptance-sha256].each do |option|
  altered = base.dup; altered[altered.index(option) + 1] = "0" * 64
  _, _, st = Open3.capture3(*altered)
  abort "changed #{option} accepted" if st.success?
  abort "stale receipt survived changed #{option}" if File.exist?(base[base.index("--receipt") + 1])
end
sidecar = File.join(build, 'rld-providers/ld.o.provenance.json')
original = File.binread(sidecar)
begin
  {'compiler mismatch'=>->(r){r['compiler']['sha256']='0'*64}, 'argv mismatch'=>->(r){r['argv'].insert(1, '-fgnu-zero-ifdef')}, 'producer mismatch'=>->(r){r['helpers'][r['helpers'].keys.first]='0'*64}, 'input mismatch'=>->(r){r['inputs'][r['inputs'].keys.first]='0'*64}, 'object mismatch'=>->(r){r['object_sha256']='0'*64}}.each do |expected, mutate|
    record=JSON.parse(original); mutate.call(record); File.write(sidecar,JSON.pretty_generate(record)+"\n")
    _, err, st=Open3.capture3(*base)
    abort "#{expected} mutation accepted or wrong failure: #{err}" if st.success? || !err.include?(expected)
    abort 'stale receipt survived failed qualification' if File.exist?(base[base.index('--receipt')+1])
  end
ensure
  File.binwrite(sidecar, original)
end
depfile = File.join(build, "rld-providers/ld.o.d")
depbytes = File.binread(depfile)
begin
  File.unlink(depfile)
  _, _, st=Open3.capture3(*base)
  abort "missing dependency file accepted" if st.success?
ensure
  File.binwrite(depfile, depbytes)
end
archive = File.join(build, "rld-providers/libnext-original-rld-providers.a")
archivebytes = File.binread(archive)
begin
  mutated = archivebytes.dup; mutated.setbyte(-1, mutated.getbyte(-1) ^ 1); File.binwrite(archive, mutated)
  _, _, st=Open3.capture3(*base)
  abort "changed archive accepted" if st.success?
ensure
  File.binwrite(archive, archivebytes)
end
version_object = File.join(build, "rld-providers/ld_vers.o")
version_sidecar = version_object + ".provenance.json"
objectbytes = File.binread(version_object); recordbytes = File.binread(version_sidecar)
begin
  mutated = objectbytes.sub("PROGRAM:ld", "PROGRAM:xx")
  abort "stamp was not found" if mutated == objectbytes
  File.binwrite(version_object, mutated)
  require "digest"
  record = JSON.parse(recordbytes); record["object_sha256"] = Digest::SHA256.hexdigest(mutated)
  File.write(version_sidecar, JSON.pretty_generate(record) + "\n")
  _, err, st=Open3.capture3(*base)
  abort "changed version stamp accepted: #{err}" if st.success? || !err.include?("version stamp mismatch")
ensure
  File.binwrite(version_object, objectbytes); File.binwrite(version_sidecar, recordbytes)
end
m=JSON.parse(File.read(manifest)); entry=m.fetch('definitions').fetch('ld').first; entry[0]=entry[0]=='T' ? 'D' : 'T'
Dir.mktmpdir('rld-tests-') do |dir|
  path=File.join(dir,'manifest.json'); File.write(path,JSON.generate(m)); args=base.dup; args[args.index(manifest)]=path
  _, err, st=Open3.capture3(*args)
  abort "changed definition kind accepted: #{err}" if st.success? || !err.include?('definitions mismatch')
  header_record = JSON.parse(original).fetch("inputs").keys.find { |p| p.end_with?(".h") }
  abort "ld member lacks header dependencies" unless header_record
  header_manifest = JSON.parse(File.read(manifest))
  roots = {"source"=>source, "kernel"=>kernel, "sdk"=>sdk}
  removed = header_manifest.fetch("inputs").reject! { |i| File.join(roots.fetch(i.fetch("root")), i.fetch("path")) == header_record }
  abort "header pin not found" unless removed
  File.write(path, JSON.generate(header_manifest)); args = base.dup; args[args.index(manifest)] = path
  _, err, st = Open3.capture3(*args)
  abort "missing header pin accepted: #{err}" if st.success? || !err.include?("untracked dependency")
  records=JSON.parse(File.read(File.join(build,'rld-providers/symbols.o.provenance.json')))
  argv=records.fetch('argv').dup
  abort 'missing scoped option' unless argv.count('-fgnu-zero-ifdef')==1
  argv.insert(1,'-Werror=extra-tokens'); argv[argv.index('-MF')+1]=File.join(dir,'symbols.d'); argv[argv.index('-o')+1]=File.join(dir,'symbols.o')
  _, err, st=Open3.capture3(*argv)
  abort "warning escalation failed: #{err}" if st.success? || !err.include?('-Werror,-Wextra-tokens')
end
_, err, status=Open3.capture3(*base)
abort "qualification after restoration failed: #{err}" unless status.success?
puts 'RLD provenance, scoped flag, definition kind, warning escalation and receipt invalidation verified'
