# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Exact identities approved for independent WindowServer source profiles.
APPROVED_WINDOWSERVER_REPAIRS = {
  'cacheimpl' => {
    'source' => 'fonts/cacheimpl.c',
    'original_sha256' => 'a5fbee8aa18cb77875f1e7fd336ab72ea3cc719f60c20f0d7a5235cdbd1e6d14',
    'patch' => 'cacheimpl.patch',
    'patch_sha256' => 'eff42bad4c3fa66f56bae9f55a90dd5a87a7e772e51988c33f94867940b48de3',
    'derived' => 'cacheimpl.c',
    'derived_sha256' => '0fc588b14aa4bd1980f96bd3f76239ab40393ce4fe05cf93d411398dc97fabfe'
  },
  'fontshow' => {
    'source' => 'fonts/fontshow.c',
    'original_sha256' => '6ff1da03ceb06efa8c80794ea3b18b6322ee23b543f88fa7eaf4ab8edc0e75ee',
    'patch' => 'fontshow.patch',
    'patch_sha256' => '3bb1d48e43621ce43987f7ff100c0de321f92464bf2e84b4ce5beed83da630be',
    'derived' => 'fontshow.c',
    'derived_sha256' => '80870959728fb178331e3e04796b4b331f4027523487301aca71b048f61cf8d1'
  }
}.freeze
