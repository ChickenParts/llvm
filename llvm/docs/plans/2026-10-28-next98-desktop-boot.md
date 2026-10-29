# Full desktop boot attempt: current blocker

Historical boot record. The 2026-10-29 matched original-server control now
establishes the dictionary-growth cause; see
`2026-10-29-next269-dictionary-root-cause.md`. The user authorized source repairs
after root-cause investigation. The unapplied capacity512 proposal below is
superseded by the explicit capacity280 profile matching observed stock behavior.

The goal is an actual login/Workspace desktop, not another isolated graphics
fixture. Full desktop acceptance is **not complete**. Normal startup and a
source-kernel recovery continuation now expose a specific login failure,
tracked in #269: `dictfull`, offending `def`, inserting `getWindows`.

## Disposable installation and boot paths

Artifacts: `/mnt/build/llvm/next98-desktop-20261028/`. All writes are confined to
its child overlays. The accepted parent and retained source archives are
unchanged. Its latest `guest/launch.json` records the current active disk after
external snapshots; do not restart from an older frozen diagnostic disk.

The qualified source server and matching generated PS.VM were installed at the
original system paths. Retained server was preserved under
`/usr/local/llvm-desktop98/WindowServer.original`. Binary SHA256 remains
`db57d3b611cf62d00869bfe0cab43fba87ac648b903a51a95ce314301d23cf5a`;
VM SHA256 remains
`ee04e67eb8887eb221d6e732d7a9c3b4660c49e4c6b6a7931aaf4042a0d53c95`.

The default disk's `/mach` is a special `$BOOTFILE` symlink, not a kernel file
that the read-only filesystem walker resolves. Explicit filenames were verified:

- `/mach.fix`: LLVM source mk-108.1 / Mach 2.0, SHA256
  `81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
- `/sdmach`: retained mk-108.28 / Mach 2.2, SHA256
  `77f92252faf0409bc42999ddb58af6b04512348d5949b51c960672cbb2eb274d`.
- `/mach_kernel`: retained mk-149.22.3 / Mach 3.1, SHA256
  `5e226380df0ba887f2308c3103f24199489c46d5110d568f933eddac28fc58a4`.

An initial retained-kernel selection was 2.2, not the intended 3.1; release
strings were then checked and the explicit matched 3.1 filename used. Do not
infer kernel release from the symlink or disk's userspace version.

## Actual startup failures

Source and retained older kernels reach foreground lookupd and do not complete
that startup step with this 3.1 userspace. The matched 3.1 kernel completes rc,
but loginwindow cannot find the source WindowServer's port; init repeatedly
restarts the server. Captured source-server stderr on retained 2.2 identifies
`Error: evmmap failure. Exiting PS.: Invalid argument`. This is consistent with
the existing event ABI boundary #147; no replacement event header or consumer
adapter was introduced. NeXTdimension warnings remain separately #266.

In the disposable image only, optional `/usr/etc/lookupd` was preserved as
`/usr/local/llvm-desktop98/lookupd.original`, so rc's existing conditional skips
that cache service. Original hostconfig was preserved and TIME set to -NO- to
avoid depending on the historical network's time service. No rc source body was
rewritten. This standalone setup completes rc on the older kernel; some retained
network daemons report unknown services. General retained-userspace compatibility
is not accepted by this workaround.

A diagnostic launch wrapper preserves the source executable as
`/usr/local/llvm-desktop98/WindowServer.llvm`, passes its arguments unchanged and
captures stdout/stderr with stdin opened on `/dev/null`. It does not change the
executable bytes. A separate rc.local diagnostic job records installed ps output;
its kernel-layout assumptions are not used as acceptance evidence. The original
rc.local, if present, is preserved. These are diagnostic launch/configuration
changes, not archived C, assembly, header or PostScript edits.

The source kernel's automatic boot check also reproduces the known retained-fsck
signature: READ(10) op 0x28, sd state 8, SCSI status zero, block 415056. This run
does not recapture the request buffer alignment; do not call it a new DMA bug.
The NeXT session confirmed the existing #214 evidence and already-qualified
source fsck route. Source fsck SHA256
`4dbc933f1bf0e0d49721da5f563b62f3aae412a42b33daec1c2ff0de04f54a65`
was transferred, retained fsck preserved, and installed at `/usr/etc/fsck` with
guest cmp success. Cold-boot verification is a separate step: recovery-shell
`exit` skips the initial failed check and cannot accept a clean boot.

After installation, an actual cold `bsd mach.fix` boot reports
`/dev/rsd0a: file system clean: skipping check` and completes multiuser rc startup.
This clears the observed automatic startup-check gate in this profile, without
claiming a new complete five-phase scan or general storage acceptance. Screenshots
are `guest/sourcefsck-cold-*.png`; the desktop remains blocked by #269.

## Login dictionary failure

With the exact source kernel's event mapping and the standalone service settings,
startup reaches retained 3.1 loginwindow. Its real startup program fails with
`dictfull`, offending `def`; it is not merely waiting on an unregistered listener.

External hardware breakpoint 0x111454, code-fingerprinted against PutInDict,
captures curlength=maxlength=140 and attempted key `getWindows`. A second capture
reads the entire table while stopped: 140 occupied name slots, 140 unique names,
no non-name keys. Name strings are decoded using NameEntry.strLen, not presumed
NUL termination. Breakpoints were removed and the debugger detached normally.
Evidence: `DICTFULL.json`, `DICTFULL-KEYS.json`, `source-recovery-logs/`.

Read-only extraction of original installed `windowPackage.ps` shows
`/packageSize 140 def` at line 4, dictionary creation at line 6, and the rejected
`/getWindows` definition at line 1851. Its SHA256 is
`504a502d271ede676e97e18d1cc1623eee5c06bc2b5b81b68f2798dac11152af`.
This establishes exhaustion at the observed insertion. It does not by itself
prove why the package fills, a release mismatch, or absence of every compiler
defect; those remain hypotheses to qualify.

## Pending proposal: NOT APPLIED

The sibling `source-proposals/2026-10-28-windowPackage-capacity.patch` changes
only the installed package's proposed capacity from 140 to 512. A derived file
and exact diff exist under the artifact's `source-proposals/`; no original
resource was edited. Independent read-only review verified the one-line diff
and the captured capacity state. The change would alter visible maximum,
memory use and potentially hash/iteration order. Its adequacy and desktop
success are untested.

Specific user approval was requested because unapproved consumer-source edits
are prohibited. **Do not apply this proposal without that approval.** If approved,
preserve the original in the disposable image, apply this exact proposal and
continue the full login/Workspace boot. Do not hide the failure behind a compiler
flag, source adapter, assertion removal or live dictionary-value patch.

## Final retained state

The cold boot again reaches loginwindow's dictfull failure. Stopped-image final
extraction verifies installed source fsck SHA256 4dbc933f...04f54a65, unchanged
source-server SHA256 db57d3b6...d23cf5a, and unchanged windowPackage SHA256
504a502d...11152af against the full hashes above. `final-logs/` retains these
bytes, current system log and extraction receipt. Source-resource proposal remains
unapplied. All owned guests/exporters are stopped and host-visible cleanup was
verified; the latest resumable child is `guest/live-desktop4.qcow2`.
