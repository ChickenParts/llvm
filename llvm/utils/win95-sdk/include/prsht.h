// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* prsht.h -- property sheet page callback messages and page-notification return codes (Windows 95 SDK prsht.h).
 * <commctrl.h> includes it, as the Windows 95 SDK does; COMCTL32's own definitions (cc_defs_views.h), which stand
 * in for <commctrl.h>, include it too, so each name is defined once.  Only these names live here so far. */
#ifndef CHICAGO_API_PRSHT_H
#define CHICAGO_API_PRSHT_H

/* PROPSHEETPAGE pfnCallback uMsg */
#define PSPCB_RELEASE     1
#define PSPCB_CREATE      2

/* PSN_* return: stay on the page */
#define PSNRET_INVALID_NOCHANGEPAGE 2

#endif
