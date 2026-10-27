#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Archive one group and retain evidence from the actual producing invocation.
require 'json'; require 'digest'; require 'open3'; require 'rbconfig'
abort 'expected ar, archive, sidecar, and members' if ARGV.size < 4
ar,archive,sidecar,*members=ARGV
hash=->(path){Digest::SHA256.file(path).hexdigest}
tool=File.realpath(ar); ruby=File.realpath(RbConfig.ruby); wrapper=File.realpath(__FILE__)
[archive,sidecar].each do |path|
  begin
    st=File.lstat(path); abort "unsafe archive output #{path}" unless st.file? && !st.symlink? && st.nlink==1
  rescue Errno::ENOENT
  end
end
inputs=members.map{|path| {'path'=>path,'sha256'=>hash.call(path)}}
tool_hash=hash.call(tool);ruby_hash=hash.call(ruby);wrapper_hash=hash.call(wrapper)
File.unlink(archive) if File.exist?(archive)
File.unlink(sidecar) if File.exist?(sidecar)
argv=[tool,'crsD',archive,*members]
out,err,status=Open3.capture3(*argv);$stdout.write(out);$stderr.write(err);abort 'archive command failed' unless status.success?
abort 'archive tool changed during archive' unless hash.call(tool)==tool_hash && hash.call(ruby)==ruby_hash && hash.call(wrapper)==wrapper_hash
abort 'archive input changed during archive' unless inputs.all?{|entry|hash.call(entry.fetch('path'))==entry.fetch('sha256')}
File.write(sidecar,JSON.pretty_generate({'archive'=>archive,'archive_sha256'=>hash.call(archive),'tool'=>tool,'tool_sha256'=>tool_hash,'ruby'=>ruby,'ruby_sha256'=>ruby_hash,'wrapper'=>wrapper,'wrapper_sha256'=>wrapper_hash,'argv'=>argv,'members'=>inputs})+"\n")
