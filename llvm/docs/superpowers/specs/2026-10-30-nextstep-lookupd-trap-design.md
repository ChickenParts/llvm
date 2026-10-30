# NeXTSTEP lookupd-port Mach trap design

## Goal

Restore the NeXTSTEP 3.1 lookupd-port ABI in the maintained source-built
mk-108.1 kernel so original libsys can register and query lookupd through Mach
trap 35. Preserve the archived mk-108.1 source tree byte-for-byte and keep the
repair explicit and auditable.

This work implements [ChickenParts/llvm#275](https://github.com/ChickenParts/llvm/issues/275).
It does not close the separate first-abnormal-trap and panic investigation in
[ChickenParts/llvm#272](https://github.com/ChickenParts/llvm/issues/272).

## Proven failure

A fresh child of the accepted #271 disk was booted headless with
`bsd mach.fix -s`, proving that the source-built kernel was active. A read-only
RSP trace of loginwindow captured the following sequence:

- `getpwnam("llvmguest")` entered from loginwindow caller `0x00008b94`.
- `__lu_running` returned true while cached `__lu_port` was `4`.
- `getpwnam` returned null without entering `__old_getpwnam`.

The source mk-108.1 `mach_trap_table` maps entry 35 to `kern_invalid`, whose
return value is `KERN_INVALID_ARGUMENT` (`4`). Original libsys caches that
nonzero result. On a later lookup, `port_valid(4)` succeeds because `4` is also
a live port name in the process, so libsys incorrectly selects lookupd instead
of its flat-file fallback.

The retained NeXTSTEP 3.1 kernel oracle maps entry 35 to `__lookupd_port` with
one argument. Its disassembly establishes both the registration and query
paths. The diagnostic trace and oracle listing are retained outside the source
tree at:

- `/mnt/build/llvm/next272-auth-path-correct-20261030/GETPWNAM-PATH.jsonl`
- `/home/blanham/projects/NeXT/references/mach-artifacts/mach_kernel.lst`

## Chosen architecture

Add a dedicated Ruby transformation helper beside the existing #212 kernel
source repair. The helper will accept the original `kern/syscall_sw.c`, verify
its exact SHA-256 digest, and write a corrected copy plus a JSON receipt into
the consumer build's `source-fixes` directory. It will make exactly two semantic
changes:

1. Add the lookupd-port storage and trap implementation using the mk-108.1 IPC
   primitives and the behavior established by the retained 3.1 kernel oracle.
2. Replace only Mach trap-table entry 35 with the one-argument lookupd-port
   provider.

The CMake/Ninja overlay will expose this as a default-off option. When enabled,
the RELEASE compile rule for `syscall_sw.o` will consume the generated copy;
all other objects continue to consume their original archived sources. The
kernel image receipt will include both the corrected source and its repair
receipt.

The generated implementation will preserve these observable semantics:

- A nonzero argument is a registration request. Only a superuser may register.
- Registration translates the caller's port name to a kernel port, retains the
  installed port, releases the previously installed port, and returns the
  caller's port name on success or `PORT_NULL` on failure.
- A zero argument is a query. It returns a name for the installed port in the
  calling task, or `PORT_NULL` when no port is installed.
- Query copyout retains the globally installed kernel-port reference.
- The table entry advertises exactly one argument, matching the 3.1 kernel.

No libsys, password database, account, QEMU, or archived-source behavior will
be changed to hide a missing kernel interface.

## Rejected alternatives

Adding a new standalone kernel object would require changing the selected
RELEASE object graph and final-link ordering for behavior that the original
kernel kept in the trap-table translation unit. That creates unnecessary link
and provenance changes.

Changing libsys to reject cached value `4` or force flat-file lookup would make
login work around the kernel defect while leaving lookupd registration and
other consumers broken. It is unsuitable as the maintained repair.

Patching the guest account or authentication path would not restore the ABI and
would invalidate the acceptance test.

## Validation

The helper test will run before implementation and initially fail because the
transformer and CMake option do not exist. Its passing form will prove:

- the original archived input digest is required;
- the archived input remains unchanged;
- the generated source contains exactly one trap implementation and exactly
  one entry-35 replacement;
- unrelated or already modified inputs are rejected;
- the receipt records issue, original digest, corrected digest, and bounded
  change description.

An isolated CMake/Ninja build will then enable the repair and build
`syscall_sw.o` and the complete RELEASE kernel image. Static checks will verify
the trap-table entry, argument count, symbols, image structure, and receipt.
The existing kernel image validator and relevant overlay tests must remain
green.

Guest acceptance will use a new hash-pinned disk child and headless QEMU. It
will boot the candidate with `bsd mach.fix -s`, enter multiuser mode, and trace
loginwindow's actual account lookup. Acceptance requires that the cached
`__lu_port == 4` false-positive route is gone. The real `llvmguest` login must
reach the desktop, or the run must preserve and report the next independent
boundary without claiming login completion.

After the authentication boundary advances, the first-abnormal-trap capture
from #272 will be repeated. A trap-35 fix alone does not establish closure of
the later emulator panic.

## Integration

Implementation stays on `work/issue275-next-lookupd-trap-20261030`. Each tested
commit is pushed immediately. Once validation passes, the branch is rebased
onto the current `github/metachicken`, revalidated, and then `metachicken` is
advanced by rebase/fast-forward only. The shared compiler build needs no rebuild
unless compiler sources change; the maintained kernel consumer build will use
the already qualified shared toolchain.
