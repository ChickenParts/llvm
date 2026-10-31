#!/usr/bin/env ruby
require 'open3'
require 'rbconfig'
require 'tmpdir'
root, clang = ARGV
abort 'usage: privexec-suser-test.rb ORIGINAL_ROOT CLANG' unless ARGV.size == 2
Dir.mktmpdir('next-privexec-suser-') do |dir|
  output = File.join(dir, 'overlay')
  _, err, result = Open3.capture3(RbConfig.ruby, File.join(__dir__, 'privexec-fix.rb'), root, output)
  raise "overlay generation failed: #{err}" unless result.success?
  source = File.binread(File.join(output, 'bsd/kern_prot.c'))
  function = source[/^suser\(\)\n\{.*?^\}\n/m]
  raise 'missing suser implementation' unless function
  harness = <<~'C'
    #include <stdio.h>
    #define ASU 2
    #define EPERM 1
    struct proc { int placeholder; };
    struct user { struct proc *u_procp; int u_uid, u_acflag, u_error; } u;
  C
  harness << function
  harness << <<~'C'
    static int check(int match, const char *name) {
      if (!match) fprintf(stderr, "failed: %s\n", name);
      return !match;
    }
    int main(void) {
      struct proc p;
      int failures = 0;
      u.u_procp = &p; u.u_uid = 0; u.u_acflag = 4; u.u_error = 9;
      failures += check(suser() == 1 && u.u_acflag == 6 && u.u_error == 9, "root accounting");
      u.u_uid = 1000; u.u_acflag = 4; u.u_error = 9;
      failures += check(suser() == 0 && u.u_acflag == 4 && u.u_error == EPERM, "nonroot error");
      u.u_procp = 0; u.u_uid = 0; u.u_acflag = 4; u.u_error = 9;
      failures += check(suser() == 0 && u.u_acflag == 4 && u.u_error == 9, "null process root");
      u.u_uid = 1000;
      failures += check(suser() == 0 && u.u_acflag == 4 && u.u_error == 9, "null process nonroot");
      return failures ? 1 : 0;
    }
  C
  test_c = File.join(dir, 'test.c'); exe = File.join(dir, 'test')
  File.write(test_c, harness)
  _, err, result = Open3.capture3(clang, '-std=gnu89', '-Werror', '-Wno-deprecated-non-prototype', test_c, '-o', exe)
  raise "suser harness compile failed: #{err}" unless result.success?
  _, err, result = Open3.capture3(exe)
  raise "suser behavior failed: #{err}" unless result.success?
end
puts 'privexec suser behavior checks passed'
