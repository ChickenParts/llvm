# IA-16 segmented dword guest probe

The bootstrap establishes distinct DS and SS, with an ordinary writable
64 KB stack segment. The 8086 caller builds naturally word-aligned local
arrays and calls the exact `cp_ss` reproducer compiled separately for i386.
The guest checks both array results and the untouched element, including a
second call with explicitly word-aligned but non-dword-aligned offsets. It
checks the public 8086-to-i386 call boundary and both paths through the
private i386-only call reproducer. It then calls
unannotated nonvolatile LLVM IR functions at SS:fffe and verifies the existing
offset-ring behavior, including canaries at SS:fffc and SS:0002.

The 386 preservation test runs the original register-pressure loop and a
loop whose private callee calls a separate ordinary IA16 function. That
function deliberately changes the upper halves of EBX, ESI and EDI while
preserving their low words. Both loops must execute eight iterations.

Define absolute paths for `source` (this directory), `clang`, `llc` and
`lld` in a private build directory's `build.ninja`, then add
`include $source/build.ninja`. Run Ninja in that directory. Run
`ruby run.rb qemu BUILD_DIRECTORY` or `ruby run.rb bochs BUILD_DIRECTORY`
from this source directory. The guests run headless on QEMU 486 and strict
Bochs i386 respectively. The runner records ownership and reaps each guest.
