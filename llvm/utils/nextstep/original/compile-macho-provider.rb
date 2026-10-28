#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'shellwords'

# Capture identity on both sides of the actual compile, including every header
# discovered by a preflight dependency scan and by the compiler's depfile.
sidecar, object, compiler, *args = ARGV
abort 'missing compile arguments' unless sidecar && object && compiler && args.include?('-c')
def hash(path)
  Digest::SHA256.file(path).hexdigest
end
def dependencies(text)
  Shellwords.split(text.gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |p| File.expand_path(p) }.uniq.sort
end
compiler_path = File.realpath(compiler)
compiler_hash = hash(compiler_path)
helpers = [RbConfig.ruby, __FILE__].to_h { |path| [File.realpath(path), hash(path)] }
scan = args.dup
scan.delete_at(scan.index('-MD'))
i = scan.index('-MF'); scan.slice!(i, 2)
i = scan.index('-o'); scan.slice!(i, 2)
scan[scan.index('-c')] = '-M'
out, err, status = Open3.capture3(compiler, *scan)
abort "dependency scan failed: #{err}" unless status.success?
paths = dependencies(out)
abort 'empty dependency scan' if paths.empty?
inputs = paths.to_h { |p| [p, hash(p)] }
success = system(compiler, *args)
abort 'provider compilation failed' unless success
actual = dependencies(File.read(object + '.d'))
abort 'dependency set changed while compiling' unless actual == paths
abort 'compiler changed while compiling' unless hash(compiler_path) == compiler_hash
abort 'compile helper changed while compiling' unless helpers.all? { |path, digest| hash(path) == digest }
abort 'input changed while compiling' unless inputs.all? { |p, h| hash(p) == h }
record = {'format' => 'next-libc-macho-compile-v1', 'compiler' => {'path' => compiler_path, 'sha256' => compiler_hash}, 'helpers' => helpers, 'argv' => [compiler, *args], 'inputs' => inputs, 'object_sha256' => hash(object)}
File.write(sidecar, JSON.pretty_generate(record) + "\n")
