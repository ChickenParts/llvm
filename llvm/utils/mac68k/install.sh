#!/bin/sh
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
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

mkdir -p "$runtime_dir/include" "$runtime_dir/tests" "$bin_dir"

for file in \
  crt0.s \
  runtime.s \
  cxxabi.c \
  int64.c \
  bitops.c \
  fpconv.c \
  fpcompare.c \
  overflow.c \
  mac68k.ld \
  mac68k-segment.ld \
  mac68k_common.py \
  mac68k_elf.py \
  mac68k_formats.py \
  mac68k_applesingle.py \
  mac68k_appledouble.py \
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
  llvm-mac68k-rez \
  llvm-mac68k-segment \
  DRIVER.md \
  FORMATS.md \
  INSTALL.md \
  README.md \
  RESOURCES.md \
  SEGMENTS.md
do
  install -m 0644 "$script_dir/$file" "$runtime_dir/$file"
done

for file in "$script_dir"/include/*.h; do
  install -m 0644 "$file" "$runtime_dir/include/$(basename "$file")"
done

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
