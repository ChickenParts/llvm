#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'shellwords'
clang, mc, source, kernel, input, object, manifest = ARGV
abort 'missing compile args' unless manifest && ARGV.size == 7
def hash(path) = Digest::SHA256.file(path).hexdigest
def deps(text) = Shellwords.split(text.gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |p| File.expand_path(p) }.uniq.sort
pp = object.sub(/\.o\z/, '.pp.s'); dep = pp + '.d'; sidecar = object + '.provenance.json'
File.unlink(sidecar) if File.exist?(sidecar)
base = [clang, '--target=m68k-next-nextstep', '-E', '-x', 'assembler-with-cpp', '-DASSEMBLER', '-D__GNU__=1', '-fgnu-escaped-hash', "-I#{source}/libc-34.1/libc/next", "-I#{source}/libc-34.1/libc", "-I#{source}/libc-34.1/usr.include", "-I#{kernel}"]
scan, err, status = Open3.capture3(*base, '-M', input)
abort "dependency scan failed: #{err}" unless status.success?
paths = deps(scan); abort 'empty dependencies' if paths.empty?
inputs = paths.to_h { |p| [p, hash(p)] }
tools = [clang, mc].to_h { |p| [File.realpath(p), hash(p)] }
helpers = [RbConfig.ruby, __FILE__].to_h { |p| [File.realpath(p), hash(p)] }
manifest_hash = hash(manifest)
commands = [base + ['-MD', '-MT', object, '-MF', dep, input, '-o', pp], [mc, '-triple=m68k-next-nextstep', '-mcpu=M68040', '-m68k-register-prefix-optional', '-filetype=obj', pp, '-o', object]]
abort 'preprocessing failed' unless system(*commands[0])
abort 'preprocessor dependencies changed' unless deps(File.read(dep)) == paths
pp_hash = hash(pp)
abort 'assembly failed' unless system(*commands[1])
abort 'inputs changed during production' unless hash(pp) == pp_hash && hash(manifest) == manifest_hash && inputs.all? { |p,h| hash(p)==h } && tools.all? { |p,h| hash(p)==h } && helpers.all? { |p,h| hash(p)==h }
record = {'format'=>'next-rld-runtime-asm-v1', 'commands'=>commands, 'tools'=>tools, 'helpers'=>helpers, 'inputs'=>inputs, 'preprocessed_sha256'=>pp_hash, 'object_sha256'=>hash(object)}
File.write(sidecar, JSON.pretty_generate(record)+"\n")
