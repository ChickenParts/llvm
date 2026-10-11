#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Apply the archived next/csu `indr -n $(INDRFILE)` startup-object step.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'rbconfig'

require_relative 'build-libc-static'

module LibcCsuIndr
  class Failure < StandardError; end

  Translation = Struct.new(:bytes, :external_renames, keyword_init: true)

  def self.validate_ind_list_receipt(receipt)
    names = receipt.fetch('ind_list')
    unless names.is_a?(Array) && names.all? do |name|
      name.is_a?(String) && name.match?(/\A_[A-Za-z0-9_]+\z/)
    end
      raise Failure, 'libc static receipt has an invalid IND_LIST'
    end
    unless names == names.uniq.sort
      raise Failure, 'libc static receipt IND_LIST is not unique and sorted'
    end
    canonical = names.empty? ? ''.b : names.join("\n") + "\n"
    digest = Digest::SHA256.hexdigest(canonical)
    unless receipt.fetch('ind_list_sha256') == digest
      raise Failure, 'libc static receipt IND_LIST hash does not match its names'
    end
    names
  rescue KeyError => error
    raise Failure, "libc static receipt is missing #{error.key.inspect}"
  end

  def self.validate_static_receipt!(receipt, raw_object_bytes:,
                                    ind_list_source_bytes: nil)
    expected_raw_hash = receipt.fetch('crt0_object_sha256')
    source_bytes = ind_list_source_bytes || raw_object_bytes
    actual_raw_hash = Digest::SHA256.hexdigest(source_bytes)
    unless expected_raw_hash == actual_raw_hash
      raise Failure, 'raw startup object hash differs from the libc IND_LIST derivation input'
    end

    archive_path = receipt.fetch('archive')
    expected_archive_hash = receipt.fetch('archive_sha256')
    unless archive_path.is_a?(String) && expected_archive_hash.is_a?(String) &&
           expected_archive_hash.match?(/\A[0-9a-f]{64}\z/) &&
           File.file?(archive_path) && !File.directory?(archive_path)
      raise Failure, 'libc static receipt archive path or hash is invalid'
    end
    real_archive_path = File.realpath(archive_path)
    unless archive_path == real_archive_path
      raise Failure, 'libc static receipt archive path is not canonical'
    end
    actual_archive_hash = Digest::SHA256.file(real_archive_path).hexdigest
    unless expected_archive_hash == actual_archive_hash
      raise Failure, 'libc archive bytes differ from the archive recorded in its receipt'
    end
    real_archive_path
  rescue KeyError => error
    raise Failure, "libc static receipt is missing #{error.key.inspect}"
  end

  def self.translate_object(bytes, ind_list:)
    unless ind_list.is_a?(Array)
      raise Failure, 'IND_LIST must be an array of symbol names'
    end
    canonical = ind_list.empty? ? ''.b : ind_list.join("\n") + "\n"
    names = validate_ind_list_receipt(
      'ind_list' => ind_list, 'ind_list_sha256' => Digest::SHA256.hexdigest(canonical)
    )
    aliases = names.to_h { |name| [name, "_#{name}".b] }
    parsed = MachOIndr.parse(bytes)
    if parsed.symtab_offset.nil?
      raise Failure, 'historical indr -n requires an LC_SYMTAB in the startup object'
    end
    external_renames = parsed.symbols.filter_map do |symbol|
      next unless (symbol.type & MachOIndr::N_EXT) != 0 && aliases.key?(symbol.name)
      [symbol.name.dup.force_encoding(Encoding::UTF_8),
       aliases.fetch(symbol.name).dup.force_encoding(Encoding::UTF_8)]
    end.uniq.sort
    translated = MachOIndr.translate_parsed(bytes, parsed, aliases)
    translated_parsed = MachOIndr.parse(translated)
    unless parsed.symbols.map { |symbol| [symbol.type, symbol.section,
                                          symbol.description, symbol.value] } ==
           translated_parsed.symbols.map { |symbol| [symbol.type, symbol.section,
                                                      symbol.description, symbol.value] }
      raise Failure, 'indr -n translation changed nlist attributes or ordering'
    end
    Translation.new(bytes: translated, external_renames: external_renames)
  rescue MachOIndr::Failure => error
    raise Failure, error.message
  end

  def self.validate_original_recipe!(makefile, indr_source)
    make = File.read(makefile)
    unless make.match?(/^INDRFILE=\s*\.\.\/\.\.\/IND_LIST\s*$/) &&
           make.match?(/^\s*indr -n \$\(INDRFILE\) \$\$i x\.o;\s*\\\s*$/) &&
           make.match?(/^\s*mv x\.o \$\$i;\s*\\\s*$/) &&
           make.match?(/^install:\s*DSTROOT clean indr(?:\s|$)/)
      raise Failure, 'archived next/csu Makefile no longer matches the indr -n install recipe'
    end
    source = File.read(indr_source)
    unless source.match?(/if\s*\(nflag\s*==\s*FALSE\s*&&\s*ar_hdrp\s*!=\s*NIL\)/) &&
           source.match?(/if\s*\(nflag\s*==\s*FALSE\)/) &&
           source.match?(/if\s*\(nlistp->n_type\s*&\s*N_EXT\)/) &&
           source.match?(/nlistp->n_un\.n_strx\s*=\s*add_to_string_table\(/)
      raise Failure, 'archived indr.c no longer matches -n external-symbol translation'
    end
    {
      'csu_makefile_sha256' => Digest::SHA256.file(makefile).hexdigest,
      'indr_source_sha256' => Digest::SHA256.file(indr_source).hexdigest
    }
  end

  def self.write!(options)
    raw_path = File.realpath(options.fetch(:raw_object))
    ind_list_source_path = File.realpath(
      options.fetch(:ind_list_source_object, raw_path)
    )
    list_path = File.realpath(options.fetch(:ind_list_receipt))
    makefile_path = File.realpath(options.fetch(:csu_makefile))
    indr_path = File.realpath(options.fetch(:indr_source))
    output_path = File.expand_path(options.fetch(:output))
    receipt_path = File.expand_path(options.fetch(:receipt))
    if [raw_path, list_path, makefile_path, indr_path].include?(output_path) ||
       [raw_path, list_path, makefile_path, indr_path].include?(receipt_path) ||
       output_path == receipt_path
      raise Failure, 'translated startup outputs must not overwrite their inputs'
    end

    receipt_bytes = File.binread(list_path)
    libc_receipt = JSON.parse(receipt_bytes)
    names = validate_ind_list_receipt(libc_receipt)
    recipe_hashes = validate_original_recipe!(makefile_path, indr_path)
    raw_bytes = File.binread(raw_path)
    derivation_bytes = File.binread(ind_list_source_path)
    archive_path = validate_static_receipt!(
      libc_receipt, raw_object_bytes: raw_bytes,
      ind_list_source_bytes: derivation_bytes
    )
    translation = translate_object(raw_bytes, ind_list: names)
    expected = ['_environ', '__environ']
    unless translation.external_renames.include?(expected)
      raise Failure, 'original crt0 translation did not rewrite external _environ to __environ'
    end

    host_command = [RbConfig.ruby, File.realpath(__FILE__),
                    '--raw-object', raw_path,
                    '--ind-list-receipt', list_path,
                    '--csu-makefile', makefile_path,
                    '--indr-source', indr_path]
    if options.key?(:ind_list_source_object)
      host_command.concat(['--ind-list-source-object', ind_list_source_path])
    end
    host_command.concat(['--output', output_path, '--receipt', receipt_path])
    output_record = {
      'format' => 'NeXT libc CSU indr -n startup receipt v1',
      'historical_command' => 'indr -n $(INDRFILE) input x.o; mv x.o input',
      'host_command' => host_command,
      'translation_semantics' =>
        'apply the libc archive IND_LIST mapping to matching N_EXT entries only; -n suppresses alias-object generation',
      'raw_startup_object' => raw_path,
      'raw_startup_sha256' => Digest::SHA256.hexdigest(raw_bytes),
      'ind_list_derivation_object' => ind_list_source_path,
      'ind_list_derivation_object_sha256' => Digest::SHA256.hexdigest(derivation_bytes),
      'libc_static_receipt' => list_path,
      'libc_static_receipt_sha256' => Digest::SHA256.hexdigest(receipt_bytes),
      'libc_static_archive' => archive_path,
      'libc_static_archive_sha256' => libc_receipt.fetch('archive_sha256'),
      'ind_list_sha256' => libc_receipt.fetch('ind_list_sha256'),
      'ind_list_count' => names.length,
      'translated_external_symbols' => translation.external_renames,
      'recipe_sources' => recipe_hashes.merge(
        'csu_makefile' => makefile_path,
        'indr_source' => indr_path
      ),
      'adapter' => {
        'path' => File.realpath(__FILE__),
        'sha256' => Digest::SHA256.file(__FILE__).hexdigest,
        'ruby_interpreter' => RbConfig.ruby,
        'ruby_version' => RUBY_VERSION,
        'mach_o_translator' => File.realpath(File.join(__dir__, 'build-libc-static.rb')),
        'mach_o_translator_sha256' => Digest::SHA256.file(
          File.join(__dir__, 'build-libc-static.rb')
        ).hexdigest
      },
      'output' => output_path,
      'output_sha256' => Digest::SHA256.hexdigest(translation.bytes)
    }
    write_atomically(output_path, translation.bytes)
    write_atomically(receipt_path, JSON.pretty_generate(output_record) + "\n")
    puts "Translated original CSU startup with indr -n: #{translation.external_renames.length} external symbol(s) renamed"
  rescue KeyError => error
    raise Failure, "missing required input: #{error.key.inspect}"
  rescue JSON::ParserError => error
    raise Failure, "invalid libc static receipt: #{error.message}"
  end

  def self.write_atomically(path, bytes)
    FileUtils.mkdir_p(File.dirname(path))
    temporary = "#{path}.tmp-#{Process.pid}"
    File.binwrite(temporary, bytes)
    File.rename(temporary, path)
  ensure
    FileUtils.rm_f(temporary) if temporary
  end
  private_class_method :write_atomically
end

def self_test!
  input = MachOIndr.self_test_object
  result = LibcCsuIndr.translate_object(input, ind_list: ['_rename_me'])
  names = MachOIndr.parse(result.bytes).symbols.map(&:name)
  raise "indr -n fixture names mismatch: #{names.inspect}" unless
    names == %w[__rename_me _rename_me _rename_me _keep_me].map(&:b)
  raise 'indr -n fixture did not preserve its relocation bytes' unless
    input.byteslice(184, 16) == result.bytes.byteslice(184, 16)
  puts 'original CSU indr -n translation self-test passed'
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'translate-libc-csu-indr.rb --raw-object FILE --ind-list-receipt FILE --csu-makefile FILE --indr-source FILE --output FILE --receipt FILE'
      parser.on('--raw-object FILE') { |value| options[:raw_object] = value }
      parser.on('--ind-list-source-object FILE') do |value|
        options[:ind_list_source_object] = value
      end
      parser.on('--ind-list-receipt FILE') { |value| options[:ind_list_receipt] = value }
      parser.on('--csu-makefile FILE') { |value| options[:csu_makefile] = value }
      parser.on('--indr-source FILE') { |value| options[:indr_source] = value }
      parser.on('--output FILE') { |value| options[:output] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--self-test') { options[:self_test] = true }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    if options[:self_test]
      self_test!
    else
      required = %i[raw_object ind_list_receipt csu_makefile indr_source output receipt]
      missing = required.reject { |key| options.key?(key) }
      abort "missing required options: #{missing.join(', ')}" unless missing.empty?
      LibcCsuIndr.write!(options)
    end
  rescue StandardError => error
    warn "original CSU indr -n translation failed: #{error.message}"
    exit 1
  end
end
