// RUN: %clang_builtins %s %S/Inputs/mulsi3_abi.S %librt -o %t && %run %t
// REQUIRES: librt_has_mulsi3
// REQUIRES: target={{.*m68k.*}}

extern int check_mulsi3_abi(void);
int main(void) { return check_mulsi3_abi(); }
