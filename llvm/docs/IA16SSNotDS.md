# IA-16 stack and data segments

IA-16 code traditionally assumes that `SS` and `DS` identify the same
segment. Win16 NE DLLs can execute with distinct stack and data segments, so a
near pointer to an automatic object cannot be represented by the ordinary
near data pointer: it contains an offset but loses the segment needed to
address the object.

Compile every translation unit in such a module with
`-mia16-ss-not-ds`. The option is opt-in and is intended for near-data IA-16
programs whose runtime establishes distinct `SS` and `DS` values. For
example:

```sh
clang --target=ia16-pc-windows-elf -march=8086 -mmemory-model=small \
  -mia16-ss-not-ds -c module.c -o module.o
```

In this mode, automatic objects use the IA-16 stack address space, AS2, so
loads and stores continue to use `SS` even after a stack address has been
materialized in a pointer variable. `__seg_ss` names that pointer type
explicitly:

```c
typedef unsigned char __seg_ss *ss_byte_ptr;

void update_local(void) {
  unsigned char local;
  ss_byte_ptr p = (ss_byte_ptr)&local;
  *p = 1;
}
```

An aggregate parameter passed by value has a stack-resident parameter copy.
Its field accesses and aggregate copies stay in AS2, including when the
address is held in a register. Taking its address follows the same rules as
taking the address of an automatic object: use `__seg_ss` to keep an SS-relative
near pointer, or convert to an existing far-pointer type when the segment must
travel with the offset. Passing the address as an ordinary near pointer is
diagnosed.

The preexisting `__near` qualifier also names AS2. A conversion from an
SS-relative pointer to an ordinary 16-bit near pointer is diagnosed, including
implicit conversions such as passing `&local` to a generic near-pointer
parameter or returning/storing it as one. Use `__seg_ss` in interfaces that
remain stack-relative, or use the existing far-pointer qualifier when the
segment must travel with the offset. Converting an SS-relative pointer to an
integer is also rejected because the resulting value cannot identify its
segment.

The flag should be used consistently for all source files in the module. It
adds an `ia16-ss-not-ds` function attribute and an LLVM module flag so that
the mode is visible to IR consumers and incompatible LTO inputs are rejected.
Ordinary DOS builds do not enable this mode and retain their existing
address-space behavior.
