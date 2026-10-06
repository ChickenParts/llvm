#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the original NeXT libc memcpy routine and resolve target compiler-rt.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require_relative 'prepare-standalone-asm'

module NextStandaloneRuntime
  module_function

  SOURCE_RELATIVE = 'next/ansi/memcpy.s'.freeze
  MAKEFILE_RELATIVE = 'next/ansi/Makefile'.freeze
  SOURCE_SHA256 = '76e395f81ed384847ad745a1f6d0f6b4f5884a024200762cec3f1d07ea696432'.freeze
  MAKEFILE_SHA256 = '517da6a1cb34014b01a88f560de832d752505f5c7894828d3dc6bf18ae3bdde6'.freeze
  MAKEFILE_RECIPE = [
    '@rm -f x.s',
    '$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s',
    '$(AS) x.s -o $@',
    '@rm -f x.s'
  ].freeze
  EXPECTED_INSTRUCTIONS = 37
  EXPECTED_DATA_BYTES = 0
  EXPECTED_GLOBALS = %w[_memcpy].freeze
  EXPECTED_OPCODE_COUNTS = {
    'addl' => 1, 'andl' => 2, 'btst' => 2, 'cmpl' => 1, 'dbeq' => 1,
    'jeq' => 3, 'jge' => 1, 'jle' => 1, 'jmp' => 1, 'jra' => 1,
    'lsrl' => 1, 'movb' => 2, 'movl' => 14, 'movw' => 1, 'negl' => 2,
    'rts' => 1, 'subl' => 1, 'subql' => 1
  }.freeze
  REQUIRED_COMPILER_RT_SYMBOLS = %w[___modsi3 ___umodsi3].freeze
  TARGET = 'm68k-next-nextstep'.freeze
  OUTPUT_ROOT = NextStandaloneAssembly::OUTPUT_ROOT

  def require_condition(condition, message)
    raise ArgumentError, message unless condition
  end

  def path_within?(path, root)
    expanded_path = File.expand_path(path)
    expanded_root = File.expand_path(root)
    expanded_path == expanded_root || expanded_path.start_with?("#{expanded_root}#{File::SEPARATOR}")
  end

  def verify_pinned_input!(path, expected_sha256, label)
    require_condition(File.file?(path), "missing original #{label}: #{path}")
    actual_sha256 = Digest::SHA256.file(path).hexdigest
    unless actual_sha256 == expected_sha256
      raise ArgumentError,
            "original #{label} SHA-256 mismatch: expected #{expected_sha256}, got #{actual_sha256}"
    end
    actual_sha256
  end

  def historical_recipe(makefile)
    lines = makefile.lines
    index = lines.index { |line| line.match?(/\A\.s\.o:\s*\z/) }
    raise ArgumentError, 'original NeXT libc Makefile has no .s.o recipe' unless index

    lines.drop(index + 1).take_while do |line|
      line.start_with?("\t") || line.strip.empty?
    end.map(&:strip).reject(&:empty?)
  end

  def verify_historical_recipe!(makefile_path)
    contents = File.read(makefile_path)
    actual_sha256 = verify_pinned_input!(makefile_path, MAKEFILE_SHA256,
                                         'NeXT libc Makefile')
    require_condition(contents.include?('SFILES=') && contents.include?('memcpy.s'),
                      'original NeXT libc Makefile no longer lists memcpy.s')
    actual_recipe = historical_recipe(contents)
    require_condition(actual_recipe == MAKEFILE_RECIPE,
                      "original memcpy preprocessing recipe changed: #{actual_recipe.inspect}")
    [actual_sha256, actual_recipe]
  end

  def preprocessor_command(clang, sysroot, source_path, preprocessed_path,
                           depfile, dependency_target)
    [
      clang, "--target=#{TARGET}", "--sysroot=#{sysroot}", '-mcpu=M68040',
      '-MD', '-MT', dependency_target, '-E', '-DASSEMBLER',
      '-MF', depfile, '-o', preprocessed_path, File.basename(source_path)
    ]
  end

  def prepare_memcpy(libc_root:, sysroot:, clang:, output_dir:)
    root = File.realpath(libc_root)
    sdk = File.realpath(sysroot)
    clang_path = File.realpath(clang)
    source_path = File.realpath(File.join(root, SOURCE_RELATIVE))
    makefile_path = File.realpath(File.join(root, MAKEFILE_RELATIVE))
    require_condition(path_within?(source_path, root),
                      'original memcpy source resolves outside NEXT_LIBC_ROOT')
    require_condition(path_within?(makefile_path, root),
                      'original libc Makefile resolves outside NEXT_LIBC_ROOT')

    source_sha256 = verify_pinned_input!(source_path, SOURCE_SHA256, 'memcpy.s')
    makefile_sha256, recipe = verify_historical_recipe!(makefile_path)
    output = NextStandaloneAssembly.check_output_path!(output_dir,
      [root, sdk, clang_path, File.realpath(__FILE__),
       File.realpath(File.join(__dir__, 'prepare-standalone-asm.rb'))])
    source_directory = File.dirname(source_path)
    preprocessed_path = File.join(output, 'memcpy.pp.s')
    depfile = File.join(output, 'memcpy.d')
    translated_path = File.join(output, 'memcpy.translated.s')
    receipt_path = File.join(output, 'memcpy.provenance.json')
    command = preprocessor_command(clang_path, sdk, source_path,
                                   preprocessed_path, depfile, translated_path)
    NextStandaloneAssembly.run_command(command, chdir: source_directory,
                                       label: 'preprocess original libc memcpy.s')
    NextStandaloneAssembly.verify_dependencies!(depfile, source_directory, [source_path])

    # Reuse the already-reviewed 68k syntax translator. Inventory is pinned
    # here because this routine comes from NeXTSrc, not the Mach standalone
    # assembly manifest handled by prepare-standalone-asm.rb.
    translation = NextStandaloneAssembly.translate_with_stats(
      File.read(preprocessed_path), source_name: 'next/libc.s', verify_inventory: false
    )
    require_condition(translation.fetch(:globals) == EXPECTED_GLOBALS,
                      "original memcpy global symbol set changed: #{translation.fetch(:globals).inspect}")
    unless translation.fetch(:instruction_count) == EXPECTED_INSTRUCTIONS &&
           translation.fetch(:instructions) == EXPECTED_OPCODE_COUNTS
      raise ArgumentError, 'original memcpy instruction inventory changed'
    end
    require_condition(translation.fetch(:data_bytes) == EXPECTED_DATA_BYTES,
                      'original memcpy data inventory changed')
    File.write(translated_path, translation.fetch(:translated))

    require_condition(verify_pinned_input!(source_path, SOURCE_SHA256, 'memcpy.s') == source_sha256,
                      'original memcpy source changed during staging')
    require_condition(verify_pinned_input!(makefile_path, MAKEFILE_SHA256,
                                          'NeXT libc Makefile') == makefile_sha256,
                      'original libc Makefile changed during staging')

    receipt = {
      'schema_version' => 1,
      'adapter' => 'prepare-standalone-runtime',
      'adapter_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
      'source_root' => root,
      'source_relative' => SOURCE_RELATIVE,
      'source_path' => source_path,
      'source_sha256' => source_sha256,
      'expected_source_sha256' => SOURCE_SHA256,
      'historical_makefile' => makefile_path,
      'historical_makefile_sha256' => makefile_sha256,
      'expected_makefile_sha256' => MAKEFILE_SHA256,
      'historical_recipe' => recipe,
      'sysroot' => sdk,
      'tools' => {
        'clang' => {'path' => clang_path, 'sha256' => Digest::SHA256.file(clang_path).hexdigest}
      },
      'preprocessor_command' => command,
      'preprocessed' => {
        'path' => preprocessed_path,
        'sha256' => Digest::SHA256.file(preprocessed_path).hexdigest
      },
      'translated' => {
        'path' => translated_path,
        'sha256' => Digest::SHA256.file(translated_path).hexdigest
      },
      'inventory' => {
        'instructions' => translation.fetch(:instructions),
        'instruction_count' => translation.fetch(:instruction_count),
        'globals' => translation.fetch(:globals),
        'labels' => translation.fetch(:labels),
        'data_bytes' => translation.fetch(:data_bytes)
      },
      'outputs' => [preprocessed_path, depfile, translated_path, receipt_path]
    }
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    receipt['receipt_path'] = receipt_path
    receipt
  end

  def compiler_rt_builtins(clang:, llvm_nm:, toolchain_root:)
    clang_path = File.realpath(clang)
    nm_path = File.realpath(llvm_nm)
    root = File.realpath(toolchain_root)
    command = [clang_path, "--target=#{TARGET}", '-mcpu=M68040',
               '--rtlib=compiler-rt', '-print-libgcc-file-name']
    stdout, stderr, status = Open3.capture3(*command)
    raise ArgumentError, "compiler-rt archive query failed: #{stderr.strip}" unless status.success?

    paths = stdout.lines.map(&:strip).reject(&:empty?)
    require_condition(paths.length == 1, "compiler-rt query returned #{paths.length} paths")
    archive = File.realpath(paths.fetch(0))
    require_condition(path_within?(archive, root),
                      "compiler-rt archive resolves outside NEXT_TOOLCHAIN_ROOT: #{archive}")
    symbols, nm_stderr, nm_status = Open3.capture3(nm_path, '--defined-only', archive)
    raise ArgumentError, "compiler-rt symbol inspection failed: #{nm_stderr.strip}" unless nm_status.success?

    missing = REQUIRED_COMPILER_RT_SYMBOLS.reject do |symbol|
      symbols.match?(/(?:^|\s)#{Regexp.escape(symbol)}\s*$/)
    end
    require_condition(missing.empty?,
                      "compiler-rt archive is missing required standalone builtins: #{missing.join(', ')}")
    archive
  end

  def run_cli(arguments)
    command = arguments.shift
    options = {}
    case command
    when 'prepare-memcpy'
      OptionParser.new do |parser|
        parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
        parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
        parser.on('--clang PATH') { |value| options[:clang] = value }
        parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
      end.parse!(arguments)
      required = %i[libc_root sysroot clang output_dir]
      missing = required.reject { |key| options[key] }
      raise ArgumentError, "prepare-memcpy requires #{missing.join(', ')}" unless missing.empty?

      receipt = prepare_memcpy(**options)
      puts "Prepared #{SOURCE_RELATIVE}: #{receipt.fetch('source_sha256')} -> " \
           "#{receipt.dig('translated', 'sha256')}"
    when 'compiler-rt-builtins'
      OptionParser.new do |parser|
        parser.on('--clang PATH') { |value| options[:clang] = value }
        parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
        parser.on('--toolchain-root PATH') { |value| options[:toolchain_root] = value }
      end.parse!(arguments)
      required = %i[clang llvm_nm toolchain_root]
      missing = required.reject { |key| options[key] }
      raise ArgumentError, "compiler-rt-builtins requires #{missing.join(', ')}" unless missing.empty?

      puts compiler_rt_builtins(**options)
    else
      raise ArgumentError, 'expected prepare-memcpy or compiler-rt-builtins'
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    NextStandaloneRuntime.run_cli(ARGV)
  rescue StandardError => error
    warn "prepare-standalone-runtime: #{error.message}"
    exit 1
  end
end
