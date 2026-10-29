# Explicit installed-resource compatibility profiles

These profiles are separate from compiler fixes and original-source build
acceptance. They are not applied by default. Keep archived resources and an
unmodified baseline; apply only the named profile to a preserved disposable
guest or derived installation and retain exact input/output identities.

## windowPackage capacity 280 (#269)

The retained NeXTSTEP 3.1 package creates `140 dict` and ultimately defines
147 entries. Its matched original server identifies itself as version 2011.102,
languagelevel 2: inserting entry 141 grows maxlength from 140 to 280. The package
loads unchanged with length 147, maxlength 280 and `getWindows` present; original
loginwindow displays its login panel.

The archived PS 45.8 source instead sets maxlength to the requested size and
signals dictfull when that bound is reached. Its captured package contains 140
unique names when `getWindows` is rejected. All captured names occur before that
definition in the original package. This explains the failure through an
interpreter-version semantic difference; it does not require an LLVM change.

`windowPackage-capacity280.patch` changes one allocation parameter to match the
stock server's observed post-growth capacity. It is a bounded accommodation for
this resource, not general PostScript Level 2 dictionary-growth support. It
changes observable maxlength, allocation and potentially hash/iteration order.
Do not silently extend it to other dictionaries or claim unmodified-resource
acceptance. The earlier proposed capacity 512 is superseded and was never used.

Apply only to original SHA256
`504a502d271ede676e97e18d1cc1623eee5c06bc2b5b81b68f2798dac11152af`.
The derived file must have SHA256
`7f022823f16e424af77b6bba7158162e7b95e8cb298c940991deecf53ead857c`.
Preserve `/usr/lib/NextStep/windowPackage.ps` before installing the derived copy.
The archived source/resource is never edited in place. The user authorized
root-cause-based source repairs on 2026-10-29; this profile was chosen only after
the matched original-server control established the behavior above.

Evidence: `/mnt/build/llvm/next269-stock31-20261028/exported/stock-dictionary.log`,
the corresponding read-only extraction receipt and original login screenshot;
source failure captures are under `/mnt/build/llvm/next98-desktop-20261028/`.
Profile/full-session validation is a distinct run under
`/mnt/build/llvm/next269-capacity280-20261029/`. Applying the patch alone does not
establish desktop acceptance. Keep #98's broader compatibility gates separate.
