# Explicit NeXTSTEP 3.1 packed-image source profile

`NEXT_ENABLE_NEXT31_IMAGE_PROFILE=ON` is a default-off WindowServer CMake option.
It stages independently hash-verified derived `ipcstream.c`, `windowimage.c`
and `next31-image.h` in the build tree. Original staging and archived originals
stay byte-identical. The profile and helper identities enter provenance and
are reverified before compiling the product archive and by the maintained linker.

The archived receiver only handles image message3053. Retained3.1 libNeXT sends
3057 with two envelope integers, a10-integer image description, four floats,
and typed channels. `_doBinaryImageBitmap` at0x602bc68 in retained libNeXT_s.C
confirms the image-field mapping. `__NXDrawBitmapWithFlip` at0x602be38 traces
these fields to the public NXDrawBitmap arguments; transmitted stride/pixel
width may already be repacked. The envelope value1 is an observed supported
variant, not a claim of knowledge about every possible envelope variant.

This adapter losslessly converts representable3057 packets to the existing
3053 layout in place after validating them. It preserves the image tag, signed
rectangle, inline bytes and out-of-line addresses. It does not dereference OOL
data. Existing receiving/marking code owns the packet and channel allocations.
Message size and descriptors are rewritten only after all checks pass. Legacy
3053 messages remain byte-identical and go through the original validation.

Supported newer layouts are packed samples (1/2/4/8 bits), exact packed row
stride and pixel width, OneIsWhite gray/RGB/CMYK with matching component counts,
optional alpha, and uniform channel length/allocation kind. Uniform channels
are required because the archived marking cleanup assumes the first channel's
allocation kind/length applies to all channels. All descriptors and payload
boundaries, dimensions, finite/nonzero rectangle extents and size products are
checked. The captured login bitmap is256x242, planar2-bit gray, stride64,
15488 OOL bytes, with a negative destination height (preserved).

Other newer layouts, including opposite grayscale polarity, extra row/pixel
padding and mixed inline/OOL channels, are explicitly rejected. This is not full
3.1 image protocol support. Malformed-message OOL disposal and the independent
preexisting duplicate-tag cell lifetime bug are not repaired by this profile;
rejection preserves the archived receiver's existing ReleaseMsg/PSRangeCheck
contract. No generic message-destruction safety claim is made.

Host regression tests:

```
cmake -G Ninja -S llvm/utils/nextstep/windowserver/image-protocol \
  -B /mnt/build/llvm/next270-image-tests
ninja -C /mnt/build/llvm/next270-image-tests check
```

The tests include the exact captured116-byte header/payload descriptor, legacy
pass-through, all truncated lengths, overflow and descriptor/layout errors,
inline data, planar RGB, uniform ownership and signed rectangle preservation.
The source profile is not desktop acceptance; see #270 and the checked-in plan.
