# Sound stream compatibility: bounded implementation contract

Issue #279; architecture approved for a default-off source overlay. This is a
function and data-flow contract, not a claim of completed compatibility. All
listed source paths are relative to archived `NeXTMach/mk-108.1` unless marked
as maintained files. Do not modify the archive or the normal default build.

## Established wire layouts

All offsets are bytes in big-endian m68k messages. A stream message starts
with the 24-byte Mach header, an `INTEGER_32` descriptor at 24 and a data tag
at 28. The pinned source-built `sound-33` fixture's `snd_stream_msg.M` is 32
bytes; its first component begins at 32. The SDK fixed library's constructor
initializes a 40-byte prefix: a typed port descriptor at 32 and owner name at
36; its first component begins at 40. The live SDK NDMA request and retained
handler trace establish these offsets. The host-only
`llvm/utils/nextstep/kernel/sound279-wire-model.rb` checks the observed valid
legacy and SDK NDMA examples; it is neither a general Mach parser nor a kernel
validator.

Both archived `snd_msgs.h` and the SDK constructor disassembly describe these
valid component sizes: PLAY_DATA 40, OPTIONS 24, CONTROL 16 and NDMA 16. Thus
an NDMA request is 48 bytes in the old format and 56 in the SDK format; a
single play plus options request is 96 versus 104. This does not establish
all option semantics or RECORD_DATA filename alignment. The pinned native
fixture and SDK fixed library's NDMA, PLAY_DATA, OPTIONS and CONTROL static
constructor templates compare byte-for-byte; their dynamic argument handling
still requires separate validation. The hash-bound `CONSTRUCTORS.json` receipt
in `next279-sdk-sound-20261031-api` has SHA-256
`c46ef48b43401235d6942eab8cb07e8724ff758ddd24c0a781f264a5a29a4032`. Do not select a format
from `msg_simple`: IPC may recompute it. The next descriptor is integer in a
legacy component and a port in the observed SDK prefix, but an actual decoder
must validate size, message ID and descriptors before using that distinction.
The 3.1 SDK's `snddriver_stream_nsamples` constructor uses a 24-byte
header-only request, so its owner routing and counter semantics require a live
oracle. Do not treat bytes beyond that request as an owner field.

## Source units and required invariants

- `nextdev/snd_var.h`: replace the source singleton device-owner representation
  only in the opt-in profile with direction-specific owner records and explicit
  stream/queue lifetime. Each record needs owner identity, per-owner stream
  state and a reference/drain state. DSP ownership remains independently scoped.
- `nextdev/snd_server.c`, `snd_device_port_msg`: register, look up, reset and
  remove owners; retain shared stream ports until the last owner of that
  direction is gone. `GET_STREAM` is the same wire request for old and new
  clients, so it cannot choose a decoder based on the later stream message.
  Retained 3.1 records are 16-byte list nodes with a port name, stream pointer,
  and links at offsets 0, 4, 8 and 12; stream creation is lazy on `GET_STREAM`.
  A duplicate owner resets its record's stream; reset-owner changes the stored
  port while retaining that stream. `snd_port_gone` removes matching input and
  output records and frees their streams. These are retained-binary static
  observations, not yet a complete alias/right-lifetime oracle. Device absence
  and duplicate/reset/release paths must match observed statuses and ownership.
- `snd_stream_port_msg`: normalize each valid wire message into an explicit
  request containing wire version, owner identity, tag, operation and retained
  references. The 3.1 path looks up the owner in the correct direction before
  stream operations. The old format has no owner field: a shared stream port
  alone does not identify which of several owners sent it. Do not infer an
  owner from the reply port. The mixed-version resolution is an open design
  decision requiring oracle evidence; the approved shared-port architecture
  cannot silently treat one owner as all owners.
