#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
root = ARGV.fetch(0)
abort 'unexpected arguments' unless ARGV.size == 1
{
  'Makefile' => 'b3154c005ebb65c76cc09221fe5dd2cfe79f263f4d8113fde0a5681e82abd92d',
  'NXFaxPaperBox.m' => 'ddc3cfc130cab204ff57563af1c007a149be58e0b0aaffee8b1c5f008e2bfc0b',
  'NXLazyBrowserCell.m' => '180c27554a347257103eceae053cae4e9244de77ab1d1e55fa8c4adb16122951',
  'QueryCell.m' => '50b79124d8479aaf453957e8da31909fcad3efe9d1714f605914990de58bae1d'
}.each do |name, expected|
  path = File.join(root, name)
  abort "AppKit input mismatch: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == expected
end
makefile = File.read(File.join(root, 'Makefile'))
group = makefile.match(/^PRIVATE_CLASSES\s*=\s*\\\n((?:[^\n]*\\\n)*[^\n]*)/) or abort 'PRIVATE_CLASSES group missing'
members = group[1].scan(/\b[A-Za-z0-9_]+\.m\b/)
%w[NXFaxPaperBox.m NXLazyBrowserCell.m QueryCell.m].each do |name|
  abort "#{name} is not an original PRIVATE_CLASSES member" unless members.include?(name)
end
puts 'Original AppKit Makefile and selected sources verified'
