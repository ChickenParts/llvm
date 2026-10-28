#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
checker, manifest, source, kernel, build, compiler, mc, ar, nm = ARGV
abort 'missing args' unless nm
dir=File.join(build,'libc-rld-runtime-providers'); receipt=File.join(dir,'receipt.json')
args=[RbConfig.ruby,checker,'--manifest',manifest,'--source-root',source,'--kernel-root',kernel,'--build-root',build,'--compiler',compiler,'--mc',mc,'--ar',ar,'--nm',nm,'--receipt',receipt]
_,err,st=Open3.capture3(*args); abort "valid archive rejected: #{err}" unless st.success?
qualification=JSON.parse(File.read(receipt)).fetch("qualification")
[checker,manifest,File.join(File.dirname(checker),"validate-provider-outputs.rb"),RbConfig.ruby].each { |p| abort "missing qualification identity: #{p}" unless qualification.key?(File.realpath(p)) }
sidecar=File.join(dir,'setjmp.o.provenance.json'); original=File.binread(sidecar)
begin
  {'argv mismatch'=>->(r){r['commands'][0].insert(1,'-DPROF')}, 'producer mismatch'=>->(r){r['tools'][r['tools'].keys.first]='0'*64}, 'dependency mismatch'=>->(r){r['inputs'][r['inputs'].keys.first]='0'*64}, 'object mismatch'=>->(r){r['object_sha256']='0'*64}, 'preprocessed mismatch'=>->(r){r['preprocessed_sha256']='0'*64}}.each do |expected, mutate|
    record=JSON.parse(original); mutate.call(record); File.write(sidecar,JSON.pretty_generate(record)+"\n")
    _,err,st=Open3.capture3(*args)
    # Both object and preprocessed hashes share the same diagnostic.
    expected='object mismatch' if expected=='preprocessed mismatch'
    abort "#{expected} mutation accepted or wrong failure: #{err}" if st.success? || !err.include?(expected)
    abort 'stale receipt survived failed qualification' if File.exist?(receipt)
  end
ensure
  File.binwrite(sidecar,original)
end
archive=File.join(dir,'libnext-original-libc-rld-runtime-providers.a'); archive_original=File.binread(archive)
begin
  bytes=archive_original.dup; bytes.setbyte(-1,bytes.getbyte(-1)^1); File.binwrite(archive,bytes)
  _,_,st=Open3.capture3(*args); abort 'modified archive accepted' if st.success?
ensure
  File.binwrite(archive,archive_original)
end
_,err,st=Open3.capture3(*args); abort "restored archive rejected: #{err}" unless st.success?
puts 'RLD runtime argv, producer, dependency, object and archive mutations rejected'
