/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#ifndef NEXTSTEP_WINDOWSERVER_MACH_COMPAT_H
#define NEXTSTEP_WINDOWSERVER_MACH_COMPAT_H

/*
 * The original root-level <mach.h> imports kernel-private Mach types, while
 * the NeXTSTEP 3.1 SDK's interface headers import their public counterparts.
 * Map the old include name to the SDK's public aggregate header and preserve
 * the original NeXT extra interface header supplied by NeXTMach.
 */
#include <mach/mach.h>
#include <mach_extra.h>

#endif