- `nextdev/snd_stream.c`, `snd_var.h`, `snd_device.c`: separate logical
  per-owner control/region state from the hardware device queue. The current
  implementation has one `ll_snd_var.dma[direction].sndq`; abort, pause,
  resume, transfer counters, defaults, NDMA and reset act on that queue. Merely
  placing the same queue pointer in several records causes cross-owner effects.
  Define owner-scoped operations and safe serialization/mixing against the
  shared DMA engine, including sample format/rate conversion. The retained
  original `audio_reloc` exports per-stream operations and has `_mix` and
  `audio_mix_buffer`; concurrent PCM behavior is not established by owner
  acquisition alone.
- `snd_port_gone`, reset and NEW_DEVICE: unlink only the affected owner, stop
  and drain its regions, and keep records alive until all DMA descriptors,
  callback work and queue threads release references. Remove shared ports only
  at last-owner teardown. Preserve another owner's controls, counters and
  pending data. Purge the task map only when all input, output and DSP ownership
  is gone; do not globally reset the device for one departing owner.
- `nextdev/snd_link.c` and DSP protocol checks: audit singleton-identity
  comparisons and linked DMA paths. A list membership check alone is not a
  substitute for owner-specific stream behavior. No DSP behavior change is
  accepted without a separate compatible oracle.
- Maintained `llvm/utils/nextstep/kernel`: follow `privexec-fix.rb` staging:
  exact source hashes, default-off option, immutable input archive, explicit
  output receipt, dependency verification, and tests that original builds bypass
  the overlay. The executable artifact and all patched files need identity
  receipts. A profile must fail closed on drift.

## Mixed legacy/new interoperation: unresolved decision

The old SET_OWNER and GET_STREAM operations carry owner ports, but the old
stream message omits the owner. GET_STREAM precedes the message that identifies
the wire version. If multiple owners receive one shared stream port, the old
wire by itself has insufficient information to route an operation to a unique
owner. Candidate designs include kernel-issued per-owner aliases or a clearly
defined conflict rule; either changes observable behavior and requires retained
control, legacy source-provider and mixed-client oracle tests. Do not implement
an alias or conflict rule until those results and their compatibility impact
are reviewed. A bare singleton fallback or source/application client patch is
not acceptable.

## Resource boundaries and regression gates

The sound task uses `kernel_ipc_space = FALSE`. Successful `msg_receive`
transfers typed body rights and out-of-line mappings to the sound task and frees
the in-transit kernel message. `msg_destroy(kmsg)` is therefore not a cleanup
operation for the received frame. Copyout may merge a port name with an existing
right, so blindly deallocating repeated names can invalidate live owners.
Playback mappings transferred to queued regions have moved to stream ownership;
a later parser failure must not free them again. IPC's descriptor walk uses
four-byte alignment, and only a checked walk beginning at the body can identify
later typed resources. See #281 for the independent unknown-component cleanup.

Before enabling any profile: retain fixed-VM SDK setup/playback/PCM control;
retain native source-provider playback; verify concurrent owners, one-owner
release and process exit while another continues; characterize stream controls,
counters, invalid and released owner paths, mixed legacy/new requests, repeated
owner names, in-flight DMA and teardown; verify missing/changed input rejection
and disabled-profile byte identity. Run source and retained controls with
matching actual audio service and device state, and run final acceptance on the
qualified kernel/server/VM cohort. These requirements do not imply that the
current prototype is safe or that the missing oracle results are already known.

## Candidate alias and queue decomposition

The following is a concrete candidate, not an assertion that alias identity is
compatible with retained public APIs. `sound279-alias-model.rb` models only its
single-threaded routing and last-owner state. Its Ruby tests exercise two
owners, stable same-owner aliases, legacy routing, SDK owner mismatch, and
revocation of one alias while another survives, and deferred final teardown
while an in-flight reference remains. They do not model Mach rights, real
synchronization, queue scheduling, duplicate-owner reset, or kernel execution.

1. **Output owner directory and aliases.** Within a default-off overlay, add a
   direction-specific owner record keyed by the kernel's translated port name.
   The record holds its owner right, separate 22/44 endpoint identities, a
   logical stream pointer, state (`LIVE`, `CLOSING`, `DRAINING`, `DEAD`) and a
   reference count. Keep one directory reference while live. Every successful
   endpoint lookup takes a reference, and every queued region and submitted DMA
   descriptor holds the appropriate stream/region reference until completion.
   A new reference cannot be acquired once closing begins. Acquiring a second
   owner must not reset or change the first. Duplicate-owner and reset-owner
   rules follow the retained oracle, including whether existing endpoints remain
   stable and how merged port names are treated.
