# NeXTSTEP desktop acceptance plan

Status: in progress. This extends #98 beyond login-panel and isolated DPS
rendering checks. Full OS (#97), general ABI (#268) and source-provider sound
playback (#265) remain separate acceptance gates.

## Verified starting point

Read-only extraction of the stopped accepted desktop parent establishes:

| Input | SHA-256 |
| --- | --- |
| SPL272 source kernel | `33f6a7ace6725d0ee194d130b59b721a164dd991062b0ab197e28d26cdc852d0` |
| Active source-built WindowServer | `33d4682fced82a0803979437e7eb88df05d05ab64fb8466462599b596d43c9f8` |
| Matched PS.VM | `540ef86075081365a5d589a51d5dd507796be6a42e1f1322b3904ddbcf48a586` |
| Repaired QEMU | `f5065c5164d037d44985cd0ccd59afbcfbb7cfd1d6dd74cefce23d17ac9fa226` |

The installed WindowServer entry is a diagnostic wrapper. Its exec target
matches the approved #271 link and VM-generation receipts. Existing approved
dictionary, image and calibrated-color profiles remain explicit; this work
introduces no consumer-source repairs.

Retained Terminal, Edit, Preferences, pft, libNeXT_s.C and libsys_s.B binaries
are inventoried separately. Their success establishes interoperability, not
source-built application/framework coverage. Auto-login is distinct from
manual credential acceptance.

## Execution

- [x] Inspect current issues and canonical commits; preserve the accepted parent.
- [x] Create an isolated branch and fresh copy-on-write guest.
- [x] Export kernel, server, VM, application/runtime and startup identities
  read-only; verify that the parent remains unchanged.
- [x] Boot the exact source kernel explicitly to single-user, then multiuser;
  capture full-resolution screenshots and verify Workspace startup.
- [x] Repeat the repaired keyboard interaction. Launch retained applications,
  exercise text/rendering, window focus/movement and normal close/quit.
- [x] Preserve real failures and classify their cause before proposing changes.
  Retest an original DPS client where useful; markers alone do not prove
  rendering or final process completion.
- [x] Stop the headless guest, export durable logs/results read-only, verify
  tested executable and parent hashes, and reap all owned exporters.
- [x] Commit/push findings and repeatable acceptance inputs; update #98 without
  claiming unfinished manual-login, ABI, sound or OS coverage.

At most two owned guests run concurrently, each on a separate disposable child.
Ninja owns preparation and launch targets. No elapsed deadline ends a test,
and no host desktop window is opened.

## Qualified desktop checkpoint

The #268 source-rebuilt server and corrected matching calibrated-color VM reach
Workspace on the accepted SPL272 source kernel. Retained Edit was launched from
the dock, created a document, rendered typed text, saved to a user-writable
location, closed and reopened it. Read-only disk extraction verifies the RTF and
the exact kernel/server/VM/application/runtime hashes. See the final consumer
qualification in [the ABI plan](2026-10-30-next268-aggregate-abi.md).

The early scripted Edit launch failed to connect despite successful name lookup;
that is not counted as application acceptance. The normal UI launch succeeds.
An attempted save in the root-owned test directory correctly failed with
permission denied; the accepted save used the temporary directory. The guest
was stopped with QMP quit, so its final disk is evidence rather than a
clean-shutdown boot handoff. Screenshots and the extracted saved document are
bound by `ACCEPTANCE.json` in the isolated run artifacts.

The #278 final source kernel also passes retained Terminal launch, a live shell,
external command execution and file output, deliberate window dragging/redraw,
normal application quit and relaunch. Its independent lifecycle/privilege
regression log matches the retained-kernel control byte-for-byte. The combined
desktop guest was synced and halted by an explicitly requested root test
fixture, then inspected read-only and reaped. See the
[kernel acceptance record](2026-10-31-next-privexec-acceptance.md).

Remaining checks include additional retained applications and normal desktop
logout/shutdown panels. Manual credentials, source-built applications and
frameworks, and complete OS acceptance remain separate.
