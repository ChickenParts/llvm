#!/usr/bin/env ruby
require 'open3'
require 'rbconfig'
require 'tmpdir'
root, clang = ARGV
abort 'usage: privexec-lookup-test.rb ORIGINAL_ROOT CLANG' unless ARGV.size == 2
Dir.mktmpdir('next-privexec-lookup-') do |dir|
  output = File.join(dir, 'overlay')
  _, err, result = Open3.capture3(RbConfig.ruby, File.join(__dir__, 'privexec-fix.rb'), root, output)
  raise "overlay generation failed: #{err}" unless result.success?
  path = File.join(output, 'vm/vm_unix.c')
  raise 'overlay does not generate vm_unix.c' unless File.file?(path)
  source = File.binread(path)
  function = source[/kern_return_t\s+task_by_unix_pid\(target_task, pid, t\).*?\n}\n/m]
  raise 'missing lookup implementation' unless function
  suser_source = File.binread(File.join(output, 'bsd/kern_prot.c'))[/^suser\(\)\n\{.*?^\}\n/m]
  raise 'missing suser implementation' unless suser_source
  suser_source = suser_source.sub('suser()', 'actual_suser()')
  harness = <<~'C'
    #include <stdio.h>
    #define P_PRIVEXEC 0x80
    #define ASU 2
    #define EPERM 1
    #define SZOMB 5
    #define TASK_NULL ((task_t)0)
    #define KERN_SUCCESS 0
    #define KERN_FAILURE 5
    typedef int kern_return_t;
    struct proc;
    struct task { struct proc *proc; };
    typedef struct task *task_t;
    struct proc { int p_uid, p_stat; unsigned char p_execflags; task_t task; };
    static struct proc target, caller, distinct;
    static struct task target_task, current, result;
    struct user { struct proc *u_procp; int u_uid, u_acflag, u_error; } u;
    #define error u.u_error
    static int exists, calls, locked;
    static struct proc *pfind(int pid) { (void)pid; return exists ? &target : 0; }
    static int suser(void);
    static task_t current_task(void) { return &current; }
    static void unix_master(void) { locked++; }
    static void unix_release(void) { locked--; }
  C
  harness << suser_source
  harness << "static int suser(void) { calls++; return actual_suser(); }\n"
  harness << function
  harness << <<~'C'
    static int check(int match, const char *name) {
      if (!match) fprintf(stderr, "failed: %s\n", name);
      return !match;
    }
    int main(void) {
      task_t out;
      int failures = 0;
      target.p_uid = 10; target.p_stat = 3; target.task = &result;
      caller.p_uid = 10; current.proc = &caller; target_task.proc = &caller; u.u_procp = &caller;
      exists = 1; u.u_uid = 0; caller.p_execflags = 2; calls = error = locked = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 0x82 && calls == 1 && !error && !locked, "same uid root success");
distinct.p_execflags = 4; current.proc = &distinct; caller.p_execflags = 2;
calls = error = 0;
failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && distinct.p_execflags == 0x84 && caller.p_execflags == 2 && calls == 1 && !locked, "current proc differs from target task proc");
current.proc = &caller;
      caller.p_execflags = 2; u.u_uid = 1000; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 2 && calls == 1 && error && !locked, "same uid nonroot success");
      caller.p_uid = 11; u.u_uid = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 0x82 && calls == 2 && !error && !locked, "different uid root success");
      caller.p_execflags = 2; u.u_uid = 1000; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && calls == 1 && error && !locked, "different uid denied");
      u.u_uid = 0; exists = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && !calls && !locked, "missing target");
      exists = 1; target.p_stat = 5; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && calls == 1 && !locked, "zombie target");
      target.p_stat = 3; target_task.proc = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && !calls && !locked, "null target proc");
      target_task.proc = &caller; current.proc = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 2 && calls == 2 && !locked, "null current proc");
current.proc = &caller; caller.p_uid = target.p_uid; caller.p_execflags = 2;
u.u_procp = 0; u.u_uid = 0; u.u_acflag = 4; calls = 0; error = 9;
failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 2 && calls == 1 && error == 9 && u.u_acflag == 4 && !locked, "null utask proc same uid");
caller.p_uid = 11; calls = 0;
failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && calls == 1 && error == 9 && u.u_acflag == 4 && !locked, "null utask proc different uid");
      return failures ? 1 : 0;
    }
  C
  test_c = File.join(dir, 'test.c'); exe = File.join(dir, 'test')
  File.write(test_c, harness)
  _, err, result = Open3.capture3(clang, '-std=gnu89', '-Werror', '-Wno-deprecated-non-prototype', test_c, '-o', exe)
  raise "lookup harness compile failed: #{err}" unless result.success?
  _, err, result = Open3.capture3(exe)
  raise "lookup behavior failed: #{err}" unless result.success?
end
puts 'privexec task lookup behavior checks passed'
