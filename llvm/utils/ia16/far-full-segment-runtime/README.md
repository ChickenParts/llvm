# Complete far-bank DOS acceptance

```sh
IA16_BIN=/path/to/toolchain/bin IA16_PROFILE=/path/to/profile.sh \
  IA16_RUNS=/mnt/build/llvm/far-full-segment \
  ruby llvm/utils/ia16/far-full-segment-runtime/run.rb
```

The test uses the existing maintained DOS runtime profile, substituting only
the selected compiler in its generated test configuration. Original runtime
and consumer sources are not rewritten. Ninja builds the unchanged fixture
at O0/O2 in compact and large models, and headless DOSBox executes each image.

It checks segment-offset-zero placement, BSS initialization, an initialized
last byte, a complete-bank structure, high-half and last-byte reads/writes,
and a static last-byte far pointer. Each successful guest prints `PASS 320`.
The harness tracks and reaps its own guests after their explicit completion
or failure receipt; no wall-clock timeout is used. Use a fresh output directory
for each acceptance run so a stale receipt cannot qualify another image.
