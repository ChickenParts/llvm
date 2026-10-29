# Original DPS client and visible rendering acceptance

The LLVM-built original WindowServer now interoperates with retained pft and
original fixed-VM frameworks to create a DPS context, exchange interpreter
output and visibly render a retained window. No compiler change or shared
toolchain relink was needed for this acceptance step. Archived NeXT source,
assembly, headers and PostScript remain unchanged; test fixtures are independent.

Server SHA256 remains
`db57d3b611cf62d00869bfe0cab43fba87ac648b903a51a95ce314301d23cf5a`.
The accepted source-kernel/VM and pinned headless QEMU are the #267 inputs.
Each run used a fresh disposable child, original nmserver started as prescribed
by installed rc, private ownership records and read-only stopped-image exports.

## Evidence progression

- `next98-dps-client-20261028`: fixed startup delay plus default pft selection
  fails to connect; server stays alive. This establishes no compiler defect.
- `next98-dps-client-explicit-20261028`: condition-based successful name lookup
  and explicit public-name/local-host selection connect. External code-verified
  checkpoints observe request message 1000, NSCreatePS and CreateIPCStreams.
  The client receives the drawing-command marker and exits zero on normal EOF;
  all three server/client liveness samples pass. No visible-pixel claim follows
  from those markers alone.
- `next98-dps-client-flush-20261028`: an initial stdin newline triggers the
  original pft flush path. Output includes `[100 100 320 240]`, command marker
  and normal-EOF exit zero. Gray screenshots without confirmed context lifetime
  do not establish a rendering bug: EOF destroys the context and its windows.
- `next98-dps-client-hold-20261028`: stdin stays open while the original client
  reports bounds and repeated markers. All three server/client liveness probes
  pass and `CLIENT_HELD_FOR_REVIEW` is exported. A full-resolution screenshot
  visibly contains the expected white window and three black bars. This held
  run is stopped by its owner; normal client exit belongs to the separate controls.

## Pixel and input identities

Held framebuffer is 1120 by 832. Window rectangle x=100..419/y=492..731 contains
28,800 black and 48,000 white pixels, exactly matching three 80-wide bars with
heights 180/120/60 in a 320 by 240 white window. Independent sample pixels verify
each bar is (0,0,0), window white is (255,255,255), and desktop is (85,85,85).
Screenshot SHA256:
`c1a40b2e49aa6cbb50b7d6e543c1b361ddd7f9694cf517cfbe80e7084ede8475`.
No image pixels were edited; measurements read the QMP screendump.

Retained installed dependencies, not newly source-built in these tests:

- pft: `6c0bb187add1641e566db5bc61a65d4116a40ebd936617404236124eb7b83438`
- libNeXT_s.C.shlib: `a6e14672b2840507b6290c8d7dd6ac218134c0da4a67f40172babbd527ef4dd1`
- libsys_s.B.shlib: `d3bdf5a56af31d98936b7d8a3501c6fd75b3e10c27976e6c91a9a6e887283ebb`

The held client's exact script and PostScript are checked in beside the earlier
listener probe. Exported payload bytes match the transferred host inputs.
Artifacts above are below `/mnt/build/llvm/`; launch pins, screenshots,
context trace, client/server logs, status, pixel measurements and extraction
receipts are retained. Independent fixture review confirms the window type,
ordering and coordinates match original source semantics, and warns against
interpreting post-EOF screenshots as failures. All owned guests/exporters were
stopped and host-visible cleanup verified.

This accepts minimal original-client DPS connection, bidirectional command
execution, window creation/order and visible monochrome rectangle rendering.
Wider window lifecycle, client behavior, text/fonts, graphics, input events
(#147), representative applications and full desktop remain #98 acceptance work.
The same optional NeXTdimension warnings remain #266; no driver acceptance is
implied. Generic source-built client/framework coverage remains separate work.
