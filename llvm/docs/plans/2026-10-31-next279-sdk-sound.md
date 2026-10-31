# Retained SDK sound interoperability investigation

Issue #279 remains open. This investigation locates the stalled call and the
protocol difference; it does not establish a compatible repair or a passing
SDK playback test. Original source files, SDK libraries and accepted parent
images were not modified.

## Pinned inputs and reproduction

The public-API `sound265-low-sdk` fixture (SHA-256
`45b74be4c0302b8e4aa15ff8e3584c9c783a60189caca909ea69d10db900d390`)
was previously compiled with LLVM revision `dc066c0237d4` and the 3.1 SDK.
It links the SDK `libsys_s.a` (SHA-256
`eb1633fe1680453f0051982faff0430b4abff0c76ab5b2f4b578a6e74a15d9ad`)
and loads the retained fixed-VM library (SHA-256
`d3bdf5a56af31d98936b7d8a3501c6fd75b3e10c27976e6c91a9a6e887283ebb`).
The fixture source SHA-256 is
`754f1a91fdcc07245478cc257af7e83c9d5fef45b3c66227c95e80c2a7f91b98`.
The source-kernel child booted `mach.final278` (SHA-256
`0cc5c9871729f91aa72383a0a77794b93544e97c1776cba8c6e7a610345a2a44`),
with the accepted #268 server and VM on its parent. The retained-kernel
control booted Mach 3.1 `mach_kernel` (SHA-256
`5e226380df0ba887f2308c3103f24199489c46d5110d568f933eddac28fc58a4`).
Both used QEMU SHA-256
`f5065c5164d037d44985cd0ccd59afbcfbb7cfd1d6dd74cefce23d17ac9fa226`.
Both were fresh disposable children of cleanly halted parents; the fixture
waited for bootstrap publication of `sound` before execution. The library
hash was verified from both stopped children.

In the source child, the fixture read its sound and `SNDAcquire` returned
zero; it then entered `snddriver_stream_setup` without returning. The actual
SDK `snddriver_get_stream` RPC returned zero, reply ID 304, and stream port
13; the SDK passed port 13 to `snddriver_stream_ndma`. A separate trace
observed the resulting 56-byte stream message at the actual SDK RPC call and
at entry to the kernel stream handler. The SDK message includes a typed port
at offsets 32–39 followed by the NDMA component. The received port was
translated by IPC. The source handler did not return, nor did the SDK RPC.
The earlier separate wire probe's invalid port does not describe this call.

The archived `mk-108.1/nextdev/snd_msgs.h` defines the old stream header as
32 bytes; the original `sound-33/snddriver_client.c` constructs that format.
The older source handler interprets the next word as the first component and
finds an unknown type. Its first pass sets `SND_BAD_MSG`; the error-cleanup
pass encounters the same unknown component. Its default case only asserts,
so with assertions disabled it neither advances nor exits. Two independent
live CPU samples were in this cleanup loop. This explains the observed hang;
it is not evidence of a compiler miscompile.

The retained 3.1 kernel's disassembly reads the port at offset 36, searches a
direction-specific owner list with `snd_get_owner`, rejects a missing owner
with status 107, and starts processing components at offset 40. Its semantics
are therefore more than padding: ignoring the extra field would bypass an
owner check. The old source keeps singleton ownership state, whereas the
retained binary has owner lists. The precise lifetime and access semantics
must be established before designing a compatibility profile.

The retained control published `sound` but `SNDAcquire` returned 31
(`SND_ERR_CANNOT_ACCESS`) and the probe exited 4. A second trace showed
SDK initialization and port status succeeded; the retained kernel returned
105 from the output-owner request because its `__NXAudioSndoutDevice` was
null. The audio function pointers still pointed to `_snd_audio_not_loaded`.
The symbolic `SND_PORT_BUSY` status does not establish an occupied owner in
this case. `/dev/snd*` was absent;
the startup console reported that WindowServer could not load its display
driver. Thus this first control did not match device state.

A fresh retained child explicitly loaded the original `audio_reloc` (SHA-256
`44901ea2d521b1edd4f1e404c6d1b289e73ddc5598225f9c6e4d98e09f6c54fa`)
through `kl_util`; the loader reported both audio ports and success. The same
SDK fixture then returned zero for acquire, setup, write and release, and
exited zero. The actual SDK NDMA RPC and retained handler returned zero and
100 respectively. This supplies a successful setup comparison with the sound
device active in each kernel. The low-level fixture releases immediately, and
the host audio backend was disabled: it does not prove playback completion,
callbacks, or a PCM match.

