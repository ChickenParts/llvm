/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Run from an isolated disposable guest as root; argv[0] must be a root-owned
 * setuid copy of this executable.  The driver never changes installed files. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <mach/mach.h>
#include <mach/task_special_ports.h>
#include <mach/mach_traps.h>

extern int probe_setprivexec(int);
extern int probe_vfork(void);
extern int wait(union wait *);

static int wait_for(int pid) {
  union wait status;
  if (pid <= 0 || wait(&status) != pid) return -1;
  if (!WIFEXITED(status)) return -2;
  return status.w_retcode;
}

static void exec_child(char *path, char *mode, char *value) {
  char *args[4];
  static char *env[] = { 0 };
  args[0] = path; args[1] = mode; args[2] = value; args[3] = 0;
  execve(path, args, env);
  _exit(90);
}

static int lifecycle(char *path) {
  int pid, rc;
  if (probe_setprivexec(0) != 0 || probe_setprivexec(1) != 0 ||
      probe_setprivexec(-7) != -1 || probe_setprivexec(0) != -1 ||
      probe_setprivexec(0) != 0 || probe_setprivexec(1) != 0) return 10;
  pid = fork();
  if (pid == 0) {
    if (probe_setprivexec(1) != 0) _exit(11);
    _exit(0);
  }
  rc = wait_for(pid);
  if (rc != 0 || probe_setprivexec(1) != -1) return 12;
  /* The preceding child exits with its bit set.  A subsequent child must be
   * clear; external evidence is needed to establish actual proc-slot reuse. */
  pid = fork();
  if (pid == 0) _exit(probe_setprivexec(0) == 0 ? 0 : 13);
  if (wait_for(pid) != 0) return 14;
  pid = probe_vfork();
  if (wait_for(pid) != 0 || probe_setprivexec(1) != -1) return 15;
  pid = fork();
  if (pid == 0) {
    if (probe_setprivexec(1) != 0) _exit(16);
    exec_child(path, "execflag", "unused");
  }
  if (wait_for(pid) != 0 || probe_setprivexec(0) != -1) return 17;
  return 0;
}

static int security_case(char *path, int root_receiver, int privileged,
                         int held_send_right) {
  int pid, rc, fds[2], resolved_pid, observed_flag;
  char byte = 'x';
  port_t port, child_task = PORT_NULL;
  if (probe_setprivexec(privileged) != 0) return 30;
  if (held_send_right) {
    /* Isolate port_secure: remove exception-port effects, then retain a
     * send right to the child's task port until its setuid exec completes. */
    if (task_set_exception_port(task_self(), PORT_NULL) != KERN_SUCCESS)
      return 32;
    if (pipe(fds) != 0) return 33;
  } else {
    /* Isolate exc_port_secure: the child inherits a port whose receiver is
     * this worker; no task-port right is requested. */
    if (!root_receiver && setreuid(-1, 1000) != 0) return 31;
    if ((geteuid() == 0) != root_receiver) return 31;
    if (port_allocate(task_self(), &port) != KERN_SUCCESS) return 32;
    if (task_set_exception_port(task_self(), port) != KERN_SUCCESS) return 33;
  }
  pid = fork();
  if (pid == 0) {
    if (held_send_right) {
      close(fds[1]);
      if (read(fds[0], &byte, 1) != 1) _exit(35);
      close(fds[0]);
    }
    if (setreuid(1000, 1000) != 0) _exit(34);
    exec_child(path, "secure", root_receiver && privileged ? "1" : "0");
  }
  if (pid < 0) return 36;
  if (held_send_right) {
    close(fds[0]);
    if (task_by_unix_pid(task_self(), pid, &child_task) != KERN_SUCCESS ||
        child_task == PORT_NULL) {
      close(fds[1]); wait_for(pid); return 37;
    }
    resolved_pid = -1;
    rc = unix_pid(child_task, &resolved_pid);
    fprintf(stderr, "SEND_RESOLVE pid=%d resolved=%d name=%d self=%d rc=%d\n",
            pid, resolved_pid, child_task, task_self(), rc);
    if (child_task == task_self() || rc != KERN_SUCCESS ||
        resolved_pid != pid) {
      close(fds[1]); wait_for(pid); return 39;
    }
    observed_flag = probe_setprivexec(privileged);
    fprintf(stderr, "SEND_TARGET pid=%d resolved=%d name=%d self=%d flag=%d\n",
            pid, resolved_pid, child_task, task_self(), observed_flag);
    /* Retained task_by_unix_pid marks a successful root caller privileged.
     * The call above also restores the requested flag for the matrix. */
    if (observed_flag != -1) {
      close(fds[1]); wait_for(pid); return 39;
    }
    if (!root_receiver && setreuid(-1, 1000) != 0) {
      close(fds[1]); wait_for(pid); return 31;
    }
    if ((geteuid() == 0) != root_receiver) {
      close(fds[1]); wait_for(pid); return 31;
    }
    if (write(fds[1], &byte, 1) != 1) { close(fds[1]); wait_for(pid); return 38; }
    close(fds[1]);
  }
  rc = wait_for(pid);
  if (child_task != PORT_NULL) port_deallocate(task_self(), child_task);
  if (rc != 0) return 40 + (rc < 0 ? 0 : rc);
  return 0;
}

