// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=tiny -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=small -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=medium -fwatcom-compat -verify=NEAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=compact -fwatcom-compat -verify=FAR %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=large -fwatcom-compat -verify=FAR %s
// FAR-no-diagnostics
#pragma aux default_data parm [es di] value [es bx] // NEAR-error {{parm type is not supported}}
char *default_data(char *);
#pragma aux default_ds parm [ds si] value [ds bx] // NEAR-error {{parm type is not supported}}
char *default_ds(char *);
