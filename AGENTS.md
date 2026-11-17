# Agent workflow for this fork

This repository is maintained by a small trusted group of human and automated
contributors. Work is **branch-first**, not pull-request-first.

## Standing rules

- Sources live in this repository. Use `/mnt/build/llvm/` only for reproducible
  build and test output, never for Git repositories, source worktrees, unique
  patches, or irreplaceable evidence. Keep maintained recovery instructions in
  this repository. Do not create sibling project/source/recovery directories
  without Bryce's explicit approval.
- Run QEMU acceptance guests headless with explicit `-display none`. Use QMP
  screenshots and input for guest GUI tests; do not open SDL or GTK windows.
  Record ownership of each guest and stop it when its test is finished. Verify
  cleanup against the host-visible process list (an isolated tool namespace may
  hide lingering guests); preserve guests owned by other projects or sessions.
- The shared consumer toolchain is `/mnt/build/llvm-chickenparts`, which points
  to the finished, validated build at `/mnt/build/llvm/powerpc`. Its source
  checkout is this repository. The previous build at
  `/mnt/build/llvm/metachicken-llvm` remains available during the transition.
  Never delete or thin the shared build without explicit permission for that
  specific action. Check
  Git-directory dependencies and active consumers before any cleanup.
  Keep this build on tested `metachicken` code and update it incrementally
  with Ninja after integrating compiler changes. Validate feature branches
  separately before updating the shared compiler. Coordinate use of the shared
  source and build; do not run competing builds or change its configuration
  for an experiment. See `llvm/docs/SharedBuild.md` for commands and migration
  details.

- `metachicken` is the canonical integration and default branch, locally and on
  GitHub. Upstream LLVM uses `upstream/main`.
- **Always use rebasing** to integrate upstream updates and branch work.
  A merge is allowed only when there is a good reason and Bryce has given
  explicit permission for that specific merge. Explain the reason and obtain
  permission before merging; a general request to integrate work does not
  authorize a merge.

- Do **not** open a pull request unless Bryce explicitly asks for one.
- Commit work directly to the named feature, agent, or integration branch.
- Use issues and checked-in planning documents for coordination, task breakdown,
  findings, and acceptance criteria.
- Keep commits reviewable and record the tests actually run, but do not add PR
  ceremony merely to obtain a diff or trigger automation.
- Do not merge, rebase, force-push, delete, or retarget another contributor's
  active branch without explicit direction.
- Before beginning work, inspect the target branch, recent commits, open
  coordination issues, and any more-specific `AGENTS.md` in the subtree.
- Prefer root-cause fixes over behavior-masking compatibility hacks.
- Compile original consumer sources without rewriting their contents. This
  includes staged copies, injected diagnostic code, translated assembly, shadow
  headers, and compatibility shims that change source or runtime semantics.
  Implement compiler support in LLVM/Clang/MC/LLD; report genuine source defects
  and SDK/runtime mismatches instead of silently patching around them. External
  CMake/Ninja configuration and generators required by the original Makefiles
  are allowed. Source changes require Bryce's explicit authorization for the
  specific change. The previously authorized addition of a Git hash alongside
  the original build number in NeXT version strings is a narrow exception.
- Preserve unrelated in-progress work from other agents.
- For native implementation subagents, use GPT-6-Luna with `xhigh` reasoning
  unless Bryce specifies otherwise.

A pull request is appropriate only when explicitly requested for upstreaming,
external review, or a workflow that genuinely cannot run from an ordinary
branch push.
