/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Compile this fixture with the m68k target compiler. */
#include <mach_interface.h>
#include <sys/message.h>
#include <kern/mach_types.h>

typedef char mig_target_pointer_is_32_bits[(sizeof(void *) == 4) ? 1 : -1];
typedef char mig_target_message_header_is_24_bytes[(sizeof(msg_header_t) == 24) ? 1 : -1];
typedef char mig_target_short_type_is_4_bytes[(sizeof(msg_type_t) == 4) ? 1 : -1];
typedef char mig_target_long_type_is_12_bytes[(sizeof(msg_type_long_t) == 12) ? 1 : -1];

/* Mirrors the pinned generated task_threads Reply layout and OOL result. */
typedef struct {
  msg_header_t Head;
  msg_type_t RetCodeType;
  kern_return_t RetCode;
  msg_type_long_t thread_listType;
  thread_array_t thread_list;
} mig_task_threads_reply_layout;

typedef char mig_task_threads_reply_is_48_bytes[
    (sizeof(mig_task_threads_reply_layout) == 48) ? 1 : -1];
