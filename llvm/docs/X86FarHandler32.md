# i386 far-return C handler

`[[clang::x86_far_handler32]]` declares a freestanding i386 ELF function that
is entered at CPL3 with a genuine, same-privilege 32-bit far-return frame at
`SS:ESP`. Its C type is foreign-only: Clang permits taking the function's
address as data, but rejects calling it through a C function call, including
through a cast. The caller must enter it with a real 32-bit `LCALL` or with an
`IRETD` that leaves the same eight-byte far frame at the handler's stack.

The handler has the ordinary `void (void)` signature and an ordinary C body.
Clang emits the normal i386 callee-saved-register prologue and epilogue, keeps
a 32-bit frame pointer, realigns the private C stack to the selected target's
normal C call boundary before near helper calls, and lowers every normal
return to `LRETL`. EBP is anchored before stack realignment, so the handler's
frame offsets remain fixed. The incoming far frame must be four-byte-aligned,
and the caller must provide a valid writable stack below it for the saved EBP,
aligned C frame, and helper calls. The function must not be variadic,
`noreturn`, inlined, naked, or contain inline assembly. It cannot use unwind
tables. The handler and any callees must return normally; a nonlocal exit such
as `longjmp` that abandons the live far frame is outside the contract.

At entry, the far return frame contains a 32-bit return EIP at `SS:ESP + 0`
and a padded CS slot at `SS:ESP + 4`. The standard prologue pushes the caller's
EBP, then sets EBP to this saved value before aligning ESP. Consequently
`__builtin_frame_address(0)` is four bytes below the incoming ESP, and the
original frame and following image appear at these offsets from the returned
frame address:

| Offset | Contents |
| --- | --- |
| `frame[0]` | saved EBP |
| `frame[1]` | far return EIP |
| `frame[2]` | padded CS slot |
| `frame[3]` | first dword of the following DPMI image |

The handler may read or edit that image through an explicit SS-address-space
pointer. This also works when client DS and SS have different bases:

```c
typedef volatile unsigned
    __attribute__((address_space(258))) *ss_u32_ptr;

[[clang::x86_far_handler32]] void handler(void) {
  ss_u32_ptr frame = (ss_u32_ptr)__builtin_frame_address(0);
  frame[6] &= ~0x100u;
}
```

Ordinary i386 C pointers to stack storage still require compatible DS and SS
bases, as in the normal flat i386 ABI. Use the SS-address-space pointer for
the saved frame when those bases differ. The caller must leave writable stack
space below the incoming ESP for the saved EBP, handler locals, stack
realignment, and near helper calls. The frame itself must remain readable and
writable until the handler returns.

The ordinary C ABI applies inside the handler: callee-saved GPRs are restored,
while caller-saved GPRs, arithmetic flags, and DF are unspecified. The stack
realignment may change arithmetic flags. Compiler code does not modify segment
registers or IF. No stronger register or flag preservation is implied; the
DPMI host can restore client state from its separate saved image. Disable
unwind tables for this entry.

Clang's CodeGen tests verify the frame pointer, explicit SS accesses, a near
helper call, and `LRETL` at `-O0`, `-O2`, and `-Oz`. A separate CPL3 runtime
oracle verifies real `LCALL` and `IRETD` entry paths.
