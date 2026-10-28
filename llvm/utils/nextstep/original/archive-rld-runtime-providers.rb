#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
sidecar, archive, ar, *objects = ARGV
abort 'expected four objects' unless objects.size == 4
hash = ->(p) { Digest::SHA256.file(p).hexdigest }
tool = {'path'=>File.realpath(ar),'sha256'=>hash.call(ar)}
helpers = [RbConfig.ruby,__FILE__].to_h { |p| [File.realpath(p),hash.call(p)] }
inputs = objects.flat_map { |p| [p,p+'.provenance.json'] }.to_h { |p| [p,hash.call(p)] }
argv = [ar,'qc',archive,*objects]
abort 'archive failed' unless system(*argv)
abort 'archive producer changed' unless hash.call(ar)==tool['sha256'] && helpers.all? { |p,h| hash.call(p)==h } && inputs.all? { |p,h| hash.call(p)==h }
File.write(sidecar,JSON.pretty_generate({'format'=>'next-rld-runtime-archive-v1','tool'=>tool,'helpers'=>helpers,'argv'=>argv,'inputs'=>inputs,'archive_sha256'=>hash.call(archive)})+"\n")
