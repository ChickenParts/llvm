# IA-16 SMSW in real-address and virtual-8086 mode

Run with an LLVM toolchain containing Clang, LLD and llvm-objcopy, plus
NASM, Ninja, Ruby and QEMU:

```sh
ruby run.rb /path/to/toolchain /path/to/new-output-directory
```

Both the `-O0` and `-Oz -flto` probes compile for 286. The 386 bootstrap
calls the same C function in real-address mode and again in a V86 task with
IOPL=0. A deliberate prohibited I/O instruction after the V86 call transfers
control back to the monitor. The monitor checks the saved instruction pointer,
code segment and VM flag, so an unexpected fault in the C probe cannot pass
for successful completion. QEMU runs headlessly on its 486 profile and exits
with status 1 when both PE readings are correct.
