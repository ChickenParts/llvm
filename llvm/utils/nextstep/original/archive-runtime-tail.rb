#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
sidecar, archive, ar, *objects = ARGV
abort 'missing archive arguments' unless sidecar && archive && ar && objects.size == 2
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
tool = {'path'=>File.realpath(ar), 'sha256'=>hash.call(ar)}
helpers = [RbConfig.ruby, __FILE__].to_h { |path| [File.realpath(path), hash.call(path)] }
inputs = objects.flat_map { |p| [p, p + '.provenance.json'] }.to_h { |p| [p, hash.call(p)] }
argv = [ar, 'qc', archive, *objects]
abort 'archive creation failed' unless system(*argv)
abort 'archiver changed during archive creation' unless hash.call(ar) == tool['sha256']
abort 'archive helper changed during creation' unless helpers.all? { |p, h| hash.call(p) == h }
abort 'archive input changed during creation' unless inputs.all? { |p, h| hash.call(p) == h }
File.write(sidecar, JSON.pretty_generate({'format'=>'next-runtime-tail-archive-v1', 'tool'=>tool, 'helpers'=>helpers, 'argv'=>argv, 'inputs'=>inputs, 'archive_sha256'=>hash.call(archive)})+"\n")
