# Native WindowServer PS.VM workflow

This standalone CMake/Ninja profile packages the original DEVELOP VM recipe for
an explicitly selected source-built WindowServer. It defaults to OFF. It stages
64 original PostScript files without changing their bytes, generates the three
Makefile resources, and supplies new guest generation/restore launch scripts.
The host runs Clang preprocessing and sed, and records their commands, headers,
outputs and tool/helper identities. Target code executes only in the guest.

```sh
cmake -G Ninja -S llvm/utils/nextstep/windowserver/native-vm \
  -B /mnt/build/llvm/next-native-vm \
  -DNEXT_ENABLE_NATIVE_PSVM=ON \
  -DNEXT_PSVM_SERVER=/absolute/path/to/qualified/PS \
  -DNEXT_PSVM_SERVER_SHA256=<qualified-executable-sha256>
ninja -C /mnt/build/llvm/next-native-vm nextstep-native-psvm-bundle \
  nextstep-native-psvm-tests
ninja -C /mnt/build/llvm/next-native-vm nextstep-native-psvm-live-check
```

`NEXT_SOURCE_ROOT` defaults to the archived ps-45.8 tree;
`NEXT_CLANG` defaults to the shared metachicken compiler. Source identities are
pinned in `inputs.json`. The supplied server hash must come from its source
link/qualification record; selecting a matching hash does not itself establish
that executable's source provenance. This workflow does not relink the server.

The bundle target produces `nextvm.tar`, `bundle-receipt.json`, the payload
under `payload/nextvm/`, and original compiler diagnostics. Its receipt says
`NOT_EXECUTED`: packaging success is not guest acceptance. Changed original
inputs, compiler/helpers, producing arguments, dependency identities or payload
bytes fail live validation. Output aliases and input/output overlaps are
rejected. Failed checks invalidate prior success receipts without deleting
paths explicitly selected as inputs by a rejected configuration. Those inputs
remain unmodified and the configuration remains invalid. Tests include
synthetic tar parser fixtures; those fixtures establish no runtime result.

Transfer `nextvm.tar` into `/private/tmp` of a **fresh disposable** accepted
source-kernel guest, running QEMU headless with `-display none` and recorded
ownership. Preserve installed binaries, disks and existing work. From that
guest directory run:

```sh
tar xf nextvm.tar
sh nextvm/generate.sh
sh nextvm/restore.sh
```

The launchers invalidate old result exports before a new attempt. The generation
script clears its old status/log evidence and refuses an existing PS.VM. Restore
requires successful generation; failed tar export removes the candidate and
returns failure without a completion marker. Generation uses the original DEVELOP
VMFLAGS, STREAMKEY, VERSION and makevm expression. The restore script loads that
VM and evaluates `1 2 add == (NEXT_NATIVE_VM_RESTORE_PASS) print flush quit`.
It preserves diagnostics and creates `/private/tmp/native-vm-results.tar`.
Stop the owned guest and export that file through the existing read-only guest
filesystem evidence workflow. Stop the owned exporter and verify host-visible
process cleanup. These host targets do not launch or manage guests.

Point the profile at the raw exported tar **outside the build directory**:

```sh
cmake -G Ninja -S llvm/utils/nextstep/windowserver/native-vm \
  -B /mnt/build/llvm/next-native-vm \
  -DNEXT_PSVM_GUEST_RESULTS=/absolute/path/to/native-vm-results.tar
ninja -C /mnt/build/llvm/next-native-vm nextstep-native-psvm-import
```

Import verifies every tested payload file, both status files and success
markers against the live bundle, then writes `imported/PS.VM`, retained logs
and `acceptance.json`. Malformed, duplicate, unexpected or changed tar members
and failed/missing result markers are rejected. The acceptance receipt covers
the supplied guest generation/restore evidence. QEMU/kernel identity and the
stopped-image extraction receipt remain separate operator evidence.

This establishes interpreter VM generation and arithmetic restore. Actual
server startup, rendering, windows, events and clients remain separate #98
gates. Optional installed NeXTdimension driver export/release gaps are #266;
its warning log is retained and is not treated as driver acceptance. Existing
approved source-repair profiles in the linked server remain part of that
server's own provenance. This workflow adds no original-source edits, SDK
runtime substitutions, compiler options or aliases.
