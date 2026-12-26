# i386 paging, descriptor tables and V86 guest probe

The boot fixture enters flat 32-bit protected mode. The freestanding C
monitor installs replacement GDT and IDT images with the new builtins and
reloads the segment registers through the existing context transfer. It
enables identity-mapped paging, remaps a live page, and retries an actual page
fault after checking CR2. An independent 16-bit oracle then runs under V86.
It faults on CLI and OUT, observes an edited EAX across IRETD, then observes an
edited EBX after receiving physical IRQ0. The monitor checks all real-mode
segment values, the saved IP and the VM and IF bits on each entry.

Define absolute paths for `source` (this directory), `clang`, `lld` and
`objcopy` in a build directory's `build.ninja`. Set `cpu = i386` and
`options = -O2 -DUSE_INVLPG=0 -DV86_WITH_PAGING=0` for strict Bochs. Set
`cpu = i486` and `options = -O2 -DUSE_INVLPG=1 -DV86_WITH_PAGING=1` for QEMU.
Add `include $source/build.ninja` and run Ninja. Invoke
`ruby run.rb bochs BUILD_DIRECTORY` or `ruby run.rb qemu BUILD_DIRECTORY`
from this source directory. Each run owns its disk copy and runs headless.

A QEMU Pentium run may set `QEMU_CPU=pentium` and add `-DUSE_CR4=1` to
exercise writing the live CR4 value. The normal 386 and 486 lanes omit CR4.

For the shared V86 gate test, use the QEMU paging lane with
`-DSHARED_V86=1` in `options` and `asm_options = -DSHARED_V86`.
Set `SHARED_V86=1` when running the guest. It leaves the PIC at 08h,
delivers a physical UART IRQ5 to the general-protection vector, and
retries a real V86 page fault on the next shared vector.

Add `-DMONITOR_FAULT=1` or `-DMONITOR_FAULT=2` to the shared paging lane's
`options` to test an actual monitor-origin page fault or general-protection
fault, respectively. The same shared gate invokes its nonreturning callback
on the current provider stack. The callback checks the raw error/frame words,
the provider selectors, IF/DF and (for #PF) CR2 before reporting success.
