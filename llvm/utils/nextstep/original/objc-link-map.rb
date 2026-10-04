# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Parse the LLD map's archive-member and symbol sections for the original
# Objective-C link provenance gate.
module ObjCLinkMap
  Result = Struct.new(:archive_members, :symbol_object_indices, keyword_init: true)

  def self.parse(contents, map_path, archive_path)
    lines = contents.lines
    objects_start = lines.index { |line| line.match?(/\A# Object files:\s*\z/) }
    sections_start = lines.index { |line| line.match?(/\A# Sections:\s*\z/) }
    unless objects_start && sections_start && sections_start > objects_start
      raise ArgumentError, 'link map has no complete Object files section'
    end

    archive_path = File.expand_path(archive_path)
    map_directory = File.dirname(File.expand_path(map_path))
    archive_members = {}
    lines[(objects_start + 1)...sections_start].each do |line|
      match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
      next unless match

      member_path = match[2].match(/\A(.+?)\(([^()]*)\)\z/)
      next unless member_path

      mapped_archive = File.expand_path(member_path[1], map_directory)
      next unless mapped_archive == archive_path

      archive_members[match[1].to_i] = member_path[2]
    end

    symbols_start = lines.index { |line| line.match?(/\A# Symbols:\s*\z/) }
    raise ArgumentError, 'link map has no Symbols section' unless symbols_start

    symbol_object_indices = Hash.new { |symbols, name| symbols[name] = [] }
    lines[(symbols_start + 1)..].each do |line|
      match = line.match(/\A\S+\s+\S+\s+\[\s*(\d+)\]\s+(.+?)\s*\z/)
      next unless match

      symbol_object_indices[match[2]] << match[1].to_i
    end

    Result.new(archive_members:, symbol_object_indices:)
  end

  def self.provenance?(result, symbol, member)
    indices = result.symbol_object_indices[symbol].uniq
    indices.length == 1 && result.archive_members[indices.first] == member
  end
end