2. **Routing boundary.** `GET_STREAM(owner, kind)` first validates direction
   membership and returns the stable endpoint for that owner and stream kind;
   an alias-to-record table maps received local endpoint names without applying
   the old `SND_PN_INDEX_MASK` macros to arbitrary allocated names. A legacy
   message resolves the endpoint to its record. A 3.1 message must also carry
   a translated owner equal to that record's owner; otherwise return the
   observed retained error and release only references acquired for this call.
   Keep the original assigned-port routing for internal DSP and linked-stream
   paths until separately qualified. The retained implementation returns
   direction-shared ports, so public Mach-port identity, cross-task port transfer,
   and a call made on a peer's returned port must be compared before this
   candidate can be accepted. Do not substitute aliases in test probes.
3. **Decoder/transaction boundary.** `decode_stream` selects the prefix by
   validating the complete descriptor and bounds at offsets 24 and 32; it
   produces a request with owner, tag and ordered components, with no queue or
   port side effects. An explicit ownership ledger records each received right
   or mapping as borrowed, accepted by a record/region, or still owned by the
   transaction. Only after validation and owner lookup may a `PLAY_DATA` mapping
   be handed to a region; its cleanup responsibility transfers once. Error
   paths must follow #281's descriptor-level accounting rules and cannot rely
   on a raw `msg_destroy` of a received frame. The model does not implement this
   ledger and is not a reference security parser.
4. **Logical stream and hardware arbitration.** Each owner stream keeps its own
   region FIFO, pause/abort/await state, per-stream defaults, transfer counters,
   and completion recipients. A direction engine owns the actual hardware DMA
   descriptors and mixes or schedules ready streams. A control operation visits
   only its selected stream and matching tag; no peer queue is globally paused,
   aborted or reset. The engine takes references before exposing a region to an
   interrupt, and drops them after completion and deferred callbacks. A single
   stream must reproduce the already accepted PCM byte-for-byte. The 3.1 mixing
   formula, rates, gains, clipping, ordering and callback timing need a retained
   oracle before this part is implemented; serializing concurrent audio without
   evidence would not establish parity.
5. **Close/drain.** Owner release or death first removes routing and prevents
   new submissions, then marks that owner's pending work for cancellation and
   drains it through normal completion. A record is freed only after worker,
   callback and DMA references reach zero. The last live owner triggers
   direction-port and device shutdown once, after draining; input/output/DSP
   peers prevent whole-task-map purge. Reset-owner swaps the port identity while
   preserving the stream only when the retained behavior and name-merge rules
   permit it. No operation may wait for DMA or callbacks while holding a lock
   that those completion paths need; exact locking and interrupt priority must
   be reviewed against the original routines before writing code.

The candidate `sound279-queue-model.rb` composes alias routing with an
abstract in-flight event: two owners using the same tag remain isolated under
an owner-scoped abort, and a closed owner remains draining until its held event
completes. This tests an intended invariant only; it is not a mixer, scheduler,
DMA implementation or a retained callback-order oracle.

The three design models can be run with Ninja target
`kernel-sound279-model-tests` in a dedicated kernel-probe build. The next stages
are: obtain the public-API and mixed-wire oracle; decide whether alias identity
is acceptable; capture concurrent retained PCM and controls; specify mixer and
right/reference ownership; only then implement a hash-verified overlay and
run disabled/enabled dependency and provenance checks. A model pass alone must
never enable the profile or be reported as runtime compatibility.

The pinned retained `audio_reloc` SHA-256
`44901ea2d521b1edd4f1e404c6d1b289e73ddc5598225f9c6e4d98e09f6c54fa`
contains `_audio_new_stream`, `_audio_free_stream`, `_audio_mix_buffer`,
`_mix` and `_calc_mix_mode`. The latter's disassembly distinguishes 34 modes
and tests gain values including 0 and 0x8000. This establishes a substantially
richer retained mixer than the old queue interface; it does not establish the
meaning or arithmetic of each mode. In particular, implementing an unverified
integer sum and clip would not be a justified replacement.

