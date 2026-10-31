#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
output, clang, linker, sysroot, builtins, *objects = ARGV
abort 'expected output, clang, linker, sysroot, builtins, and objects' if objects.empty?
checker = File.join(__dir__, 'check-appkit-receipts.rb')
abort 'invalid object receipts' unless system('ruby', checker, '--check', *objects)
inputs = [clang, linker, File.join(sysroot, 'usr/lib/crt0.o'), File.join(sysroot, 'usr/lib/libsys_s.a'), builtins, *objects]
hashes = inputs.to_h { |path| [File.realpath(path), Digest::SHA256.file(path).hexdigest] }
args = ['--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040', '-msoft-float', "-fuse-ld=#{linker}", *objects, '-o', output]
abort 'generator link failed' unless system(clang, *args)
abort 'link input changed' unless hashes.all? { |path, hash| Digest::SHA256.file(path).hexdigest == hash }
File.write(output + '.provenance.json', JSON.pretty_generate('argv' => [clang, *args], 'inputs' => hashes, 'output_sha256' => Digest::SHA256.file(output).hexdigest) + "\n")
abort 'generator receipt failed' unless system('ruby', checker, '--seal', output)
