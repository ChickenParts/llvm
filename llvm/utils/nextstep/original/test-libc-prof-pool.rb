#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require_relative 'build-libc-prof-pool'

def assert(condition, message)
  raise message unless condition
end

owners = {}
overwritten = LibcProfPool.record_member!(owners, 'net', 'getrpcport.o')
assert(overwritten.nil?, 'first profile extraction was recorded as an overwrite')
overwritten = LibcProfPool.record_member!(owners, 'rpc', 'getrpcport.o')
assert(overwritten == 'net', 'later libc group did not replace the earlier basename')
assert(owners.fetch('getrpcport.o') == 'rpc',
       'profile pool does not retain the later SUBDIR member')

expected_order = %w[
  ansi des gen inet net ns stdio next/gen next/compat-4.1 next/net
  next/stdio next/sys next/ansi compat-4.1 compat-sys5 gnu rpc yp
  netinfo mach threads internat
]
assert(LibcProfPool::GROUP_ORDER == expected_order,
       'PROF pool group order differs from the historical root SUBDIR')
manifest = LibcProfPool.parse_manifest(
  File.join(__dir__, 'libc-static-archive-manifest.txt'))
assert(manifest.fetch('groups').keys == expected_order,
       'PROF pool manifest parser changed archived SUBDIR order')
assert(manifest.fetch('groups').fetch('next/gen').fetch(:cfiles).include?('gmon.c'),
       'PROF pool manifest no longer records next/gen gmon.c')
assert(manifest.fetch('tool_sources').fetch(
         'sgcmds-18/usr.bin/vers_string/vers_string.csh').match?(/\A[0-9a-f]{64}\z/),
       'PROF pool manifest lost the pinned version-source tool hash')

gen = { cfiles: %w[debug_malloc.c malloc.c], sfiles: [] }
assert(LibcProfPool.expected_members('gen', 'c', gen) == ['malloc.c.obj'],
       'PROF gen pool did not honor the original genlib_p debug_malloc exclusion')

next_gen = { cfiles: %w[get_end.c gmon.c modf.c], sfiles: %w[setjmp.s] }
assert(LibcProfPool.expected_members('next/gen', 'c', next_gen) ==
         %w[get_end.c.obj modf.c.obj],
       'next/gen ordinary PROF C archive unexpectedly includes special gmon.o')
assert(LibcProfPool.expected_members('next/gen', 's', next_gen) == ['setjmp.o'],
       'next/gen PROF assembly archive member mapping changed')
assert(LibcProfPool.expected_members('threads', 'mixed',
         { cfiles: ['thread.c'], sfiles: ['lock.s'] }) == %w[thread.o lock.o],
       'threads mixed PROF archive member order changed')

receipt = {
  'archives' => {
    'PROF/next/gen' => {
      'archive' => '/tmp/prof-next-gen.a',
      'archive_sha256' => 'a' * 64,
      'members' => ['abs.o']
    }
  }
}
record = LibcProfPool.archive_receipt_record(receipt, '/tmp/prof-next-gen.a')
assert(record.length == 1 && record.first.fetch('members') == ['abs.o'],
       'extra assembly archive receipt shape is not recognized')

puts 'original libc PROF pool overwrite-order tests passed'