A second fresh retained child loaded the same original driver and ran the
higher-level SDK fixture with an explicit WAV backend. The missing-file check,
start, exactly one begin/end callback, wait, `SNDFree`, and process exit all
succeeded; the fixture then halted the guest cleanly. The captured WAV contains
the entire expected 44,096-byte PCM sequence at aligned payload offset 62,720.
The fixture is `d9ec9eebd79188179e70b7456696c51e2ddc6ac2bb6c1b0f0dd68f0c1c5869a7`,
the sound input is `61842eb7be1752f50f06d3c729cb3d0c48d8cc572031580330eb77bd79123c8a`,
and WAV is `53fb3a6e88da96bf874c05a996f0cd1c378c8390b8dc9b1b298537daa327e93a`.
The stopped-disk receipt in `next279-sdk-sound-20261031-pcm` is
`1a2ba4bcb4b605d7a99f9aa0db04eaf3075c7f9c41cd67430ec4e27bbdfe7bdb`;
its `verify.rb` checked the fixture markers, sound header, full aligned PCM
sequence and unchanged-disk receipt. This is a retained-kernel control, not a
source-kernel compatibility pass.

## Evidence and next gates

Evidence directories are `next279-sdk-sound-20261031-rpc`,
`next279-sdk-sound-20261031-retained`, `next279-sdk-sound-20261031-acquire`,
and `next279-sdk-sound-20261031-audio`. The driver-qualified retained
stopped-disk receipt SHA-256 is
`5105d36ddc9bc746392244fb49f0eb9ab803fab029530c228ed2de99b301bbd7`; its
trace SHA-256 is
`a4bb51c7be2ce94a48a1c71c8aed3f5747b39d1fe6d734ffffc3f13ee01003fc`.
The first two read-only stopped-disk receipts
have SHA-256 respectively
`81c13fa80c5965a3eec8b1cbbe6dcaed553bd8c04d911e3e1cc361ac7fc085ca` and
`c8b0af040395c8a0fbeaf08a5a10581298d87423bbc56ad4ef26f0e809d23969`.
The source `trace.log` SHA-256 is
`53f9d4e4bb9972caf92d318a6fae371673e239eacc599b1eb7e10ba66029b3e5`;
`stall-regs.txt` is
`b633b5d13be640d9ddeaf0111010fc19a31f78b93be5d2e8da4d732c71c69fd4`.
The original kernel `snd_server.c` SHA-256 is
`029b6063478f95b81670d1cb2b700b0cb72a2227ba0f1e3e06c619b943c2acf5`;
its `snd_msgs.h` is
`37899961ef5fa120c78720e84cb48b5e3ab7ba7beb8b8f80161e8a989d3ba618`.

A minimal candidate for the separate spin is to add `size = 0;` after
`ASSERT(0)` in the default arm of the error-cleanup loop. Control would then
reach the existing `return error` and the server's existing illegal-message
reply. A regression must send a malformed stream component, observe the
existing error reply, and show that a later valid request is serviced. This
alone is not a compatibility fix: cleanup and rights for any unparsed trailing
data still need analysis. No patch is proposed as safe yet.

1. Extend the retained control to simultaneous owners and ownership error
   paths; verify device and service state for each comparison.
2. Establish owner validation, notification and right lifetimes on the 3.1
   path, including missing/wrong owner and release behavior, and compare the
   old source's ownership model. Design a default-off, hash-verified source
   profile only after these semantics are understood and independently reviewed.
3. Design malformed-message cleanup that terminates and preserves resources;
   verify the existing error reply without claiming SDK interoperability.
4. On a separately validated candidate, exercise old and new message formats,
   setup, playback, callbacks, completion, release and PCM matching. Repeat on
   the final qualified kernel/server/VM cohort before acceptance.

## Compatibility design to review before implementation

The retained binary supplies a stronger constraint than a header adjustment.
When the first sound-output owner is registered it creates shared output stream
ports; it adds distinct owners to a list and the stream handler looks up the
owner in the message. The resulting owner record supplies the particular stream.
On owner-port death, `snd_port_gone` removes that owner's stream and record;
shared output ports are deallocated only when the output-owner list is empty.
The old kernel instead has singleton `sndoutowner` and `sndinowner` fields and
shared device queues. A profile that validates only against those singleton
fields would change the retained binary's multi-owner behavior.

A full, default-off source repair profile would need to:

- Pin every modified original source/header and apply checked overlays only in
  a disposable build tree. Leave the normal original profile unchanged.
