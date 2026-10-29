# Fixed NeXTSTEP 3.1 calibrated-color profile

This default-off profile supports the retained AppKit prolog's `nxsetgray` and
`nxsetrgbcolor` calls. It is not general PostScript Level 2 or arbitrary CIE/CRD
support. Archived source files remain unchanged; hash-pinned patches are applied
to a separate derived directory only when
`NEXT_ENABLE_NEXT31_CALIBRATED_COLOR_PROFILE=ON` is selected in the WindowServer
overlay.

The matched 3.1 interpreter defines these names as packed procedures selecting
`NXCalibratedRGBColorSpace` and then setting color. A device-gray/RGB alias would
lose observable state. The profile preserves a distinct logical space and raw
components through the existing color copy-on-write and device refresh paths.
It applies the measured D65 MatrixLMN and default rendering matrix when computing
device RGB, retaining the original alpha, transfer and device-conversion paths.
It adds `currentcolor` and `currentcolorspace` for the fixed calibrated and three
device spaces. The original legacy getters continue to report the original
non-device defaults in calibrated mode.

`initialize.ps` installs the fixed readonly descriptor and packed procedures
while generating a new VM. Use the paired executable and VM together. An old VM
will not contain these definitions. Alternate descriptors and dictionary images
in the calibrated space are rejected; the pinned DPS-only configuration already
rejects dictionary images with `typecheck`. This profile does not add public
`setcolor`, `setcolorspace`, or `setcolorrendering` APIs. Color displays and
arbitrary profiles remain unqualified.

## Build and qualify

1. Enable the option in the main overlay and build `nextws_graphics` with Ninja.
   The derived profile receipt and compile provenance pin every source/helper.
2. Run `replay-link.rb PLAN SOURCE_PROFILE RECEIPT` through a Ninja rule, using
   the frozen qualified-runtime partial/final linker arguments and input hashes.
   It verifies the selected graphics archive and records the exact executable.
3. Configure the maintained `../native-vm` CMake project with that executable and
   its SHA256; build `nextstep-native-psvm-bundle`. This checks the original VM
   recipe and resources without changing the original bundle helper.
4. Configure this directory with CMake's Ninja generator and:
   - `NEXT31_BASE_VM_CONFIG`: the native project's `native-vm-config.json`;
   - `NEXT31_SOURCE_PROFILE`: the verified derived C profile directory;
   - `NEXT31_SERVER_LINK_RECEIPT`: the link producer's receipt.
5. Build `check`, `nextstep-next31-color-guards`, and then
   `nextstep-next31-color-bundle`. Generate/restore the bundle in a disposable
   headless NeXT guest. The launcher adds the initializer after original
   `makevm.ps`, before saving, and runs the color probe after restore.
6. Stop/export the guest, set `NEXT31_GUEST_RESULTS` to its result tar, and build
   `nextstep-next31-color-import`. Import verifies exact payload membership,
   hashes, generation/restore status and semantic markers. It accepts the old
   NeXT tar encoding of empty directory entries, while rejecting unexpected,
   duplicate, linked or escaping file members. `acceptance.json` identifies the
   exact server and imported VM. Native acceptance does not claim desktop login.

All build/output directories must be dedicated paths under `/mnt/build/llvm/`.
Run bundle creation before import; these explicit targets do not depend on each
other and must not be requested concurrently.

## Evidence (2026-10-29)

Artifacts: `/mnt/build/llvm/next271-calibrated-profile-20261029/`.
The source-built server and generated VM passed native generation, restore,
common color-state checks, and profile rejection checks. Stock 3.1 passed the
same common semantic checks; its separate native quit path subsequently aborted,
so this is not a clean-process-exit control. Stock paired-window pixel controls
matched for all twelve unobscured neutral patches and the first four unobscured
RGB/yellow patches; login-panel-occluded samples were excluded. Candidate desktop
rendering/login acceptance is separate and must be recorded before claiming it.

The paired candidate subsequently cold-booted to a fully drawn login panel with
visible typed text. Stopped-image export verifies both installed hashes; latest
startup logs contain no `nxsetgray` errors. Full desktop acceptance remains open:
Tab did not change focus, and later keyboard testing hit a source-kernel `1010
emulator trap` at PC `0x10052326`. Root cause is not established; see #272. Both
owned guests and exporters were stopped and checked against the host process list.
