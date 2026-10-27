#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'json'
require 'digest'
require 'open3'
require 'tmpdir'
require 'fileutils'
class GroupProviderInputsTest < Minitest::Test
  def test_rejects_changed_header_and_source
    checker, manifest, source, kernel, sdk, mach, netinfo = ARGV
    m = JSON.parse(File.read(manifest))
    Dir.mktmpdir('group-input-test') do |dir|
      roots = {'source'=>source, 'kernel'=>kernel, 'sdk'=>sdk, 'mach'=>mach, 'netinfo'=>netinfo}
      copies = roots.to_h do |name, root|
        target = File.join(dir,name); FileUtils.mkdir_p(target)
        m.fetch('inputs').select{|x|x.fetch('root')==name}.each do |entry|
          dest=File.join(target,entry.fetch('path')); FileUtils.mkdir_p(File.dirname(dest)); FileUtils.cp(File.join(root,entry.fetch('path')),dest)
        end
        [name,target]
      end
      args=[RbConfig.ruby,checker,'--manifest',manifest,*copies.flat_map{|name,path|["--#{name}-root",path]}]
      _out,err,status=Open3.capture3(*args); assert status.success?, err
      %w[libc-34.1/libc/netinfo/getent_gr.c _lu_types.h].each do |path|
        root=path.start_with?('libc-') ? 'source' : 'netinfo'
        file=File.join(copies.fetch(root),path); bytes=File.binread(file); File.binwrite(file,bytes+"\n")
        _out,_err,status=Open3.capture3(*args); refute status.success?, "accepted modified #{path}"
        File.binwrite(file,bytes)
      end
    end
  end
end
