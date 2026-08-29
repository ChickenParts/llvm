#!/bin/sh
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

set -eu

if [ "$#" -gt 1 ]; then
  echo "usage: $0 [prefix]" >&2
  exit 2
fi

prefix=${1:-/usr/local}
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
runtime_dir="$prefix/lib/llvm/mac68k"
bin_dir="$prefix/bin"

mkdir -p \
  "$runtime_dir/include" \
  "$runtime_dir/tests" \
  "$runtime_dir/api" \
  "$runtime_dir/third_party" \
  "$bin_dir"

for file in \
  crt0.s \
  runtime.s \
  cxxabi.c \
  int64.c \
  bitops.c \
  fpconv.c \
  fpcompare.c \
  softfloat.c \
  softdouble.c \
  overflow.c \
  mac68k.ld \
  mac68k-segment.ld \
  mac68k_common.py \
  mac68k_elf.py \
  mac68k_formats.py \
  mac68k_applesingle.py \
  mac68k_appledouble.py \
  mac68k_binhex.py \
  mac68k_api.py \
  mac68k_dc42.py \
  mac68k_image.py \
  mac68k_libc.py \
  mac68k_import.py \
  mac68k_sdk.py \
  mac68k_resources.py \
  mac68k_rez.py \
  llvm_mac68k_pack.py \
  mac68k_verify.py \
  mac68k_verify_dispatch.py \
  mac68k_link.py \
  mac68k_link_core.py \
  mac68k_segments.py \
  mac68k_segment_manifest.py \
  mac68k_segment_elf.py \
  mac68k_segment_code.py \
  mac68k_segment_container.py \
  mac68k-clang \
  llvm-mac68k-api \
  llvm-mac68k-image \
  llvm-mac68k-libc \
  llvm-mac68k-import \
  llvm-mac68k-sdk \
  llvm-mac68k-rez \
  llvm-mac68k-segment \
  API_REFERENCE.md \
  DRIVER.md \
  FORMATS.md \
  IMAGES.md \
  INSTALL.md \
  LIBC.md \
  PASCAL_ABI.md \
  README.md \
  RESOURCES.md \
  SEGMENTS.md
do
  install -m 0644 "$script_dir/$file" "$runtime_dir/$file"
done

for file in "$script_dir"/include/*.h; do
  install -m 0644 "$file" "$runtime_dir/include/$(basename "$file")"
done

cp -R "$script_dir/api/." "$runtime_dir/api/"
cp -R "$script_dir/third_party/." "$runtime_dir/third_party/"

cat >"$bin_dir/mac68k-clang" <<EOF
#!/bin/sh
export MAC68K_RUNTIME_DIR='$runtime_dir'
exec python3 '$runtime_dir/mac68k-clang' "\$@"
EOF
chmod 0755 "$bin_dir/mac68k-clang"

cat >"$bin_dir/mac68k-link" <<EOF
#!/bin/sh
export MAC68K_RUNTIME_DIR='$runtime_dir'
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_link.py' "\$@"
EOF
chmod 0755 "$bin_dir/mac68k-link"

cat >"$bin_dir/llvm-mac68k-api" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_api.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-api"

cat >"$bin_dir/llvm-mac68k-import" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_import.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-import"

cat >"$bin_dir/llvm-mac68k-sdk" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_sdk.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-sdk"

cat >"$bin_dir/llvm-mac68k-image" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_image.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-image"

cat >"$bin_dir/llvm-mac68k-libc" <<EOF
#!/bin/sh
export MAC68K_RUNTIME_DIR='$runtime_dir'
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_libc.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-libc"

cat >"$bin_dir/llvm-mac68k-pack" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/llvm_mac68k_pack.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-pack"

cat >"$bin_dir/llvm-mac68k-rez" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_rez.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-rez"

cat >"$bin_dir/llvm-mac68k-verify" <<EOF
#!/bin/sh
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_verify_dispatch.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-verify"

cat >"$bin_dir/llvm-mac68k-segment" <<EOF
#!/bin/sh
export MAC68K_RUNTIME_DIR='$runtime_dir'
export PYTHONPATH='$runtime_dir'\${PYTHONPATH:+:\$PYTHONPATH}
exec python3 '$runtime_dir/mac68k_segments.py' "\$@"
EOF
chmod 0755 "$bin_dir/llvm-mac68k-segment"

echo "installed classic Mac 68K support under $prefix"
