#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reproduce the archived PROF gmon.o recipe without instrumenting the profiler.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'shellwords'

module NextLibcGmonProf
  class Failure < StandardError; end

  PINNED_INPUTS = {
    'next/gen/Makefile' => '1a5768addd10f38e68159fbc946544f60d162708bf858318c4aeed904efa6939',
    'next/gen/gmon.c' => 'e96b44b148a747e0fd5930dcab2ca95d22f973d24742bc85d995303c1799e487',
    'next/gen/gmon.h' => '8f878c6e5397f8f97d4cf736602b7387c43e496416ccb9ac55c5ca58708f8d81',
    'next/gen/gmon.ex' => '544697bb677fd03f42ea44cc848971cd14e1bb55f74457c45ba4d41ba3495478'
  }.freeze
  STAGED_RELATIVE = 'next/gen/gmon.c'.freeze
  EX_SCRIPT = "g/_mcount/s//mcount/g\nw\nq\n".freeze

  module_function

  def require_condition(condition, message)
    raise Failure, message unless condition
  end

  def verify_inputs!(libc_root)
    root = File.realpath(libc_root)
    PINNED_INPUTS.to_h do |relative, expected|
      path = File.join(root, 'libc', relative)
      require_condition(File.file?(path), "missing original profiler input: #{path}")
      actual = Digest::SHA256.file(path).hexdigest
      require_condition(actual == expected,
                        "original profiler input hash changed for #{relative}: expected #{expected}, got #{actual}")
      [relative, { 'path' => path, 'sha256' => actual }]
    end
  end

  def verify_recipe!(makefile)
    text = File.read(makefile)
    require_condition(text.include?('BUILDS= STD PROF'),
                      'original next/gen Makefile no longer builds STD and PROF')
    require_condition(text.include?('PROF_COPTS= -O -pg'),
                      'original next/gen PROF compiler flags changed')
    require_condition(text.include?('cc -MD -O -S $(CFLAGS) -O ../gmon.c;'),
                      'original PROF gmon.c recipe must compile uninstrumented with -O')
    require_condition(text.include?('ex - gmon.s < ../gmon.ex'),
                      'original PROF gmon assembly no longer uses gmon.ex')
    require_condition(text.include?('ld -X -r -o x.o gmon.o'),
                      'original PROF gmon recipe no longer performs ld -X -r')
    true
  end

  def verify_staged_source!(inputs_path, staged_source)
    inputs = JSON.parse(File.read(inputs_path))
    record = inputs.fetch('sources').fetch(STAGED_RELATIVE)
    require_condition(record.fetch('input_sha256') == PINNED_INPUTS.fetch(STAGED_RELATIVE),
                      'staged gmon.c receipt does not name the pinned original source')
    actual = Digest::SHA256.file(staged_source).hexdigest
    require_condition(record.fetch('output_sha256') == actual,
                      'staged gmon.c bytes differ from their compatibility receipt')
    {
      'path' => File.realpath(staged_source),
      'input_sha256' => record.fetch('input_sha256'),
      'output_sha256' => actual,
      'adapter_receipt' => File.realpath(inputs_path),
      'adapter_receipt_sha256' => Digest::SHA256.file(inputs_path).hexdigest
    }
  rescue KeyError => error
    raise Failure, "staged gmon.c receipt is missing #{error.key.inspect}"
  rescue JSON::ParserError => error
    raise Failure, "invalid staged gmon.c receipt: #{error.message}"
  end

  def rewrite_assembly!(raw_assembly, translated_assembly)
    raw = File.binread(raw_assembly)
    token_count = raw.scan('_mcount').length
    require_condition(token_count == 2,
                      "expected the gmon.ex symbol/global pair _mcount, found #{token_count} occurrences")
    require_condition(raw.match?(/^\s*\.globl\s+_mcount\b/) &&
                        raw.match?(/^_mcount:/),
                      'generated gmon assembly lacks the expected _mcount global and definition')
    translated = raw.gsub('_mcount', 'mcount')
    require_condition(!translated.include?('_mcount') &&
                        translated.match?(/^\s*\.globl\s+mcount\b/) &&
                        translated.match?(/^mcount:/),
                      'gmon.ex transformation did not produce the bare mcount symbol')
    FileUtils.mkdir_p(File.dirname(translated_assembly))
    File.binwrite(translated_assembly, translated)
    {
      'raw_path' => File.realpath(raw_assembly),
      'raw_sha256' => Digest::SHA256.hexdigest(raw),
      'translated_path' => File.realpath(translated_assembly),
      'translated_sha256' => Digest::SHA256.hexdigest(translated),
      'gmon_ex_replacements' => token_count
    }
  end

  def compiler_command(options, raw_assembly, depfile)
    include_dirs = [
      File.join(options.fetch(:adapter_dir), 'next-gen-headers'),
      options.fetch(:adapter_dir),
      File.join(options.fetch(:libc_root), 'libc', 'next', 'gen'),
      File.join(options.fetch(:libc_root), 'libc'),
      options.fetch(:public_include_dir),
      options.fetch(:compiler_include_dir),
      File.join(options.fetch(:sysroot), 'usr', 'include')
    ]
    command = [options.fetch(:clang), "--target=m68k-next-nextstep",
               "--sysroot=#{options.fetch(:sysroot)}"]
    command << options.fetch(:resource_dir_flag) if options[:resource_dir_flag]
    command.concat(%w[
      -Wno-extra-tokens -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings
      -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables
      -fno-asynchronous-unwind-tables -msoft-float -fno-omit-frame-pointer
      -O -S -MD
    ])
    command.concat(['-MF', depfile, '-MT', 'gmon.prof.o'])
    include_dirs.each { |directory| command.concat(['-I', directory]) }
    command.concat([options.fetch(:staged_source), '-o', raw_assembly])
    command
  end

  def parse_depfile(path)
    text = File.read(path).gsub(/\\\r?\n/, ' ')
    _target, dependencies = text.split(/:\s*/, 2)
    require_condition(dependencies, 'Clang emitted an invalid profiler runtime depfile')
    dependencies.split.map do |dependency|
      require_condition(File.file?(dependency), "missing gmon compile dependency: #{dependency}")
      { 'path' => File.realpath(dependency),
        'sha256' => Digest::SHA256.file(dependency).hexdigest }
    end
  end

  def build!(options)
    libc_root = File.realpath(options.fetch(:libc_root))
    inputs = verify_inputs!(libc_root)
    makefile = File.join(libc_root, 'libc', 'next', 'gen', 'Makefile')
    verify_recipe!(makefile)
    staged_source = options.fetch(:staged_source)
    staged_record = verify_staged_source!(options.fetch(:adapter_receipt), staged_source)
    output_dir = File.expand_path(options.fetch(:output_dir))
    allowed_root = File.realpath('/mnt/build/llvm')
    require_condition(output_dir.start_with?("#{allowed_root}/"),
                      "profiler runtime outputs must remain under #{allowed_root}")
    FileUtils.mkdir_p(output_dir)
    raw_assembly = File.join(output_dir, 'gmon.generated.s')
    translated_assembly = File.join(output_dir, 'gmon.prof.s')
    depfile = File.join(output_dir, 'gmon.prof.d')
    receipt_path = File.join(output_dir, 'gmon-prof-runtime-receipt.json')
    command = compiler_command(options, raw_assembly, depfile)
    require_condition(!command.include?('-pg'),
                      'original PROF gmon runtime must not be instrumented')
    require_condition(command.include?('-fno-omit-frame-pointer'),
                      'gmon runtime must preserve the A6 frame chain used by mcount')
    puts "Running: #{Shellwords.join(command)}"
    stdout, stderr, status = Open3.capture3(*command)
    $stdout.write(stdout) unless stdout.empty?
    $stderr.write(stderr) unless stderr.empty?
    require_condition(status.success?,
                      "compiling the original uninstrumented gmon runtime failed with status #{status.exitstatus}")
    require_condition(File.file?(raw_assembly), 'Clang produced no gmon assembly')
    require_condition(File.file?(depfile), 'Clang produced no gmon dependency file')
    verify_recipe!(makefile)
    ex_path = File.join(libc_root, 'libc', 'next', 'gen', 'gmon.ex')
    ex_hash = Digest::SHA256.file(ex_path).hexdigest
    require_condition(ex_hash == PINNED_INPUTS.fetch('next/gen/gmon.ex'),
                      'archived gmon.ex changed during profiler staging')
    assembly_record = rewrite_assembly!(raw_assembly, translated_assembly)
    compiler = File.realpath(options.fetch(:clang))
    version, version_error, version_status = Open3.capture3(compiler, '--version')
    require_condition(version_status.success?, 'could not query Clang version for profiler receipt')
    receipt = {
      'format' => 'NeXT libc-34.1 PROF gmon runtime receipt v1',
      'historical_recipe' => 'cc -MD -O -S $(CFLAGS) -O ../gmon.c; ex - gmon.s < ../gmon.ex; as; ld -X -r',
      'profile' => 'PROF runtime, intentionally uninstrumented',
      'frame_pointer_reason' => 'the original mcount implementation reads the caller A6 frame chain',
      'original_inputs' => inputs,
      'makefile_recipe_sha256' => Digest::SHA256.file(makefile).hexdigest,
      'staged_source' => staged_record,
      'gmon_ex' => { 'path' => ex_path, 'sha256' => ex_hash,
                     'replacement_count' => assembly_record.fetch('gmon_ex_replacements') },
      'compiler' => {
        'path' => compiler,
        'sha256' => Digest::SHA256.file(compiler).hexdigest,
        'version' => version.strip,
        'version_stderr' => version_error.strip
      },
      'command' => command,
      'compile_flags_include_pg' => false,
      'include_dependencies' => parse_depfile(depfile),
      'depfile' => { 'path' => depfile,
                     'sha256' => Digest::SHA256.file(depfile).hexdigest },
      'assembly' => assembly_record,
      'adapter' => {
        'path' => File.realpath(__FILE__),
        'sha256' => Digest::SHA256.file(__FILE__).hexdigest,
        'ruby' => RbConfig.ruby,
        'ruby_version' => RUBY_VERSION
      }
    }
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "Staged original uninstrumented gmon assembly: #{receipt_path}"
  rescue KeyError => error
    raise Failure, "missing required profiler input: #{error.key.inspect}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'prepare-libc-gmon-prof.rb --libc-root DIR --adapter-dir DIR --adapter-receipt FILE --staged-source FILE --public-include-dir DIR --compiler-include-dir DIR --sysroot DIR --clang FILE --output-dir DIR [--resource-dir-flag ARG]'
      parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
      parser.on('--adapter-dir DIR') { |value| options[:adapter_dir] = value }
      parser.on('--adapter-receipt FILE') { |value| options[:adapter_receipt] = value }
      parser.on('--staged-source FILE') { |value| options[:staged_source] = value }
      parser.on('--public-include-dir DIR') { |value| options[:public_include_dir] = value }
      parser.on('--compiler-include-dir DIR') { |value| options[:compiler_include_dir] = value }
      parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
      parser.on('--clang FILE') { |value| options[:clang] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--resource-dir-flag ARG') { |value| options[:resource_dir_flag] = value }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    required = %i[libc_root adapter_dir adapter_receipt staged_source
                  public_include_dir compiler_include_dir sysroot clang output_dir]
    missing = required.reject { |key| options.key?(key) }
    abort "missing required options: #{missing.join(', ')}" unless missing.empty?
    NextLibcGmonProf.build!(options)
  rescue StandardError => error
    warn "original libc PROF gmon staging failed: #{error.message}"
    exit 1
  end
end
