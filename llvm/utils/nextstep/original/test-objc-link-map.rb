#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require_relative 'objc-link-map'

class ObjCLinkMapTest < Minitest::Test
  def setup
    @map_path = '/build/next_objc_original_smoke.map'
    @archive_path = '/build/lib/libnext-original-objc.a'
    @contents = <<~MAP
      # Path: bin/next_objc_original_smoke
      # Arch: m68k
      # Object files:
      [  0] /sdk/usr/lib/crt0.o
      [  1] CMakeFiles/next_objc_original_smoke_object.dir/objc-original-smoke.m.obj
      [  2] lib/libnext-original-objc.a(Object.m.o)
      [  3] lib/libnext-original-objc.a(objc-msg.s.obj)
      # Sections:
      # Address\tSize\tSegment\tSection
      # Symbols:
      # Address\tSize\tFile  Name
      0x00001000 0x00000020 [  1] _main
      0x00001020 0x00000010 [  2] +[Object new]
      0x00001030 0x00000010 [  2] +[Object alloc]
      0x00001040 0x00000010 [  2] -[Object init]
      0x00001050 0x00000010 [  2] -[Object self]
      0x00001060 0x00000010 [  2] -[Object perform:]
      0x00001070 0x00000010 [  2] -[Object free]
      0x00001080 0x00000020 [  3] _objc_msgSend
      0x000010A0 0x00000020 [  3] _objc_msgSendSuper
    MAP
  end

  def test_maps_dispatch_entry_points_and_object_methods_to_the_original_members
    parsed = ObjCLinkMap.parse(@contents, @map_path, @archive_path)

    assert ObjCLinkMap.provenance?(parsed, '_objc_msgSend', 'objc-msg.s.obj')
    assert ObjCLinkMap.provenance?(parsed, '_objc_msgSendSuper', 'objc-msg.s.obj')
    assert ObjCLinkMap.provenance?(parsed, '+[Object new]', 'Object.m.o')
    assert ObjCLinkMap.provenance?(parsed, '+[Object alloc]', 'Object.m.o')
    assert ObjCLinkMap.provenance?(parsed, '-[Object init]', 'Object.m.o')
    assert ObjCLinkMap.provenance?(parsed, '-[Object self]', 'Object.m.o')
    assert ObjCLinkMap.provenance?(parsed, '-[Object perform:]', 'Object.m.o')
    assert ObjCLinkMap.provenance?(parsed, '-[Object free]', 'Object.m.o')
  end

  def test_rejects_a_symbol_attributed_to_the_wrong_archive_member
    altered = @contents.sub('objc-msg.s.obj)', 'objc-runtime.m.o)')
    parsed = ObjCLinkMap.parse(altered, @map_path, @archive_path)

    refute ObjCLinkMap.provenance?(parsed, '_objc_msgSend', 'objc-msg.s.obj')
  end

  def test_rejects_duplicate_symbol_ownership_even_if_one_owner_is_expected
    altered = @contents.sub(
      "0x000010A0 0x00000020 [  3] _objc_msgSendSuper\n",
      "0x000010A0 0x00000020 [  3] _objc_msgSendSuper\n" \
      "0x000010C0 0x00000020 [  2] _objc_msgSendSuper\n"
    )
    parsed = ObjCLinkMap.parse(altered, @map_path, @archive_path)

    refute ObjCLinkMap.provenance?(parsed, '_objc_msgSendSuper', 'objc-msg.s.obj')
  end

  def test_does_not_accept_a_different_archive_with_the_same_basename
    altered = @contents.gsub('lib/libnext-original-objc.a(', '/tmp/libnext-original-objc.a(')
    parsed = ObjCLinkMap.parse(altered, @map_path, @archive_path)

    refute ObjCLinkMap.provenance?(parsed, '_objc_msgSend', 'objc-msg.s.obj')
  end
end
