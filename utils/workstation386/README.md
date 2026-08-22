# Workstation386 IA-16 support

The authoritative binary-snapshot recipe is:

```text
utils/workstation386/build-ia16-toolchain-artifact-v2.sh
```

The corresponding workflow is:

```text
.github/workflows/ia16-workstation386-toolchain-v1.yml
```

The source commit and recipe are authoritative. Workflow artifacts and tagged
prerelease assets are replaceable caches. A consuming operating-system tree
must pin the source commit, archive name, and SHA-256 in its toolchain lock.

The initial acceptance matrix covers `ia16-pc-none-elf` and
`ia16-pc-msdos` in the small memory model, including an address-taken stack
local so FrameIndex lowering is exercised. Additional loader, far-pointer,
callback, and mixed USE16/USE32 probes should be added as those ABIs become
real consumers.
