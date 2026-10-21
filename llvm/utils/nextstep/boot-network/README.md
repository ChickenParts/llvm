# NeXT standalone BOOTP/TFTP peer

This loopback-only QEMU socket peer serves one explicit first-stage standalone
`MH_PRELOAD` image and, when configured, one explicit second-stage `MH_PRELOAD`
image. Each TFTP name maps to the image selected by its BOOTP exchange; incoming
names never select a filesystem path.

The first-stage image is limited to 1 MB; the optional second stage allows
up to 2 MB for O0 source-built kernels. Both retain the same Mach-O validation.
At the second-stage limit, TFTP uses 4096 full blocks and one empty EOF block.

## Protocol behavior

The PROM request carries the NeXT vendor prefix, version 1, opcode 0. The
original standalone client in `stand/tftp.c` clears the BOOTP packet before
filling its request, so its 64-byte vendor field remains all zero. It copies
the caller's filename into `bp_file`; that name can be empty. When the caller
name is empty, it retries BOOTP with the server-selected filename after the
first response. The peer accepts the initial zero-vendor request only after
the first image's loadable bytes have been acknowledged, from the same client
MAC, and with either an empty filename or the selected first-stage filename.
It returns the configured second-stage name. A follow-up request is accepted
when it names that configured second-stage image, which also must match the
next TFTP RRQ. After selection, the peer also answers retransmissions of the
empty-name or first-stage-name query from the same client MAC; other names and
client MACs remain rejected.

The first image must be an M68040 `MH_PRELOAD`. The second must be an M68K
`MH_PRELOAD` with the first two segment commands in the contiguous layout
expected by the original loader. The peer serves the original file bytes; it
does not rewrite Mach-O headers. The first-stage gate follows the loader's
actual read boundary, so a guest can begin its next BOOTP exchange while later
TFTP DATA remains outstanding. CLI log lines are flushed as they are written,
so a live log can be inspected while the peer remains connected.

## Captured behavior

The earlier one-stage probe records the PROM asking for `boot` and receiving
`boot82`, followed by a standalone BOOTP request for `boot82` with xid
`0000031f` and 64 zero vendor bytes. That peer did not answer the standalone
request, so the earlier probe does not demonstrate kernel handoff.

A separate regression capture, `guest-runs/next82-peer-prelisten-20261007/`,
starts the peer listener before QEMU and enters `b en` at the ROM monitor. The
PROM request receives a reply and the first-stage transfer reaches DATA block
179. The standalone then sends its zero-vendor request with an empty `bp_file`
and xid `00000245`. The pre-fix peer did not answer because it required the
first-stage filename; the exact 342-byte request is preserved in
`testdata/rom-second-stage-empty-file.hex`. This probe isolates the filename
selection bug and is not itself guest handoff acceptance.

The corrected two-stage capture is
`guest-runs/next82-two-stage-20261007/tftp-fresh.pcap`. It records the first
stage RRQ for `boot82` at frame 6, 179 DATA packets, ACKs through block 178
(91,136 bytes), and DATA block 179 still outstanding when the standalone asks
for its second BOOTP response. The source-built `boot` image needs bytes through
file offset 90,792 for its first two loaded segments. This is why the peer gates
on acknowledged loadable bytes rather than TFTP file EOF.

The standalone's second-stage RRQ at frame 366 names `sdmach`. The peer serves
the unchanged 722,953-byte `/sdmach`, SHA-256
`77f92252faf0409bc42999ddb58af6b04512348d5949b51c960672cbb2eb274d`. The
capture contains DATA blocks 1 through 1,250; the guest ACKs through block
1,249 (639,488 bytes), then the server sends block 1,250 without receiving its
ACK. This matches the original loader's bounded read: its first read consumes
1,024 bytes, the loader skips the 592-byte Mach-O header/commands, and its
second read requests 638,112 bytes for the remaining first-two-segment data.
Since `tftp_boot` copies complete 512-byte blocks before checking whether that
request is satisfied, the last acknowledged block extends 352 bytes beyond the
segment file boundary at offset 639,136. This is a loadable-segment transfer,
not a full-file TFTP transfer.

The guest displayed the NeXT Mach 2.2 `mk-108.28` kernel banner, initialized
devices, and reached the root-on-`en0` path before pausing at the network
configuration-server prompt. This demonstrates source-built first-stage to
kernel handoff for the configured images. It does not demonstrate a complete
`sdmach` file transfer, NeXT 3.1, or userspace acceptance.

The fixed peer was then exercised in a fresh guest run at
`guest-runs/next82-peer-fixed-20261007/` with a source-built `boot` image from
overlay `0f5b3f0dcdbf` (SHA-256
`8ab57eeb01ffec5b1fa3fb6102b89aeabab519d8a7b45a1e2c671d94d6bd37b6`). Its
capture records three BOOTP replies: first-stage `boot82`, the empty-name
selection of `sdmach`, and the client's follow-up query naming `sdmach`. The
guest sent 179 first-stage DATA blocks and acknowledged through block 178; it
sent 1,250 second-stage DATA blocks and acknowledged through block 1,249. The
screenshot shows the same Mach 2.2 banner, device initialization, `root on
en0`, and wait for a network configuration server. This confirms handoff for
the newly pinned boot image; the pcap does not show full-file TFTP EOF, NeXT
3.1 kernel acceptance, or userspace startup. The earlier no-incoming-reply
probe remains unexplained and is separate from this successful run.

## Build and tests

Run the Ruby protocol fixtures through the Ninja target. Keep the build outside
the shared compiler build, for example:

```sh
cmake -G Ninja \
  -S /mnt/build/llvm/metachicken-source/llvm/utils/nextstep/boot-network \
  -B /mnt/build/llvm/nextstep-bringup/next82-peer-20261007/build
ninja -C /mnt/build/llvm/nextstep-bringup/next82-peer-20261007/build peer-tests
```

The partial-load fixture feeds the exact captured empty-name BOOTP frame,
rejects it after ACK 177, and accepts it after ACK 178 while DATA 179 is
pending. It checks duplicate empty-name requests before and after the client's
follow-up query for `sdmach`, and rejects other names and client MACs. The test
suite also round-trips frames through a real TCP socket and covers a reset at a
frame boundary and a reset after a partial prefix. A separate fixture verifies
the complete second-stage byte stream when the test client requests the whole
file. The current Ninja target passes 12 tests and 1,483 assertions.

## Manual launch

Start the peer with explicit image paths:

```sh
ruby /mnt/build/llvm/metachicken-source/llvm/utils/nextstep/boot-network/boot-peer.rb \
  --boot /mnt/build/llvm/nextstep-bringup/next82-firmware-integrated/standalone/bin/boot \
  --second-stage /mnt/build/llvm/nextstep-bringup/next82-kernel-contract-20261007/sdmach \
  --second-stage-name sdmach --port 22611
```

Connect QEMU with the NeXT NIC model and selected guest MAC:

```text
-netdev socket,id=nextnet,connect=127.0.0.1:22611
-net nic,model=next-mb8795,netdev=nextnet,macaddr=52:54:00:12:34:56
```

The peer reports each BOOTP selection and TFTP DATA packet. A final transfer
hash indicates that the TFTP client requested the entire file; guest execution
acceptance is a separate observation.
