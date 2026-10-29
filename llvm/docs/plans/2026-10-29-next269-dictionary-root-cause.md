# Desktop dictionary failure: matched-server root cause

The #269 failure is explained by an interpreter-version semantic difference.
The archived PS45.8 implementation treats `dict`'s requested size as a hard
maximum. The matched original NeXTSTEP3.1 server grows full dictionaries.
The 3.1 window package relies on that growth. No LLVM change is needed to
explain or clear this particular failure.

## Matched original control

An isolated child of the preserved desktop image restores the original 3.1
WindowServer, original retained fsck and lookupd, and boots original mk-149.22.3
kernel `/mach_kernel`. The source-server PS.VM is preserved out of the installed
search path. Original windowPackage.ps remains byte-identical with SHA256
`504a502d271ede676e97e18d1cc1623eee5c06bc2b5b81b68f2798dac11152af`.
The original login panel is visible. This is a control, not an LLVM-server UI claim.

An independent pft program creates a private `140 dict`, inserts 140 unique
keys, then attempts entry141 under `stopped`. Exported output:

```
PROBE_VERSION=(2011.102)
PROBE_LANGUAGELEVEL=2
PROBE_BEFORE_LENGTH=140
PROBE_BEFORE_MAXLENGTH=140
PROBE_INSERT_STOPPED=false
PROBE_AFTER_LENGTH=141
PROBE_AFTER_MAXLENGTH=280
PROBE_PACKAGE_PRESENT=true
PROBE_PACKAGE_LENGTH=147
PROBE_PACKAGE_MAXLENGTH=280
PROBE_PACKAGE_GETWINDOWS=true
NEXT_DICT_COMPARISON_COMPLETE
```

The client exits zero. Logs, exact query, original binary/resource bytes,
screenshot and read-only extraction receipt are retained under
`/mnt/build/llvm/next269-stock31-20261028/`. The stock query does not modify the
loaded package: only its private synthetic test dictionary is changed.

## Source-server comparison

Archived `language/dict.c` DictP assigns maxlength from the requested size.
PutInDict grows the internal table only while curlength is below maxlength;
at the bound it raises dictfull. The external breakpoint captured exactly that
branch, descriptor140/140, 140 occupied unique name keys and no other key types,
rejecting `getWindows`. All140 captured names occur before that definition in
the original package. These observations match the C implementation's intended
fixed-bound behavior rather than requiring a compiler miscompile.

The stock control shows why the identical resource works there: its147 entries
fit after the stock interpreter automatically expands140 to280. The earlier
generic suggestion of512 was not evidence-based and was never deployed.

## Bounded resource profile and validation

The user authorized source repairs after identifying the root cause. An explicit
one-line installed-resource profile now uses280, matching the observed stock
post-growth capacity. It is not general Level2 dictionary semantics and does
not change compiler/interpreter C code. Archived originals and the unmodified
baseline remain untouched; original resource is preserved inside the new child.
Profile diff and identities are maintained under
`llvm/utils/nextstep/windowserver/resource-profiles/`.

The derived file SHA256 is
`7f022823f16e424af77b6bba7158162e7b95e8cb298c940991deecf53ead857c`.
Fresh source-kernel/source-server full startup was attempted in
`/mnt/build/llvm/next269-capacity280-20261029/`. Its read-only exported original
and derived resource hashes match. Its new session log is a byte-prefix delta
from the preserved parent system log: 23,411 new bytes, zero dictfull messages,
27 nextimage errors. Thus it passes the observed dictionary gate and exposes
the next independent startup failure, invalidid in nextimage, followed by
setowner during exception cleanup. No desktop success is claimed.

The nextimage identifier is an image-message tag, not necessarily a window ID;
source MarkNextImage raises invalidid when FindImageMessage cannot find it.
Trace image receipt/tag/context ownership before attributing this next failure
to a compiler defect or making further source repairs. Source server binary
and VM remain the #267-qualified bytes. Source fsck and standalone cache settings
are the preceding boot profile; optional NeXTdimension warnings remain #266.

Independent read-only review verified the control semantics, captured name set
and one-line280 profile. Both control and source-profile guests/exporters are
stopped. This closes the dictionary diagnosis/explicit-profile slice of #269;
the full login/Workspace goal remains #98.
