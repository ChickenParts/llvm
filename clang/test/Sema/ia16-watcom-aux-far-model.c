// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-abi tiny -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-abi small -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-abi medium -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-abi compact -fwatcom-compat -verify=FAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-abi large -fwatcom-compat -verify=FAR %s
// FAR-no-diagnostics
#pragma aux default_data parm [es di] value [es bx] // NEAR-error {{parm type is not supported}}
char *default_data(char *);
