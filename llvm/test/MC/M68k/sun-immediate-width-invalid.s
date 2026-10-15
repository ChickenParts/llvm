# RUN: not llvm-mc -triple=m68k -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# This compatibility patch supports the source-used :l form. Other width
# annotations need the historical constant-range checks, so reject them
# instead of silently treating them as :l.
movel #symbol:b,d0
# CHECK: error: only :l is supported after an immediate expression
movel #symbol:w,d0
# CHECK: error: only :l is supported after an immediate expression
movel #symbol:q,d0
# CHECK: error: only :l is supported after an immediate expression
movel #symbol:,d0
# CHECK: error: expected l after :
