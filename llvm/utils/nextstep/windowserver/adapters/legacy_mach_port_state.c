/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach.h>

/* Private state consumed only by the pinned libc-34.1 compat.c routines. */
port_set_name_t PORT_ENABLED = PORT_NULL;
