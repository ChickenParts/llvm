#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check original sound-33 library provenance in a normal -pg guest executable.
require 'open3'
require 'optparse'
require_relative 'check-libsys-prof-install'

class LibsysProfSoundRuntimeCheck
  class Failure < StandardError; end

  SOUND_SYMBOLS = {
    '_SNDAlloc' => 'utilsound.o',
    '_SNDFree' => 'utilsound.o',
    '_SNDGetDataPointer' => 'utilsound.o',
    '_SNDBytesToSamples' => 'utilsound.o',
    '_SNDSamplesToBytes' => 'utilsound.o',
    '_SNDSampleCount' => 'utilsound.o',
    '_SNDReadSoundfile' => 'filesound.o',
    '_SNDWriteSoundfile' => 'filesound.o',
    '_SNDConvertSound' => 'convertsound.o',
    '_SNDiMulaw' => 'convertsound.o',
    '_SNDSoundError' => 'sounderror.o'
  }.freeze

  def self.validate_symbol_provenance!(map:, map_path:, archive:)
    lines = map.lines
    object_start = lines.index { |line| line.match?(/\A# Object files:\s*\z/) }
    object_end = lines.index { |line| line.match?(/\A# Sections:\s*\z/) }
    symbols_start = lines.index { |line| line.match?(/\A# Symbols:\s*\z/) }
    raise Failure, 'link map lacks Object files, Sections, or Symbols headings' unless
      object_start && object_end && symbols_start && object_end > object_start &&
      symbols_start > object_end

    objects = {}
    lines[(object_start + 1)...object_end].each do |line|
      match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
      objects[match[1].to_i] = match[2] if match
    end
    archive_path = File.expand_path(archive)
    archive_members = {}
    objects.each do |index, path|
      match = path.match(/\A(.+?)\(([^()]*)\)\z/)
      next unless match
      mapped_archive = File.expand_path(match[1], File.dirname(map_path))
      archive_members[index] = match[2] if mapped_archive == archive_path
    end

    symbols_by_object = Hash.new { |symbols, name| symbols[name] = [] }
    lines[(symbols_start + 1)..].each do |line|
      match = line.match(/\A\S+\s+\S+\s+\[\s*(\d+)\]\s+(\S+)/)
      symbols_by_object[match[2]] << match[1].to_i if match
    end

    SOUND_SYMBOLS.each do |symbol, expected_member|
      indices = symbols_by_object[symbol].uniq
      unless indices.length == 1 && archive_members[indices.first] == expected_member
        mapped = indices.map do |index|
          path = objects[index]
          path ? File.basename(path) : "object[#{index}]"
        end
        raise Failure,
          "link map does not attribute #{symbol} to #{File.basename(archive)}(#{expected_member}) (mapped=#{mapped.join(',')})"
      end
    end
    true
  end

  def self.archive_definitions(nm:, archive:)
    output, status = Open3.capture2e(nm, '--print-file-name', '--format=posix',
                                     '--defined-only', archive)
    raise Failure, "llvm-nm failed for libsys_p.a: #{output.strip}" unless status.success?

    definitions = Hash.new { |symbols, name| symbols[name] = [] }
    output.each_line do |line|
      match = line.match(/\A.+?\[([^\]]+)\]:\s+(\S+)\s+([A-Za-z])\s+/)
      definitions[match[2]] << match[1] if match && match[3] == 'T'
    end
    SOUND_SYMBOLS.each do |symbol, expected_member|
      members = definitions[symbol].uniq
      unless members == [expected_member]
        raise Failure,
          "libsys_p.a definition for #{symbol} is #{members.inspect}; expected only #{expected_member}"
      end
    end
    definitions
  end

  def self.command_output(command, label)
    output, status = Open3.capture2e(*command)
    raise Failure, "#{label} failed: #{output.strip}" unless status.success?
    output
  end

  def self.check!(options)
    %i[nm objdump binary map archive stage_root gcrt0 builtins].each do |key|
      raise Failure, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    %i[nm objdump binary map archive gcrt0 builtins].each do |key|
      raise Failure, "#{key} does not exist: #{options[key]}" unless
        File.file?(options[key])
    end
    raise Failure, "stage root does not exist: #{options[:stage_root]}" unless
      File.directory?(options[:stage_root])
    raise Failure, 'unexpected arguments' unless ARGV.empty?

    map = File.binread(options[:map])
    LibsysProfInstallCheck.validate_link_map!(
      map: map,
      stage_root: options[:stage_root],
      gcrt0_object: options[:gcrt0],
      aggregate_archive: options[:archive],
      builtins_archive: options[:builtins])
    validate_symbol_provenance!(map: map, map_path: options[:map],
                                archive: options[:archive])
    archive_definitions(nm: options[:nm], archive: options[:archive])

    nm_output = command_output([options[:nm], '--format=posix', options[:binary],
                                '--no-sort'], 'llvm-nm')
    LibsysProfInstallCheck.validate_no_undefined_symbols!(nm_output)
    binary_types = {}
    nm_output.each_line do |line|
      fields = line.split
      binary_types[fields[0]] = fields[1] if fields.length >= 3
    end
    missing = SOUND_SYMBOLS.keys.reject { |symbol| binary_types[symbol] == 'T' }
    raise Failure, "guest executable lacks selected sound definitions: #{missing.join(', ')}" unless
      missing.empty?

    objdump_output = command_output(
      [options[:objdump], '--macho', '--private-headers', options[:binary]],
      'llvm-objdump')
    LibsysProfInstallCheck.validate_no_fvmlib!(objdump_output)
    puts "LLVM-NEXTSTEP-LIBSYS-PROF-SOUND-LINK-PASS mapped=#{SOUND_SYMBOLS.length} archive=#{File.basename(options[:archive])}"
  end

  def self.synthetic_map(archive_path)
    members = SOUND_SYMBOLS.values.uniq
    indices = members.each_with_index.to_h { |member, index| [member, index + 1] }
    objects = members.map do |member|
      "[ #{indices.fetch(member)}] #{archive_path}(#{member})"
    end
    symbols = SOUND_SYMBOLS.map do |symbol, member|
      format('0x00001000 0x00000004 [ %2d] %s', indices.fetch(member), symbol)
    end
    (['# Object files:'] + objects + ['# Sections:', '# Symbols:'] + symbols).join("\n") + "\n"
  end

  def self.self_test!
    archive = '/stage/usr/lib/libsys_p.a'
    map_path = '/build/sound.map'
    valid = synthetic_map(archive)
    validate_symbol_provenance!(map: valid, map_path: map_path, archive: archive)

    wrong_member = valid.sub('(utilsound.o)', '(unrelated.o)')
    begin
      validate_symbol_provenance!(map: wrong_member, map_path: map_path,
                                  archive: archive)
      raise Failure, 'wrong-member attribution unexpectedly passed'
    rescue Failure => error
      raise unless error.message.include?('_SNDAlloc')
    end

    sdk_import = valid.sub(archive, '/sdk/usr/lib/libsys_s.a')
    begin
      validate_symbol_provenance!(map: sdk_import, map_path: map_path,
                                  archive: archive)
      raise Failure, 'SDK import archive unexpectedly passed sound provenance validation'
    rescue Failure => error
      raise unless error.message.include?('_SNDAlloc')
    end
    puts 'original libsys PROF sound checker self-test passed (wrong-member and SDK-import cases rejected)'
  end
end

options = {}
OptionParser.new do |parser|
  parser.on('--self-test') { options[:self_test] = true }
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--objdump PATH') { |value| options[:objdump] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--stage-root PATH') { |value| options[:stage_root] = value }
  parser.on('--gcrt0 PATH') { |value| options[:gcrt0] = value }
  parser.on('--builtins PATH') { |value| options[:builtins] = value }
end.parse!

begin
  if options.delete(:self_test)
    raise LibsysProfSoundRuntimeCheck::Failure, 'self-test takes no other options' unless
      options.empty? && ARGV.empty?
    LibsysProfSoundRuntimeCheck.self_test!
  else
    LibsysProfSoundRuntimeCheck.check!(options)
  end
rescue LibsysProfSoundRuntimeCheck::Failure => error
  warn "check-libsys-prof-sound-runtime.rb: #{error.message}"
  exit 1
end
