/* Compile against both archived and generated headers with the target ABI. */
#import <sys/param.h>
#import <sys/user.h>
#import <sys/proc.h>
#define CHECK(name, condition) typedef char name[(condition) ? 1 : -1]
CHECK(proc_size, sizeof(struct proc) == 130);
#ifdef PRIVEXEC_ENABLED
CHECK(proc_pad_offset, __builtin_offsetof(struct proc, p_execflags) == 22);
#else
CHECK(proc_pad_offset, __builtin_offsetof(struct proc, pad) == 22);
#endif
CHECK(proc_cursig_offset, __builtin_offsetof(struct proc, p_cursig) == 23);
CHECK(proc_flag_offset, __builtin_offsetof(struct proc, p_flag) == 40);
CHECK(proc_task_offset, __builtin_offsetof(struct proc, task) == 102);