- Decode legacy and 3.1 stream-message layouts separately, validate all type
  descriptors and lengths before accessing fields, and account for any further
  component-layout differences. Preserve the old client's byte format.
- Model direction-specific owner records and their streams, as well as shared
  stream-port creation, notification, release and last-owner teardown. Define
  how legacy singleton negotiation interacts with newer multiple owners without
  silently granting, revoking or redirecting another client's access.
- Track rights and out-of-line memory across success, failure, malformed
  messages, owner death and port teardown. The sound loop receives messages
  directly; `msg_copyout` transfers rights and out-of-line memory to the sound
  task and frees the kernel message before successful receive returns. The
  kernel's `msg_destroy` accepts an undelivered kernel message, so it is not a
  drop-in destructor for the server's received frame. Issue #281 tracks the
  independent malformed-component cleanup problem.
- Establish a 3.1 baseline for multiple simultaneous owners and invalid or
  released owners using original public interfaces and a loaded original audio
  driver. Compare results, ownership lifetimes and cleanup in the candidate;
  run both legacy source-provider and SDK playback through completion, release,
  and PCM capture. Include error paths and repeat against the qualified final
  kernel/server/VM cohort.

These are design gates, not a reviewed implementation. The retained binary
has not yet been completely reverse-engineered for all stream and ownership
operations, so no exact patch or equivalence claim follows from this outline.

The sound task sets `kernel_ipc_space` false, so received port fields are
sound-task names. Copyout can merge a received name with an existing right;
`port_deallocate` operates on the task's right, not an independent per-message
user reference. A generic cleanup that blindly deallocates every encountered
port could invalidate an owner or region already using the same name. The
archived `cmds-42/usr.etc/mach_init/bootstrap.c` has a received-message cleanup
example, but it cannot be copied as-is: it does not round inline lengths to
four bytes, and decrements the port count while walking before reusing it for
out-of-line deallocation. A sound-specific design must use checked descriptor
lengths, the IPC copyout alignment rule, and explicit ownership accounting;
regions already transferred to a queue remain owned by the stream machinery.
IPC copyin skips body translation when the incoming message is simple and may
recompute this flag, so apparent descriptors in a simple body do not by
themselves establish transferred resources. The reply port is handled
separately. The source's RECORD_DATA validation also includes variable filename
length whereas its later walks advance by the fixed structure size; a sound
component walk cannot infer a reliable boundary after an unknown component.

A retained 3.1 two-process control exercised that owner distinction through
the public SDK. Each process acquired output before writing its own readiness
barrier; neither could release until it saw the other's barrier. The first
then released and wrote a release barrier. Only after that did the second call
`snddriver_stream_setup` and release. Both acquisitions and releases, and the
second setup, returned zero; both processes exited zero and the child halted
cleanly. Port names printed by the two processes are task-local and do not
establish identity across tasks. The executable SHA-256 is
`806d732935eea94f6c691356ab3ad345fd30c3f07940c1d4505346428a9b4bad`;
the stopped-disk receipt in `next279-sdk-sound-20261031-ownerlife` is
`004c7f7d1219a3c3b623dc82d63d784e801bdc8b7877861d9822a8974ce8eb1a`.
The fixture and guest runner are checked in as
`llvm/utils/nextstep/original/sound-sdk-owner-control.c` and
`sound-sdk-owner-control-run.sh`. The fixture was built at O0 with clang
revision `52dbf1b91dcd27ba938fe00d4fdda5061ca29fe0` against the retained SDK.
The control demonstrates survival after a peer's release, not simultaneous
playback, owner death, or invalid-owner error behavior.

A separate fresh retained control used the same two-client barrier, but the
first client exited with `_exit` without calling `SNDRelease`. The guest shell
waited for that process to exit before releasing the second client's barrier;
the second then set up its stream and released successfully. Both processes
exited zero and the guest halted cleanly. The checked-in
`sound-sdk-owner-exit.c` and `sound-sdk-owner-exit-run.sh` are the exercised
fixture and runner. The fixture binary SHA-256 is
`518a3baacf45136c52dec4c792d9fc5a1f89ffc7204c9c3a7b2459eb216cff0a`;
the stopped-disk receipt in `next279-sdk-sound-20261031-ownerdeath` is
`a949f80c9be2c7d8f67d0bfc83cfbee4c69359568f8da56ec6f86418509e823c`.
This demonstrates that a surviving owner can continue after a peer exits; it
does not by itself prove when the dead owner's kernel resources were reclaimed.
