# NeXT 3.1 packed-image compatibility implementation plan

User authorization: implement the diagnosed compatibility repair, preserving
archived originals. The root-cause note describes the captured failure and
rejected ID-only alternative. This is a bounded source profile, not a compiler
flag or general replacement of the interpreter.

1. Confirm sender field provenance against retained libNeXT's
   _doBinaryImageBitmap and __NXDrawBitmapWithFlip. Decode the envelope and
   support its observed value1 explicitly; do not invent broader semantics.
2. Add a test-first, portable in-place normalizer for representable3057 packets.
   Verify the captured116-byte image, inline/outlined/multiplane data, signed
   destination height, and malformed/truncated/unsupported inputs. Invalid
   packets remain unmodified. Preserve old3053 bytes and behavior.
3. Normalize only tightly packed sample layouts, with matching row stride and
   pixel width, default polarity (OneIsWhite gray/RGB/CMYK), finite nonzero
   destination extents, and uniform channel allocation kind/length. Reject
   other valid newer layouts explicitly rather than silently drawing them wrong.
   Validate lengths and overflow before rewriting. Move the newer body down16
   bytes, restore the legacy descriptor/count/ID/size, preserving inline bytes
   or OOL pointers. Existing receiver/drawing/cleanup retain ownership.
4. Stage verified derived product/ipcstream.c and windowimage.c plus helper in
   a separate build directory. Route3057 to the receiver, normalize before old
   validation, preserve3053 handling. Do not touch archived sources. Retain the
   preexisting rejection cleanup contract; generic malformed Mach-message OOL
   disposal is not claimed by this bounded adapter.
5. Add explicit default-off CMake profile configuration and provenance. Rebuild
   the affected product objects through Ninja, then relink the qualified server
   with unchanged runtime providers. Record derived inputs and executable hashes.
6. Test a fresh headless guest child with capacity280 and candidate server.
   Confirm message receipt/queueing and progress past nextimage, then inspect
   login/desktop visually and logs. Any next independent blocker stays visible.
7. Review, commit/push every commit, rebase integration, update coordination
   issues. Stop owned QEMU/exporter processes. Do not call full desktop accepted
   without pixels and an interactive session.

Execution result: see 2026-10-29-next270-image-profile-acceptance.md. Steps1-7
completed for the bounded packed-message repair. Full authenticated desktop
acceptance remains under #98, with nxsetgray tracked separately in #271.
