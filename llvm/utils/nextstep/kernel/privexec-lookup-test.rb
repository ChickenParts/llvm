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
  harness = <<~'C'
    #include <stdio.h>
    #define P_PRIVEXEC 0x80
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
    static int exists, isroot, calls, error, locked;
    static struct proc *pfind(int pid) { (void)pid; return exists ? &target : 0; }
    static int suser(void) { calls++; if (isroot) return 1; error = 1; return 0; }
    static task_t current_task(void) { return &current; }
    static void unix_master(void) { locked++; }
    static void unix_release(void) { locked--; }
  C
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
      caller.p_uid = 10; current.proc = &caller; target_task.proc = &caller;
      exists = 1; isroot = 1; caller.p_execflags = 2; calls = error = locked = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 0x82 && calls == 1 && !error && !locked, "same uid root success");
distinct.p_execflags = 4; current.proc = &distinct; caller.p_execflags = 2;
calls = error = 0;
failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && distinct.p_execflags == 0x84 && caller.p_execflags == 2 && calls == 1 && !locked, "current proc differs from target task proc");
current.proc = &caller;
      caller.p_execflags = 2; isroot = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 2 && calls == 1 && error && !locked, "same uid nonroot success");
      caller.p_uid = 11; isroot = 1; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 0x82 && calls == 2 && !error && !locked, "different uid root success");
      caller.p_execflags = 2; isroot = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && calls == 1 && error && !locked, "different uid denied");
      isroot = 1; exists = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && !calls && !locked, "missing target");
      exists = 1; target.p_stat = 5; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && calls == 1 && !locked, "zombie target");
      target.p_stat = 3; target_task.proc = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 5 && out == 0 && caller.p_execflags == 2 && !calls && !locked, "null target proc");
      target_task.proc = &caller; current.proc = 0; calls = error = 0;
      failures += check(task_by_unix_pid(&target_task, 42, &out) == 0 && out == &result && caller.p_execflags == 2 && calls == 2 && !locked, "null current proc");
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
