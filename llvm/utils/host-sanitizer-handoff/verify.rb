#!/usr/bin/env ruby
require 'fileutils'
require 'json'
require_relative 'evidence'
clang, consumer, evidence = ARGV
abort 'usage: verify.rb CLANG CGA_PACK_C EVIDENCE_DIR' unless evidence
clang, consumer, evidence = [clang, consumer, evidence].map { |p| File.expand_path(p) }
FileUtils.mkdir_p(evidence)
flags = %w[-std=gnu23 -g -O1 -fno-omit-frame-pointer -fsanitize=address,undefined -fno-sanitize-recover=all]
results = []
install = File.realpath(File.join(File.dirname(clang), '..'))
compiler_realpath = File.realpath(clang)
snapshot = HandoffEvidence.payload(install)
record = { compiler_realpath: compiler_realpath, payload: snapshot, complete: false, checks: results }
run = lambda do |name, args, expected, pattern = nil|
  log = File.join(evidence, "#{name}.log")
  system(*args, out: log, err: [:child, :out])
  status = $?.exitstatus
  text = File.read(log)
  passed = (expected == :failure ? status && status != 0 : status == expected) && (!pattern || text.match?(pattern))
  results << {name: name, command: args, exit_status: status, passed: !!passed}
  File.write(File.join(evidence, 'results.json'), JSON.pretty_generate(record) + "\n")
  abort "FAILED #{name}: see #{log}" unless passed
end
binary = File.join(evidence, 'cga_pack-sanitized')
run.call('consumer-link', [clang, *flags, consumer, '-o', binary], 0)
input = File.join(evidence, 'black.rgb')
output = File.join(evidence, 'black.bin')
File.binwrite(input, "\0" * 192000)
run.call('consumer-run', [binary, input, output], 0)
abort 'incorrect CGA output' unless File.binread(output) == "\0" * 16384
sources = {
  'asan' => ['#include <stdlib.h>\nint main(void) { volatile int n = 4; char *p = malloc(1); p[n] = 1; free(p); return 0; }', :failure, /AddressSanitizer: heap-buffer-overflow/],
  'ubsan' => ['#include <limits.h>\nint main(void) { volatile int n = INT_MAX; return n + 1; }', :failure, /runtime error: signed integer overflow/],
  'sso' => ['#include <stdint.h>\nstruct __attribute__((scalar_storage_order("big-endian"))) S { uint32_t x; };\nint main(void) { struct S s = {0x12345678}; unsigned char *p = (unsigned char *)&s; return !(p[0]==0x12 && p[1]==0x34 && p[2]==0x56 && p[3]==0x78 && s.x==0x12345678); }', 0, nil]
}
sources.each do |name, (source, expected, pattern)|
  path = File.join(evidence, "#{name}.c")
  exe = File.join(evidence, name)
  File.write(path, source.gsub('\\n', "\n") + "\n")
  run.call("#{name}-link", [clang, *flags, '-Werror=unknown-attributes', path, '-o', exe], 0)
  run.call("#{name}-run", [exe], expected, pattern)
end
run.call('ubsan-standalone-link', [clang, '-g', '-O1', '-fsanitize=undefined', '-fno-sanitize-recover=all', File.join(evidence, 'ubsan.c'), '-o', File.join(evidence, 'ubsan-standalone')], 0)
run.call('ubsan-standalone-run', [File.join(evidence, 'ubsan-standalone')], :failure, /runtime error: signed integer overflow/)
fuzzer = File.join(evidence, 'fuzzer.c')
File.write(fuzzer, "#include <stddef.h>\n#include <stdint.h>\nint LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) { return size && data[0] == 42; }\n")
run.call('fuzzer-link', [clang, '-g', '-O1', '-fsanitize=fuzzer,address,undefined', fuzzer, '-o', File.join(evidence, 'fuzzer')], 0)
run.call('fuzzer-run', [File.join(evidence, 'fuzzer'), '-runs=100'], 0, /Done 100 runs/)
abort 'package changed during verification' unless HandoffEvidence.payload(install) == snapshot
record[:complete] = true
File.write(File.join(evidence, 'results.json'), JSON.pretty_generate(record) + "\n")
puts "#{results.length} checks passed"
