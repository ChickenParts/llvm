#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'open3'
require 'rbconfig'
require 'fileutils'

here = File.expand_path('..', __dir__)
archive = File.join(__dir__, 'inputs', 'awk')
work = '/mnt/build/llvm/nextstep-bringup/next82-userland/patty-awk-build'
expected_cfiles = %w[b.c lib.c main.c parse.c freeze.c run.c token.c tran.c]
expected_sha256 = {
  'Makefile' => 'a64edcc43c38e3c6269a11a16f93599812a8096d2a45d643e2ea656853a6c22f',
  'proc.c' => '5d39f431ffce70ffb95fff9414f7c1e2e8c06daf5d197ca236037f753c329d61',
  'token.c' => '88b2156921fec538d76daa751a5f13eb77525db2207dfdaf2b6e445aa211a815',
  'tokenscript' => '908c0b3a1a96760324f09f35a479034d9207732c10b6efd6ac1a808931e149a3',
  'awk.g.y' => '1e1694d1cee40adcbce824d9e747c2dfc2bd7bb37b58c92401b4b10310ba8fc8',
  'awk.lx.l' => 'a82268ea1f9e40fb60e9843bc82410bbbb2238d2e706ad66215ba68c4bce450f'
}.freeze

def assert(condition, message)
  abort "FAIL: #{message}" unless condition
end

%w[Makefile proc.c token.c tokenscript awk.g.y awk.lx.l].each do |name|
  path = File.join(archive, name)
  assert(File.file?(path), "missing staged source excerpt #{name}")
  assert(Digest::SHA256.file(path).hexdigest == expected_sha256.fetch(name),
         "source excerpt changed: #{name}")
end

makefile = File.read(File.join(archive, 'Makefile'))
match = makefile.match(/^CFILES=\s*(.*(?:\\\n.*)*)$/)
assert(match, 'staged Makefile has no exact CFILES recipe')
recipe = match[1].gsub(/\\\s*\n/, ' ')
recipe_files = recipe.split
assert(recipe_files == expected_cfiles,
       "original Makefile CFILES differ: #{recipe_files.inspect}")

module_path = File.join(here, 'ProgramsTargets.cmake')
helper_path = File.join(here, 'prepare-awk.rb')
test_path = File.join(here, 'test-awk-adapter.rb')
[module_path, helper_path, test_path].each do |path|
  assert(File.file?(path), "missing required deliverable #{File.basename(path)}")
end

cmake = File.read(module_path)
list = cmake.match(/set\(NEXT_AWK_CFILES\b(.*?)\)/m)
assert(list, 'ProgramsTargets.cmake must expose exact NEXT_AWK_CFILES')
module_files = list[1].scan(/[A-Za-z0-9_.-]+\.c/)
assert(module_files == expected_cfiles,
       "NEXT_AWK_CFILES differ from original recipe: #{module_files.inspect}")
assert(cmake.include?('awk.g.y') && cmake.include?('awk.lx.l'),
       'CMake module does not name both original grammar inputs')
assert(cmake.include?('proc.c') && cmake.include?('tokenscript'),
       'CMake module omits the historical proc generator inputs')
assert(cmake.match?(/HOST|host/),
       'CMake module does not distinguish host-side generator tools')
assert(!cmake.match?(%r{/awk/awk2(?:[\s/]|$)}),
       'CMake module refers to the archived awk2 binary')

syntax = [helper_path, test_path].map do |path|
  output, status = Open3.capture2e(RbConfig.ruby, '-c', path)
  assert(status.success?, "Ruby syntax failed for #{File.basename(path)}: #{output}")
  output
end

FileUtils.mkdir_p(work)
commands = [
  RbConfig.ruby, test_path,
  '--source-dir', archive,
  '--work-dir', work,
  '--cc', '/usr/bin/cc',
  '--bison', '/usr/bin/bison',
  '--flex', '/usr/bin/flex',
  '--ex', '/usr/bin/ex'
]
output, status = Open3.capture2e(*commands)
assert(status.success?, "AWK host-stage test failed: #{output}")
assert(output.include?('LLVM-NEXTSTEP-AWK-HOST-STAGES-PASS'),
       "host-stage test omitted its success receipt: #{output}")

puts 'LLVM-NEXTSTEP-PROGRAMS-ORACLE-PASS cfiles=8 host-generators=bison,flex,ex,cc'
