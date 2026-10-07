# Agent workflow for this fork

This repository is maintained by a small trusted group of human and automated
contributors. Work is **branch-first**, not pull-request-first.

## Standing rules

- Put new LLVM builds, worktrees, and experiment artifacts under
  `/mnt/build/llvm/`, not directly under `/mnt/build/`.
- The shared consumer toolchain is `/mnt/build/llvm/metachicken-llvm`;
  its source checkout is `/mnt/build/llvm/metachicken-source`.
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
- Preserve unrelated in-progress work from other agents.
- For native implementation subagents, use GPT-6-Luna with `xhigh` reasoning
  unless Bryce specifies otherwise.

A pull request is appropriate only when explicitly requested for upstreaming,
external review, or a workflow that genuinely cannot run from an ordinary
branch push.
