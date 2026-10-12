# DEVELOP PS.VM Bundle Plan

## Goal

Add a maintained Ninja target that prepares the original DEVELOP `PS.VM`
recipe and its pinned inputs for a NeXTSTEP guest, without running the M68k
executable on the host or claiming VM/runtime acceptance.

## Design

The new Ruby staging helper will revalidate the generated and pinned source
manifests, configure-time provenance fingerprint, original psvm input hashes,
and the linked `PS` hash against the link receipt before writing outputs. It
will copy the manifest's psvm inputs under their original package-relative
paths, copy `PS`, `registernames.ps`, and `exec_copyright.ps` into a sibling
`DEVELOP-mc68020` run directory, and transform only the pinned `makevm.ps`
using the original Makefile substitutions and VAX/PRODUCT line filters. The
receipt will record input/output hashes, exact guest working directory and
argv, and an explicit staged-not-generated status. Output path checks will
reject overlap with source, SDK, shared compiler/source, path traversal, and
symlinks.

## Files and validation

- Add `scripts/stage_psvm_bundle.rb` for receipt validation, safe tree staging,
  and the output-only template transformation.
- Add `scripts/test_psvm_bundle.rb` with fixtures for preserved relative paths,
  exact recipe arguments and template substitutions, matching source/PS hashes,
  and rejection of same-path stale source and provenance edits.
- Add `nextstep-windowserver-psvm-bundle` to `CMakeLists.txt`, include the
  helper in configure/provenance inputs and the maintained Ninja test target,
  and leave `nextstep-windowserver-psvm`'s NOT ACCEPTED status unchanged.
- Update `README.md` to distinguish bundle staging from guest generation and
  acceptance.

Run the helper test directly with Ruby, then configure a dedicated Ninja build
and run `nextstep-windowserver-manifest-tests` plus
`nextstep-windowserver-psvm-bundle`. These checks stage files only; they do not
launch PS, transfer a guest payload, or write into the original source tree,
SDK, or guest.
