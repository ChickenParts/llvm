#!/usr/bin/env ruby

abort "usage: #{$PROGRAM_NAME} OUTPUT OBJECT [be|le] [MALFORMATION]" unless
  (2..4).cover?(ARGV.length)

output, object_path = ARGV
byte_order = ARGV.fetch(2, "be")
pack_directive = { "be" => "N*", "le" => "V*" }[byte_order]
abort "byte order must be be or le" unless pack_directive
malformation = ARGV.fetch(3, "none")
unless %w[none empty-symbol-table bad-string-offset unterminated-string
          bad-member-offset short-member-header-offset].include?(malformation)
  abort "unknown malformation #{malformation}"
end
object = File.binread(object_path)
string_table = "_foo\0".b
string_table = "_foo".b if malformation == "unterminated-string"
if malformation == "empty-symbol-table"
  string_table = "_unused\0".b
  ranlib_bytes = 0
else
  ranlib_bytes = 8
end

def field(value, size)
  value = value.to_s
  raise "archive header field too large" if value.bytesize > size
  value.ljust(size, " ")
end

def member_header(name, size)
  [field(name, 16), field(0, 12), field(0, 6), field(0, 6), field("100644", 8),
   field(size, 10), "`\n"].join
end

index_size = 4 + ranlib_bytes + 4 + string_table.bytesize
member_offset = 8 + 60 + ((index_size + 1) & ~1)
archive_size = member_offset + 60 + ((object.bytesize + 1) & ~1)
string_offset = malformation == "bad-string-offset" ? string_table.bytesize : 0
member_offset = 0xffff_ffff if malformation == "bad-member-offset"
if malformation == "short-member-header-offset"
  member_offset = archive_size - 59
end
index_fields = [ranlib_bytes]
index_fields.concat([string_offset, member_offset]) if ranlib_bytes != 0
index_fields << string_table.bytesize
index = index_fields.pack(pack_directive) + string_table

archive = "!<arch>\n".b
archive << member_header("__.SYMDEF SORTED", index.bytesize)
archive << index
archive << "\n" if index.bytesize.odd?
archive << member_header("foo.o/", object.bytesize)
archive << object
archive << "\n" if object.bytesize.odd?
File.binwrite(output, archive)
