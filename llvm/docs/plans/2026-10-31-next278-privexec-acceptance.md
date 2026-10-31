# NeXTSTEP privexec acceptance fixtures

Use a standalone source-runtime-linked driver and a tiny trap bridge. Exercise
set/clear transitions, parent preservation, independent fork and the actual
vfork syscall, sequential exited child reuse, and flag persistence across exec.
A child sets its own flag before exit; a subsequent child must start clear.
The kernel must independently show slot reuse before treating that observation
as proof of recycled-slot behavior.

For the security boundary, run each case in an isolated worker: allocate an
exception port, set it as the worker's own exception port and fork. The child
inherits that port, whose receiver remains the worker. Vary the worker's
effective UID (root/non-root) and privexec bit (clear/set). The child drops to
a non-root UID and executes the same fixture installed as an explicit root
setuid test binary. The new image reports its effective UID through its exit
status. A root receiver with the flag is the only matrix case that should
allow the child's setuid exec. Check each syscall and wait status; failures are
infrastructure failures rather than policy results. Do not modify the
original operating system or consumer sources.

Compile with the pinned M68k tools and source-built runtime archive receipt;
compare independently on a retained 3.1 kernel and the candidate kernel in
separate disposable guests, with matching executable hashes. Capture kernel,
fixture, install mode/owner, full per-case statuses and stopped-image extraction
receipts. Reap each guest and exporter. Distinguish unexecuted or unproven cases
from passing results; successful checks do not imply a desktop window.

Run a second four-case matrix for send rights independently of the exception
port. Clear the worker's exception port before fork. The worker holds the
child's task port, obtained while still root, then changes its effective UID
when the non-root case requires it and releases the waiting child through a
pipe. The right remains held across the child's setuid exec. This probes the
separate `port_secure` path; the exception-port matrix alone does not cover it.

The retained `task_by_unix_pid` additionally sets the root caller's privexec
bit on successful lookup. The send-right setup checks that return state, then
sets the requested matrix state before allowing the child to continue. This
side effect is a separate acceptance requirement; a nonzero port name alone
does not establish a valid right, so the fixture verifies the resolved PID.

Lookup controls include root lookup of a missing PID, a successful non-root
same-UID lookup, and a denied non-root lookup of a root-owned child. The
children use explicit readiness and release pipes. A zombie lookup needs a
separate externally verified stop point before it can be claimed.
