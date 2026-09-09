# IA-16 repository cleanup plan

The IA-16 campaign accumulated numbered implementation branches, workflow-only
transport branches, diagnostics branches, and large root-level scratch dumps.
They are useful while reconstructing provenance, but they are not a maintainable
public repository interface.

Cleanup must preserve evidence before deleting branch names. Do not prune the
numbered line merely because a later branch exists; first establish that one
accepted descendant and its tags or release assets retain every needed commit
and artifact hash.

## Before acceptance

- Keep `ia16` unchanged unless an explicitly reviewed candidate is merged.
- Keep one active, clearly named immutable candidate.
- Preserve the complete acceptance archive outside ephemeral Actions retention.
- Record the candidate SHA, tool hashes, firmware/configuration hashes, matrix
  manifest, and runtime evidence in one canonical index.
- Treat `automation/ia16-*` and `diagnostics/ia16-*` as temporary implementation
  details rather than normative documentation targets.

## After acceptance

Retain:

- `ia16` at the accepted commit;
- one stable release tag for that exact tree;
- the complete acceptance archive and checksum;
- a concise current-status page and evidence index;
- branches that contain genuinely unmerged follow-on work.

Then remove:

- transport-only and workflow-only `automation/ia16-*` branches;
- failed or superseded diagnostics branches whose facts are captured in the
  evidence index;
- numbered implementation branches reachable from the accepted tag and no
  longer needed for active development;
- checked-in root scratch dumps that duplicate Actions logs, source files, or
  status reports.

## Documentation rules

Normative documentation must not name a transient numbered branch. It should
refer to “the immutable candidate” and require an exact SHA. Dated status pages
may identify a current branch and SHA, but must state that they are engineering
records rather than release evidence.

Matrix dimensions, object-format identity, CPU coverage, and runtime policy
must have one canonical definition. Other pages should link to that definition
instead of copying values that can drift.
