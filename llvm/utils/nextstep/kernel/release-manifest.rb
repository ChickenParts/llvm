#!/usr/bin/env ruby
# Read literal source lists from verified original config output, never run make.
require 'json'
require 'digest'
root, config, receipt_path, output = ARGV
abort 'usage: release-manifest.rb SOURCE CONFIG RECEIPT OUTPUT' unless output
root = File.realpath(root)
config = File.realpath(config)
receipt = JSON.parse(File.read(receipt_path))
abort 'wrong RELEASE receipt format' unless receipt.fetch('format') == 'next-original-release-config-v1'
receipt.fetch('original_generator_inputs').each do |name, sha|
  abort 'unsafe original input path' unless name.match?(%r{\A(?:conf|src)/[A-Za-z0-9_.-]+\z})
  abort "changed original generator input: #{name}" unless Digest::SHA256.file(File.join(root, name)).hexdigest == sha
end
receipt.fetch('outputs').each do |name, sha|
  abort 'unsafe generated path' unless name.match?(/\A[A-Za-z0-9_.-]+\z/)
  abort "changed RELEASE output: #{name}" unless Digest::SHA256.file(File.join(config, name)).hexdigest == sha
end
abort 'receipt lacks Makefile or ioconf.c' unless %w[Makefile ioconf.c].all? { |n| receipt.fetch('outputs').key?(n) }
text = File.read(File.join(config, 'Makefile')).gsub(/\\\n/, ' ')
assignment = lambda do |name|
  matches = text.scan(/^#{Regexp.escape(name)}=(.*)$/)
  abort "expected one literal #{name} assignment" unless matches.size == 1
  matches.first.first.split
end
objects = assignment.call('OBJS')
defines = assignment.call('IDENT')
abort 'nonliteral IDENT flags' unless defines.all? { |s| s.match?(/\A-D[A-Za-z_][A-Za-z0-9_]*(?:=[A-Za-z0-9_]+)?\z/) }
abort 'unsafe OBJS entry' unless objects.all? do |object|
  object.match?(%r{\A(?:\.\./[A-Za-z0-9_.-]+/)?[A-Za-z0-9_.-]+\.o\z})
end
abort 'duplicate OBJS entry' unless objects.uniq.size == objects.size
entries = %w[CFILES SFILES].flat_map do |list|
  assignment.call(list).map do |relative|
    abort "unsafe source path: #{relative}" unless relative.match?(%r{\A\.\./(?:\./)?[A-Za-z_][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+\.[cs]\z})
    relative_source = relative.delete_prefix('../').delete_prefix('./')
    source = File.join(root, relative_source)
    object = File.basename(relative).sub(/\.[cs]\z/, '.o')
    abort "unselected source object: #{object}" unless objects.include?(object)
    {source: source, relative: relative_source, object: object,
     language: list == 'CFILES' ? 'c' : 'asm', present: File.file?(source)}
  end
end
abort 'duplicate selected object names' unless entries.map { |e| e.fetch(:object) }.uniq.size == entries.size
extras = objects - entries.map { |e| e.fetch(:object) }
abort 'OBJS does not contain each selected source object exactly once' unless
  objects.sort == (entries.map { |entry| entry.fetch(:object) } + extras).sort
result = {profile: 'RELEASE', defines: defines, entries: entries,
  object_order: objects,
  special_objects: extras, additional_link_inputs: %w[locore.o ioconf.o vers.o swapgeneric.o],
  warning: 'Archived generated MIG C is not proof of current interface regeneration.'}
File.write(output, JSON.pretty_generate(result) + "\n")
puts "RELEASE selects #{entries.count { |e| e[:language] == 'c' }} C and #{entries.count { |e| e[:language] == 'asm' }} assembly inputs; #{entries.count { |e| !e[:present] }} source files absent; #{extras.size} special object(s)"