/* kind 0: root lookup of absent PID; kind 1: nonroot same-UID lookup;
 * kind 2: nonroot lookup of a root-owned child must fail. */
static int lookup_case(int kind) {
  int pid, status, ready[2], release[2], resolved = -1, kr, old;
  char byte = 'x';
  port_t target = PORT_NULL;
  if (probe_setprivexec(0) != 0) return 70;
  if (kind == 0) {
    kr = task_by_unix_pid(task_self(), -1, &target);
    old = probe_setprivexec(0);
    return (kr != KERN_SUCCESS && old == 0) ? 0 : 71;
  }
  if (pipe(ready) != 0 || pipe(release) != 0) return 72;
  pid = fork();
  if (pid == 0) {
    close(ready[0]); close(release[1]);
    if (kind == 1 && setreuid(1000, 1000) != 0) _exit(73);
    if (write(ready[1], &byte, 1) != 1) _exit(74);
    if (read(release[0], &byte, 1) != 1) _exit(75);
    _exit(0);
  }
  if (pid < 0) return 76;
  close(ready[1]); close(release[0]);
  if (read(ready[0], &byte, 1) != 1) { close(release[1]); wait_for(pid); return 77; }
  close(ready[0]);
  if (setreuid(1000, 1000) != 0) { close(release[1]); wait_for(pid); return 78; }
  kr = task_by_unix_pid(task_self(), pid, &target);
  old = probe_setprivexec(0);
  if (kr == KERN_SUCCESS && target != PORT_NULL)
    unix_pid(target, &resolved);
  fprintf(stderr, "LOOKUP kind=%d pid=%d kr=%d target=%d resolved=%d flag=%d\n",
          kind, pid, kr, target, resolved, old);
  if (write(release[1], &byte, 1) != 1) { close(release[1]); wait_for(pid); return 79; }
  close(release[1]);
  status = wait_for(pid);
  if (target != PORT_NULL) port_deallocate(task_self(), target);
  if (status != 0 || old != 0) return 80;
  if (kind == 1) return kr == KERN_SUCCESS && resolved == pid ? 0 : 81;
  return kr != KERN_SUCCESS ? 0 : 82;
}

int main(int argc, char **argv) {
  int i, kind, pid, rc;
  if (argc == 3 && !strcmp(argv[1], "execflag"))
    return probe_setprivexec(0) == -1 ? 0 : 20;
  if (argc == 3 && !strcmp(argv[1], "secure")) {
    int actual = geteuid() == 0;
    printf("SECURE expected=%c actual=%d\n", argv[2][0], actual);
    return (actual == (argv[2][0] == '1')) ? 0 : 21;
  }
  if (argc != 1 || geteuid() != 0) return 2;
  rc = lifecycle(argv[0]);
  printf("LIFECYCLE status=%d\n", rc);
  if (rc) return rc;
  for (kind = 0; kind != 2; ++kind) for (i = 0; i != 4; ++i) {
    pid = fork();
    if (pid == 0) _exit(security_case(argv[0], i < 2, i & 1, kind));
    rc = wait_for(pid);
    printf("SECURITY kind=%s root=%d flag=%d status=%d\n",
           kind ? "send" : "exception", i < 2, i & 1, rc);
    if (rc) return 50 + kind * 4 + i;
  }
  for (kind = 0; kind != 3; ++kind) {
    pid = fork();
    if (pid == 0) _exit(lookup_case(kind));
    rc = wait_for(pid);
    printf("LOOKUP_CASE kind=%d status=%d\n", kind, rc);
    if (rc) return 60 + kind;
  }
  puts("NEXT_PRIVEXEC_ACCEPTANCE_PASS");
  return 0;
}