## Retained public-API and mixed-wire observation

A fresh retained 3.1 child loaded the original `audio_reloc`, ran the
public-API probes and halted cleanly. Two SDK clients acquired output and set
up streams before either released. Both initial `snddriver_stream_nsamples`
calls returned 0 with value 0; pause and resume returned 0. After the first
client released, the second client's next `snddriver_stream_nsamples` returned
107 and left its output value at -1. Both releases returned 0, as did a second
`SNDRelease` call from each client. The SDK and kernel trace confirms that the
samples request reaching the kernel is the 24-byte header-only message; the
RPC transport returned 0 even when the API returned 107. This is an observed
retained behavior, not proof of why its owner lookup failed or a recommendation
to reproduce a possible defect.

With a third SDK process holding acquired output, the unmodified source-built
`sound-33` low-level client acquired output successfully but its stream setup
returned 107. The retained kernel trace received its 48-byte legacy NDMA stream
message and returned 107; the client exited 5. This establishes rejection for
this mixed-owner case, not every possible legacy message or all combinations of
owners. A deterministic conflict error for ambiguous old-wire requests may be
consistent with this observation, but the kernel's legacy-only behavior and
other mixed cases must be tested before selecting that design. In particular,
this observation does not justify silently serializing 3.1 owners or routing
legacy requests to an arbitrary owner.

Two SDK playback clients also completed with begin/end callbacks and zero
exits, using distinct constant stereo fixtures. WAV capture contains complete
11,024-frame plateaus for 4,096 and 2,048 respectively at distinct,
non-overlapping offsets. The process barriers were before start, so the capture
does not establish overlapping playback or reveal the mix arithmetic. A future
oracle must synchronize after both streams have queued work and demonstrate
actual overlap before using its PCM as a mixer reference.

The read-only stopped-disk receipt in `next279-sdk-sound-20261031-api` is
`f5101e18f9a11628af3d629a3ef0bb92031aaffe49c220525af9c7393203266e`;
its kernel/SDK trace is
`53295fab8fac24573335cf239f831e18454f8fdcdd5c9dea294be7d228a7f5b5`,
WAV is `5f15240d93d874e4247b1b6ac89aac8abe76bcdb1092baadc50d06e1a49be809`,
and checked summary `ORACLE.json` is
`27643660ab062c9000ac536dba35a5e4c14add9b14135066ae2185733b18ce45`.
The guest harness inputs are retained under
`llvm/utils/nextstep/kernel/acceptance/`: `sound-sdk-api-oracle.c`,
`sound-sdk-owner-hold.c`, `sound-sdk-api-oracle-run.sh`,
`sound-sdk-make-tone.rb`, `sound265-low.c` and `sound265-native.c`. The
source-built low-level fixture, fixed-VM SDK fixture, driver and input hashes
are in the receipt. The tracer is observational; no client or library was
patched. All owned guest, debugger and NBD processes were reaped.

## Paused, queued two-stream control

A later fresh retained child loaded the same original audio driver. Two SDK
clients each acquired output, set up a 22.05 kHz stream, paused it, and queued
a constant stereo buffer before marking readiness. Neither resumed until both
readiness files existed. Both pause, queue, resume, reply handling, release,
reply-port deallocation and `SNDFree` calls returned 0; each received one
started and one completed callback, and the guest halted cleanly. The captured
WAV contains adjacent complete 11,024-frame plateaus of 2,048 then 4,096 and
no stereo frame at 6,144. This specific test produced sequential output even
though both buffers had been queued before resumption. It does not establish
that all retained streams serialize, or prove the arithmetic of a genuine
mixed interval. The exercised fixture and runner are
`acceptance/sound-sdk-overlap.c` and `sound-sdk-overlap-run.sh`.

