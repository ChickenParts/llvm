# NeXT3.1 image profile: login-panel acceptance

The explicit packed-image profile clears the captured #270 nextimage failure.
It is source compatibility work, not an LLVM code-generation change. Source
WindowServer on the source kernel now displays the retained3.1 login panel,
logo, name/password controls and power/restart controls. Workspace/full desktop
is not accepted.

## Implementation and provenance

The default-off NEXT_ENABLE_NEXT31_IMAGE_PROFILE option selects independently
staged, hash-verified derived product/ipcstream.c and product/windowimage.c.
The helper normalizes validated, exactly representable3057 messages into the
old3053 layout. Archived originals and default behavior remain unchanged.
CMake/Ninja builds the derived product archive; provenance records exact input,
patch, helper and derived hashes, and the maintained linker revalidates them.
README under windowserver/image-protocol documents supported/rejected layouts.

Sender provenance was checked in retained libNeXT_s.C.shlib:
_doBinaryImageBitmap0x602bc68 writes format2 and the image metadata; its caller
__NXDrawBitmapWithFlip0x602be38 traces fields to the public NXDrawBitmap ABI.
Row stride and bits-per-pixel may be normalized/repacked before transmission.
Negative destination height is deliberate flip encoding and is preserved.

Candidate executable SHA256:
`32051290d5135969a5745b9e1070f6665e159643f021597c8f7e9c2bf0e6e361`.
Artifact root: `/mnt/build/llvm/next270-image-profile-20261029/`.
SERVER-INPUTS.json pins the exact partial/final linker argv and inputs. Only the
product archive is replaced; other #267-qualified package archives and original
runtime providers are unchanged. All link-input hashes were verified before
replay. This explicit replay is separate from the historical original-only
link acceptance. Shared compiler stays at its previously qualified binary.

## Verification

- Host fixture initially fails on the exact captured116-byte message with the
  adapter absent, then passes with conversion. Cases include legacy pass-through,
  every truncated length, altered type/layout/format, overflow, nonfinite/zero
  extents, signed rectangle, inline data, OOL data and planar RGB ownership.
- Ninja host check and original-source staging/tamper/symlink tests pass.
- Ninja rebuild of nextws_product and the explicit final link succeed. Existing
  archived-source warnings remain; the host protocol test compiles with Werror.
- Existing manifest, approved-repair, staging, PS.VM bundle, link and provenance
  regression target passes. Its synthetic link-failure messages are expected
  negative cases, not failed tests.
- Fresh headless guest child of the stopped capacity280 image installs the
  candidate by TFTP, verifies cmp, and resumes multiuser startup. Read-only
  stopped-image export matches the candidate executable hash.
- First-session candidate-boot.log is isolated from the last source-kernel boot
  marker, not merely a delta against an older exported parent log. It has zero
  nextimage/invalidid/dictfull errors and three explicit nxsetgray undefined
  messages. Repeated-message counts are not expanded into invented totals.
- A second startup arms external breakpoints before leaving the maintenance
  shell. PROFILE-TRACE.json captures normalizer result1, then tag2 lookup with
  a populated cell owned by the same context2828152. The normalized message ID
  is3053, size100, original OOL address/length preserved. Breakpoints are removed
  and debugger detaches. confirmed-login.png records the resulting login panel.

The first late-armed trace missed startup and was terminated with the owned VM;
its disconnect is not evidence of a server failure. The second trace is the
valid startup receipt. Both guest runs and read-only exporters are stopped.

## Remaining acceptance

The source server logs undefined nxsetgray during retained UI drawing/text entry.
This independent compatibility gap is tracked in #271; no guessed alias is added.
A normal root/empty-password attempt is rejected. The user does not know the
credentials; next acceptance work will provision a temporary test account in
another disposable child, preserving existing accounts and the base image. Visible text-field
updates are not proof of successful login or Workspace launch. #98/#97 remain
open for that larger acceptance. NeXTdimension/audio and older optional-cache
boot-profile limitations remain separate.

The profile deliberately rejects extra row/pixel padding, OneIsBlack grayscale
and mixed channel ownership because the archived renderer/cleanup cannot
represent them as-is. Generic malformed-message OOL disposal and the existing
duplicate-tag lifetime issue are not repaired. #270's observed packed-login
message is accepted; broader image-protocol coverage remains a limitation of
the explicit profile, not a claim of complete3.1 WindowServer compatibility.

### Disposable account follow-up

After the user confirmed the existing credentials are unknown, a separate child
`/mnt/build/llvm/next270-desktop-account-20261029/` was created from the stopped
image-profile disk. It provisions only llvmguest (UID23082, GID20), a home, and
a fixture credential, in NetInfo and the fallback account database. NetInfo-only
creation was not visible to the retained passwd tool with lookupd disabled;
the fallback record and original mkpasswd database rebuild are therefore explicit
parts of this fixture. No archived source change or existing password reset.

A stopped-image read-only check proves every previous flat account record is
preserved byte-for-byte, exactly one new record exists, and its DES credential
matches the local fixture generator. ACCOUNT-RECEIPT.json records these results
without exposing existing password fields. This is database provisioning, not
a claim that GUI authentication passed. GUI attempts remain at the login panel;
the exported session logs record a failed llvmguest attempt and many nxsetgray
undefined errors during field updates. A later Tab-separated entry produced no
positive authentication/Workspace evidence. Continue #271 and instrument the
actual login path before inferring another account or compiler defect.

The disposable account guest and all diagnostic exporters are stopped. The
original capacity/image acceptance parent disks remain unchanged.
