#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'json'
require 'digest'
require 'open3'
class DirectCTest < Minitest::Test
  def setup
    @tmp=Dir.mktmpdir('direct-c-test'); @root=File.join(@tmp,'source'); FileUtils.mkdir_p(@root)
    File.write(File.join(@root,'Makefile'),"CFILES= a.c\n"); File.write(File.join(@root,'a.c'),"int a;\n")
    @manifest=File.join(@tmp,'manifest.json'); @checker=File.join(__dir__,'check-direct-c-providers.rb')
    rows=%w[Makefile a.c].map{|p|{'root'=>'source','path'=>p,'sha256'=>Digest::SHA256.file(File.join(@root,p)).hexdigest}}
    File.write(@manifest,JSON.generate({'inputs'=>rows,'sources'=>[{'root'=>'source','path'=>'a.c','makefile'=>'Makefile','variable'=>'CFILES'}]}))
  end
  def teardown; FileUtils.remove_entry(@tmp);end
  def run_check(*extra)
    Open3.capture3('ruby',@checker,'--manifest',@manifest,'--source-root',@root,*extra)
  end
  def test_verified_original_and_tampered_source
    _,e,s=run_check; assert s.success?,e
    File.write(File.join(@root,'a.c'),"int changed;\n")
    _,e,s=run_check; refute s.success?; assert_includes e,'hash mismatch'
  end
def test_makefile_must_select_source
  path=File.join(@root,'Makefile');File.write(path,"CFILES= other.c\n")
  manifest=JSON.parse(File.read(@manifest));manifest['inputs'].find{|x|x['path']=='Makefile'}['sha256']=Digest::SHA256.file(path).hexdigest
  File.write(@manifest,JSON.generate(manifest));_,e,s=run_check;refute s.success?;assert_includes e,'not in Makefile'
end
  def test_object_identity_rejects_duplicate_paths
    objects=File.join(@tmp,'objects.json'); object=File.join(@tmp,'a.o'); File.write(object,'x');File.write(objects,JSON.generate({'object_paths'=>[object,object]}))
    _,e,s=run_check('--objects-json',objects);refute s.success?;assert_includes e,'duplicate object'
  end
end