The WAV SHA-256 is
`473d58cbaa2308951259ef39dbdc8d0b5ca9822cc1d1eb9741952ccc2d4babf2`; the
read-only stopped-disk receipt in `next279-sdk-sound-20261031-overlap` is
`b9b15543b4bc2758088c6124958957e75ba027ccc486fd187ff4326f80500fd3`.
The complete PCM observation is
`7d805f4a734526991cdb1e25f53008ae30efad67e415c8d7e13035e9194ecc85`.
All owned guest and NBD processes were reaped.

## Staged owner-lifetime primitive

`kernel/sound279-owner-state.c` and `.h` implement an unlinked owner registry
and reference-drain state, independent of Mach rights and audio queues. The
caller serializes all operations and must hold a borrowed lookup before
unlocking. Close and the last put report `SND279_CLEANUP_READY`, leaving a
name-reserving tombstone until owner cleanup succeeds. The last cleanup sets
a direction teardown gate that blocks registration until teardown succeeds.
Failed cleanup must remain gated or use an explicitly safe rollback. The tests
cover concurrent cleanup records in both completion orders and registration
attempts during cleanup and teardown. The primitive is not a kernel profile.

A direction gate alone cannot protect names shared with the other direction,
DSP, replies or regions. Under a common lifecycle lock, integration must atomically
reserve each name against all new users through the external `port_deallocate`,
then clear the reservation only after success. Likewise, checking both direction
registries and DSP for emptiness must atomically install a global no-new-owner
gate, held through task-map purge. `sound279-lifecycle.c` stages an unlinked
ledger and gates, with host interleaving checks. It distinguishes unregistered
ingress from persistent mapping pins so one owner's release need not wait for
an unrelated pinned owner. Its caller must account for
every user and synchronize registration with receive-time translation: Mach
may already have merged a received right before server dispatch, so blocking
only later ledger registration does not by itself protect an outstanding
`port_deallocate`. Integration needs an ingress barrier spanning copyout to
registration and a wake/drain protocol for a blocking receive, or a different
IPC design that protects rights before copyout. Purge must count every pending
message, transaction, mapping and region, not just owners. The model provides
no ingress mechanism. These races, resource accounting and interrupt locking
must be resolved before use.

## Staged wire decoder

`kernel/sound279-wire-decode.c` is a standalone, side-effect-free decoder of
the observed legacy and SDK stream prefixes and NDMA, play, options and control
components, plus the header-only sample-count request. It rejects unsupported
layouts rather than treating them as a different owner format. It rejects
owner or playback rights/mappings in a received simple message because Mach
did not translate its body. It does not
authorize a sender, handle received rights or mappings, decode record data,
perform cleanup, or connect to a kernel. Its descriptor checks and handling of
received messages need independent review before integration; it is not a
complete Mach message validator.

Ninja targets `kernel-sound279-owner-state-test`,
`kernel-sound279-wire-decode-test` and `kernel-sound279-lifecycle-test` run
host checks and compile freestanding m68k objects. They do not link or boot a kernel. The approved default-off source
profile still requires these reviewed components, matching stream scheduling,
rights and mapping lifetime, stream-port routing, and legacy/SDK acceptance.

## Remaining kernel integration stages

1. Design and independently review an ingress quiesce protocol that covers Mach
   copyout, wakes and drains the sound server's blocking receive, and atomically
   hands each received right or mapping to the ledger or a pinned region. Prove
   progress when a peer owner remains active and safe rollback on failures.
2. Add the hash-verified default-off source overlay. Integrate dual-format
   parsing only with complete received-message resource ownership and cleanup;
   preserve original sources and the existing default kernel profile.
3. Implement per-owner stream state and safe shared-hardware arbitration,
   including DMA-in-flight draining, pause, abort, counters, completion and
   retained mixing behavior. Resolve the ownerless legacy and sample-count
   routing problem without an unverified change to public port identity.
4. Exercise SDK and original-source clients together, independent-owner exit,
   callbacks, bounded playback and cleanup on a fresh child of the current
   accepted kernel cohort. Compare PCM and preserve hash-bound receipts. Only
   then consider this issue fixed.
