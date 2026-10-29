# Login nextimage failure: image protocol version mismatch

The immediate #270 invalidid is explained by the archived server rejecting the
newer client's image-message ID. This is an observed protocol incompatibility;
no LLVM miscompile is needed to explain the captured failure. Full desktop
acceptance remains open under #98.

## Runtime evidence

The capacity280 disposable guest keeps the unchanged #267-qualified source
server and source kernel. External execute breakpoints observe IPCFillBuf
immediately after PSYield, ReceiveNextImage entry, and MarkNextImage entry.
No guest instruction, register value, message or source is patched. Helpers
remove breakpoints and detach after the first MarkNextImage observation.
The code fingerprint filters foreign address spaces; it is not a process ID.

Evidence is retained in
`/mnt/build/llvm/next269-capacity280-20261029/`:

- `IPC-TRACE-first.json`: incoming headers and requested tag.
- `IPC-TRACE.json`: independent repeat with complete incoming image payload.
- `trace-ipc.rb`, `rsp.rb`: diagnostic helpers.
- `IMAGE-TRACE.json`: preceding lookup/list capture.

In both IPC observations, the active context is 2828152. An incoming message
with ID3057, size116 and tag2 precedes the stream data invoking nextimage.
MarkNextImage then receives tag2 in the same context with imageMessageList=0.
ReceiveNextImage is not entered during either observation interval. These are
late-session observations, not claims about every message since process startup.

## Source and generated-code agreement

Archived product/ipcstream.h defines NEXTIMAGE_ID=3053 and LAST_MESSAGE_ID=3056.
IPCFillBuf in product/ipcstream.c first dispatches3053 to ReceiveNextImage; for
other IDs it accepts only the existing stream range through3056. ID3057 is
therefore discarded and the loop yields for the next message. The unchanged
server disassembly agrees: after PSYield returns at0xb0d6, it compares the
header's ID at offset20 against3053 at0xb0de, and calls ReceiveNextImage at
0xb0f2 only on that match. MarkNextImage at0x12330 subsequently fails its
FindImageMessage(tag,1) lookup and raises invalidid.

This directly connects the missing queued tag to the rejected incoming message,
rather than a window-ID problem, context ownership mismatch, or the separate
static duplicate-tag lifetime hazard.

## Payload layout also differs

The captured ID3057 message is not byte-compatible with the archived ImageMessage:

| Offset | Captured contents |
| --- | --- |
| 20 | message ID3057 |
| 24 | short inline integer32 descriptor, count2 |
| 28 | image tag2 |
| 32 | value1 |
| 36 | second short inline integer32 descriptor, count10 |
| 40..76 | integers2,256,242,1,2,1,0,1,64,2 |
| 80 | short inline real32 descriptor, count4 |
| 84..96 | floats0,242,256,-242 |
| 100..112 | long byte descriptor, length15488, out-of-line address0x2d3e7c |

The archived receiver instead expects one nine-integer descriptor at24 and a
four-real descriptor at64. Merely recognizing3057 would not make its validation
or field interpretation correct. The later fields' precise semantics still need
confirmation from the client implementation or independent probes. The values
suggest stride/pixel-layout metadata, but that inference is not an implemented
mapping.

## Next bounded repair

Document and validate the3057 schema first, including row layout, pixel depth,
color space, out-of-line ownership and negative destination height semantics.
Then add an explicit source compatibility profile preserving3053 handling and
archived originals. Test malformed packets and a controlled image before full
login/desktop acceptance. Do not suppress invalidid or rewrite only the ID.
The user has authorized source repairs after root-cause investigation; no source
repair for this protocol has yet been implemented or qualified.

The shared compiler is unchanged. Server SHA256 remains
`db57d3b611cf62d00869bfe0cab43fba87ac648b903a51a95ce314301d23cf5a`.
