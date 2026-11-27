#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'
require 'zlib'

options = {}
required = %i[tools sdk_root go32_stub boot_image cwsdpmi guest_runner zlib out]
parser = OptionParser.new do |p|
  p.banner = 'Build and run the upstream zlib 1.3.1 examples as GO32 programs.'
  required.each do |key|
    p.on("--#{key.to_s.tr('_', '-')} PATH") { |path| options[key] = File.expand_path(path) }
  end
end
parser.parse!
abort parser.to_s unless options.keys.sort == required.sort && ARGV.empty?

pins = {
  zlib: '38ef96b8dfe510d42707d9c781877914792541133e1870841463bfa73f883e32',
  go32_stub: 'b46dbc559e37fdb5f6d6e8584bbda12e5318d9070d990454fe417a261f0fffe3',
  boot_image: '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi: 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
pins.each do |key, expected|
  abort "Unexpected #{key} SHA-256" unless hash.call(options.fetch(key)) == expected
end

def run(*args)
  abort "Failed: #{args.shelljoin}" unless system(*args)
end

def header_tree_sha256(root)
  digest = Digest::SHA256.new
  Dir.glob('**/*', base: root).sort.each do |entry|
    path = File.join(root, entry)
    next unless File.file?(path)

    digest << entry << "\0" << Digest::SHA256.file(path).hexdigest << "\n"
  end
  digest.hexdigest
end

repo = File.expand_path('../../../..', __dir__)
out = options.fetch(:out)
out_parent = File.realpath(File.dirname(out))
out = File.join(out_parent, File.basename(out))
abort 'Use a fresh output directory outside the source tree' if
  out == repo || out.start_with?(repo + File::SEPARATOR) || File.exist?(out) || File.symlink?(out)
Dir.mkdir(out)

sdk = File.join(out, 'sdk')
sdk_target = 'i586-pc-msdosdjgpp'
sdk_include = "#{sdk_target}/sys-include"
sdk_inputs = {
  "#{sdk_target}/lib/crt0.o" => 'ee1b0b2cf7b2645708ce35bff4c4c18322aa7e29f89eed5769c4a138cf4acfae',
  "#{sdk_target}/lib/libc.a" => 'f59d5106cc668a67c3334c33be2c273df7c69dce93e4e53ef8a52c07a9fbda78',
  "lib/gcc/#{sdk_target}/12.2.0/libgcc.a" => '5f1dda1ff9d5864d3c1586ce887d03ac45ef3e7f65e239b906814eb215dc0478'
}
sdk_inputs.each do |relative, expected|
  staged = File.join(sdk, relative)
  FileUtils.mkdir_p(File.dirname(staged))
  FileUtils.cp(File.join(options.fetch(:sdk_root), relative), staged)
  abort "Unexpected SDK SHA-256 for #{relative}" unless hash.call(staged) == expected
end
include_dir = File.join(sdk, sdk_include)
FileUtils.cp_r(File.join(options.fetch(:sdk_root), sdk_include), include_dir)
sdk_inputs[sdk_include] = 'c7dfdc91a50ba9d61d7ab33179f940a438451e8fdb5e29e11ec477d515eebd03'
abort 'Unexpected SDK header-tree SHA-256' unless header_tree_sha256(include_dir) == sdk_inputs.fetch(sdk_include)

tool = ->(name) { File.join(options.fetch(:tools), name) }
clang = tool.call('clang')
lld = tool.call('ld.lld')
ar = tool.call('llvm-ar')
marker = File.expand_path('../host/DOSMARK.asm', __dir__)
run('tar', '-xJf', options.fetch(:zlib), '-C', out)
src = 'zlib-1.3.1'
library = %w[adler32 crc32 deflate infback inffast inflate inftrees trees zutil
             compress uncompr gzclose gzlib gzread gzwrite]
sources = Dir.glob("#{src}/**/*", base: out).select { |name| File.file?(File.join(out, name)) }
source_hashes = -> { sources.to_h { |name| [name, hash.call(File.join(out, name))] } }
original_sources = source_hashes.call

shell = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
target = "--target=i386-pc-msdosdjgpp --gcc-toolchain=#{shell.call(sdk)}"
stub = options.fetch(:go32_stub)
graph = <<~NINJA
  rule cc
    command = #{shell.call(clang)} #{target} -std=gnu89 -O2 -gdwarf-5 -gline-tables-only -ffunction-sections -fdata-sections -DHAVE_UNISTD_H -I#{src} -MD -MF $out.d -c $in -o $out
    depfile = $out.d
    deps = gcc
  rule archive
    command = #{shell.call(ar)} rcsD $out $in
  rule link
    command = #{shell.call(clang)} #{target} -fuse-ld=lld --ld-path=#{shell.call(lld)} -Wl,--go32-stub=#{shell.call(stub)},-Map,$out.map $in -o $out
  rule marker
    command = nasm -f bin $in -o $out
  build MINIGZIP.EXE: link minigzip.o ZLIB.A
  build EXAMPLE.EXE: link example.o ZLIB.A
  build DOSMARK.COM: marker #{ninja_path.call(marker)}
  build minigzip.o: cc #{src}/test/minigzip.c
  build example.o: cc #{src}/test/example.c
NINJA
library.each { |name| graph << "build #{name}.o: cc #{src}/#{name}.c\n" }
graph << "build ZLIB.A: archive #{library.map { |name| "#{name}.o" }.join(' ')}\n"
File.write(File.join(out, 'build.ninja'), graph)
run('ninja', '-C', out, 'MINIGZIP.EXE', 'EXAMPLE.EXE', 'DOSMARK.COM')
abort 'Upstream source files changed' unless source_hashes.call == original_sources

stub_bytes = File.binread(stub)
%w[MINIGZIP EXAMPLE].each do |name|
  binary = File.join(out, "#{name}.EXE")
  abort "#{name} has the wrong MZ stub" unless File.binread(binary, stub_bytes.bytesize) == stub_bytes
  File.binwrite(File.join(out, "#{name}.COFF"), File.binread(binary, nil, stub_bytes.bytesize))
  run(tool.call('llvm-dwarfdump'), '--verify', File.join(out, "#{name}.COFF"))
  map = File.read("#{binary}.map")
  %w[deflate inflate gzread gzwrite].each do |member|
    abort "#{name} did not extract #{member}.o from ZLIB.A" unless map.include?("#{member}.o:(.text")
  end
end

input = (0...65_537).map { |i| (i ^ (i >> 5) ^ (i >> 11)) & 255 }.pack('C*')
bad = Zlib.gzip(input)
bad.setbyte(-8, bad.getbyte(-8) ^ 1)
File.binwrite(File.join(out, 'INPUT.BIN'), input)
File.binwrite(File.join(out, 'NAMED'), input)
File.binwrite(File.join(out, 'BAD.GZ'), bad)

batch = [
  'SET TMP=A:', 'SET TEMP=A:', 'DOSMARK GO32ZLIB_BEGIN',
  'MINIGZIP < INPUT.BIN > DATA.GZ', 'IF ERRORLEVEL 1 GOTO fail',
  'MINIGZIP -d < DATA.GZ > OUTPUT.BIN', 'IF ERRORLEVEL 1 GOTO fail',
  'MINIGZIP NAMED', 'IF ERRORLEVEL 1 GOTO fail', 'IF NOT EXIST NAMED.GZ GOTO fail',
  'COPY NAMED.GZ SAVE.GZ > NUL', 'IF ERRORLEVEL 1 GOTO fail',
  'MINIGZIP -d NAMED', 'IF ERRORLEVEL 1 GOTO fail',
  'MINIGZIP -d < BAD.GZ > NUL', 'IF NOT ERRORLEVEL 1 GOTO fail',
  'EXAMPLE > EXAMPLE.LOG', 'IF ERRORLEVEL 1 GOTO fail',
  'DOSMARK GO32ZLIB_DONE', 'GOTO end', ':fail',
  'DOSMARK GO32ZLIB_FAIL: program status', ':end'
]
guest = File.join(out, 'guest')
staged = %w[MINIGZIP.EXE EXAMPLE.EXE INPUT.BIN NAMED BAD.GZ].flat_map do |name|
  ['--stage', "#{File.join(out, name)}=#{name}"]
end
run('ruby', options.fetch(:guest_runner), '--name', 'GO32ZLIB', '--boot-image',
    options.fetch(:boot_image), '--program', File.join(out, 'DOSMARK.COM'), '--out', guest,
    '--memory', '128', '--cpu', '486', '--config', 'FILES=64',
    '--stage', "#{options.fetch(:cwsdpmi)}=CWSDPMI.EXE", *staged,
    '--extra-qemu=-name', '--extra-qemu=llvm-go32-zlib', '--autoexec', batch.join('\n'))
result = JSON.parse(File.read(File.join(guest, 'result.json')))
expected_autoexec = (['@ECHO OFF'] + batch).join("\r\n") + "\r\n"
abort 'Guest did not complete cleanly' unless result.fetch('finished') &&
  result.fetch('failure_lines').empty? && result.fetch('qemu_exit_status').zero? &&
  result.fetch('boot_image_unchanged') && result.fetch('memory_mb') == 128 &&
  result.fetch('cpu') == '486' && result.fetch('config_sys') == "FILES=64\r\n" &&
  result.fetch('autoexec_bat') == expected_autoexec

image = File.join(guest, 'go32zlib.img')
artifacts = %w[OUTPUT.BIN NAMED DATA.GZ SAVE.GZ EXAMPLE.LOG].to_h do |name|
  path = File.join(guest, name)
  run('mcopy', '-i', image, "::#{name}", path)
  [name, path]
end
%w[OUTPUT.BIN NAMED].each do |name|
  abort "#{name} differs from the original bytes" unless File.binread(artifacts.fetch(name)) == input
end
%w[DATA.GZ SAVE.GZ].each do |name|
  abort "#{name} is not a matching gzip stream" unless Zlib.gunzip(File.binread(artifacts.fetch(name))) == input
end
abort 'Missing upstream dictionary test output' unless
  File.binread(artifacts.fetch('EXAMPLE.LOG')).include?('inflate with dictionary: hello, hello!')
version, status = Open3.capture2e(clang, '--version')
abort version unless status.success?
report = {
  clang_version: version, pinned_inputs: pins, sdk_sha256: sdk_inputs, sources: original_sources,
  executables: %w[MINIGZIP.EXE EXAMPLE.EXE].to_h { |name| [name, hash.call(File.join(out, name))] },
  tool_sha256: [clang, lld, ar].to_h { |path| [File.basename(path), hash.call(path)] },
  input_size: input.bytesize, input_sha256: hash.call(File.join(out, 'INPUT.BIN')),
  artifacts: artifacts.transform_values { |path| hash.call(path) },
  guest_report_sha256: hash.call(File.join(guest, 'result.json'))
}
File.write(File.join(out, 'zlib-qualification.json'), JSON.pretty_generate(report) + "\n")
puts "PASS GO32 zlib 1.3.1: #{out}"
