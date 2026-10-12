#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the original libsys PROF install and exercise the normal Clang driver.

require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'tmpdir'
require 'find'

require_relative 'check-libsys-prof-install'

module LibsysProfInstallBuilder
  Check = LibsysProfInstallCheck
  Failure = Check::Failure

  module_function

  def require_condition(condition, message)
    raise Failure, message unless condition
  end

  def sha256(path)
    Check.sha256(path)
  end

  def canonical_file(path, label)
    Check.canonical_file(path, label)
  end

  def canonical_tool(path, label)
    Check.canonical_tool(path, label)
  end

  def canonical_directory(path, label)
    Check.canonical_directory(path, label)
  end

  def validate_output!(path, build_root, protected_roots, label, directory: false)
    if directory
      Check.validate_build_path!(path, build_root, protected_roots, label)
    else
      Check.validate_output_file!(path, build_root, protected_roots, label)
    end
  end

  def copy_tree(source, destination)
    source_real = canonical_directory(source, 'SDK include source')
    FileUtils.mkdir_p(destination)
    Find.find(source_real) do |path|
      next if path == source_real
      relative = path.delete_prefix(source_real + File::SEPARATOR)
      relative = Check.safe_relative_path(relative, 'staged SDK include path')
      stat = File.lstat(path)
      raise Failure, "SDK include source contains a symlink: #{relative}" if stat.symlink?
      target = File.join(destination, relative)
      if stat.directory?
        FileUtils.mkdir_p(target, mode: stat.mode & 0o777)
      elsif stat.file?
        FileUtils.mkdir_p(File.dirname(target))
        FileUtils.cp(path, target, preserve: true)
      else
        raise Failure, "SDK include source contains unsupported entry: #{relative}"
      end
    end
  end

  def copy_file(source, destination, label)
    source_real = canonical_file(source, label)
    FileUtils.mkdir_p(File.dirname(destination))
    FileUtils.cp(source_real, destination, preserve: true)
    destination
  end

  def stage!(aggregate_archive:, aggregate_receipt:, gcrt0_object:, gcrt0_validation:,
             sdk_root:, build_root:, stage_root:, stage_receipt:)
    # Validate every immutable input and every output boundary before creating
    # or replacing anything under the generated stage directory.
    aggregate = Check.validate_aggregate_receipt!(archive: aggregate_archive,
                                                   receipt: aggregate_receipt)
    Check.validate_gcrt0_receipt!(object: gcrt0_object, receipt: gcrt0_validation)
    sdk = canonical_directory(sdk_root, 'NeXT SDK root')
    include_source = canonical_directory(File.join(sdk, 'usr/include'), 'SDK include source')
    build = canonical_directory(build_root, 'install build root')
    protected = [sdk, aggregate_archive, aggregate_receipt, gcrt0_object,
                 gcrt0_validation, __dir__]
    stage = validate_output!(stage_root, build, protected, 'install stage root', directory: true)
    stage_receipt = File.expand_path(stage_receipt)
    Check.reject_symlink_components!(stage_receipt, 'install stage receipt')
    require_condition(Check.inside?(stage_receipt, stage),
      'install stage receipt must be inside the stage root')
    require_condition(stage_receipt != stage, 'install stage receipt must be a file path')

    include_records = Check.tree_records(include_source)
    include_digest = Check.tree_digest(include_records)
    archive_real = canonical_file(aggregate_archive, 'libsys PROF aggregate archive')
    gcrt0_real = canonical_file(gcrt0_object, 'libc PROF GCRT0 object')

    temporary = "#{stage}.tmp"
    Check.reject_symlink_components!(temporary, 'temporary install stage')
    if File.exist?(temporary) || File.symlink?(temporary)
      raise Failure, "temporary install stage already exists: #{temporary}"
    end
    FileUtils.mkdir_p(temporary)
    begin
      copy_tree(include_source, File.join(temporary, 'usr/include'))
      copy_file(archive_real, File.join(temporary, 'usr/lib/libsys_p.a'),
                'libsys PROF aggregate archive')
      copy_file(gcrt0_real, File.join(temporary, 'usr/lib/gcrt0.o'),
                'libc PROF GCRT0 object')
      staged_archive = File.join(temporary, 'usr/lib/libsys_p.a')
      staged_gcrt0 = File.join(temporary, 'usr/lib/gcrt0.o')
      staged_files = [
        { 'path' => 'usr/lib/libsys_p.a', 'sha256' => sha256(staged_archive) },
        { 'path' => 'usr/lib/gcrt0.o', 'sha256' => sha256(staged_gcrt0) }
      ]
      require_condition(staged_files[0]['sha256'] == sha256(archive_real),
                        'staged libsys_p.a hash differs before install')
      require_condition(staged_files[1]['sha256'] == sha256(gcrt0_real),
                        'staged gcrt0.o hash differs before install')
      stage_record = {
        'format' => Check::STAGE_FORMAT,
        'profile' => 'PROF',
        'scope' => 'private normal-driver sysroot; source-derived libsys_p.a and validated gcrt0.o',
        'stage_root' => stage,
        'aggregate' => {
          'archive_path' => archive_real,
          'archive_sha256' => sha256(archive_real),
          'receipt_path' => File.realpath(aggregate_receipt),
          'receipt_sha256' => sha256(aggregate_receipt)
        },
        'gcrt0' => {
          'object_path' => gcrt0_real,
          'object_sha256' => sha256(gcrt0_real),
          'validation_path' => File.realpath(gcrt0_validation),
          'validation_sha256' => sha256(gcrt0_validation)
        },
        'sdk_include' => {
          'source_path' => include_source,
          'tree_sha256' => include_digest,
          'files' => include_records
        },
        'staged_files' => staged_files
      }
      # Replacement occurs only after all source and copied-file checks pass.
      FileUtils.rm_rf(stage) if File.exist?(stage)
      FileUtils.mv(temporary, stage)
      Check.safe_write(stage_receipt, JSON.pretty_generate(stage_record) + "\n")
      Check.validate_stage_receipt!(stage_receipt: stage_receipt, stage_root: stage,
                                    aggregate_archive: archive_real,
                                    gcrt0_object: gcrt0_real)
      puts "Staged original libsys PROF install: #{stage}"
      puts "Receipt: #{stage_receipt}"
      stage_record
    rescue Exception
      FileUtils.rm_rf(temporary) if File.exist?(temporary) || File.symlink?(temporary)
      raise
    end
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid libsys PROF install staging request: #{error.message}"
  end

  def capture!(arguments, description)
    stdout, stderr, status = Open3.capture3(*arguments)
    raise Failure, "#{description} failed: #{stderr.strip}" unless status.success?
    [stdout, stderr]
  end

  def tool_record(path, label)
    real = canonical_file(path, label)
    stdout, stderr, status = Open3.capture3(real, '--version')
    raise Failure, "could not query #{label}: #{stderr.strip}" unless status.success?
    {
      'path' => real,
      'sha256' => sha256(real),
      'version' => (stdout.lines.first || stderr.lines.first || '').strip
    }
  end

  def driver_link!(compiler:, compiler_target:, stage_root:, stage_receipt:,
                   aggregate_archive:, gcrt0_object:, builtins_archive:, source:,
                   build_root:, output:, map:, trace:, receipt:, llvm_nm:, llvm_objdump:)
    stage = canonical_directory(stage_root, 'libsys PROF stage root')
    source_real = canonical_file(source, 'normal PROF caller source')
    builtins_real = canonical_file(builtins_archive, 'compiler builtins archive')
    compiler_real = canonical_tool(compiler, 'normal PROF Clang compiler')
    nm_real = canonical_tool(llvm_nm, 'llvm-nm')
    objdump_real = canonical_tool(llvm_objdump, 'llvm-objdump')
    Check.validate_stage_receipt!(stage_receipt: stage_receipt, stage_root: stage,
                                  aggregate_archive: aggregate_archive,
                                  gcrt0_object: gcrt0_object)
    build = canonical_directory(build_root, 'install build root')
    output_real = validate_output!(output, build,
      [stage, source_real, compiler_real, builtins_real, nm_real, objdump_real],
      'normal PROF output')
    map_real = validate_output!(map, build,
      [stage, source_real, compiler_real, builtins_real, nm_real, objdump_real],
      'normal PROF link map')
    trace_real = validate_output!(trace, build,
      [stage, source_real, compiler_real, builtins_real, nm_real, objdump_real],
      'normal PROF driver trace')
    receipt_real = validate_output!(receipt, build,
      [stage, source_real, compiler_real, builtins_real, nm_real, objdump_real],
      'normal PROF acceptance receipt')
    Check.validate_output_file_path!(output_real, 'normal PROF output')
    Check.validate_output_file_path!(map_real, 'normal PROF link map')
    Check.validate_output_file_path!(trace_real, 'normal PROF driver trace')
    Check.validate_output_file_path!(receipt_real, 'normal PROF acceptance receipt')
    [output_real, map_real, trace_real, receipt_real].each do |path|
      FileUtils.mkdir_p(File.dirname(path))
    end

    target = compiler_target.to_s
    require_condition(!target.empty?, 'normal PROF compiler target is empty')
    common = [compiler_real, "--target=#{target}", "--sysroot=#{stage}", '-pg',
              "-Wl,-map,#{map_real}", '-o', output_real, source_real]
    trace_stdout, trace_stderr = capture!(common[0..1] + ['-###'] + common[2..],
                                          'normal PROF Clang driver trace')
    trace_text = trace_stdout + trace_stderr
    Check.validate_driver_trace!(trace: trace_text, stage_root: stage,
      gcrt0_object: File.join(stage, 'usr/lib/gcrt0.o'),
      aggregate_archive: File.join(stage, 'usr/lib/libsys_p.a'),
      builtins_archive: builtins_real)
    Check.safe_write(trace_real, trace_text)

    capture!(common, 'normal PROF Clang driver link')
    map_text = File.binread(map_real)
    Check.validate_link_map!(map: map_text, stage_root: stage,
      gcrt0_object: File.join(stage, 'usr/lib/gcrt0.o'),
      aggregate_archive: File.join(stage, 'usr/lib/libsys_p.a'),
      builtins_archive: builtins_real)
    nm_text, = capture!([nm_real, '--format=posix', output_real],
                         'llvm-nm normal PROF executable')
    Check.validate_no_undefined_symbols!(nm_text)
    objdump_text, = capture!([objdump_real, '--macho', '--private-headers', output_real],
                              'llvm-objdump normal PROF executable')
    Check.validate_no_fvmlib!(objdump_text)

    record = {
      'format' => Check::DRIVER_FORMAT,
      'profile' => 'PROF',
      'target' => target,
      'stage_receipt_path' => File.realpath(stage_receipt),
      'stage_receipt_sha256' => sha256(stage_receipt),
      'source' => { 'path' => source_real, 'sha256' => sha256(source_real) },
      'compiler' => tool_record(compiler_real, 'Clang'),
      'builtins' => { 'path' => builtins_real, 'sha256' => sha256(builtins_real) },
      'output' => { 'path' => output_real, 'sha256' => sha256(output_real) },
      'map' => { 'path' => map_real, 'sha256' => sha256(map_real) },
      'trace' => { 'path' => trace_real, 'sha256' => sha256(trace_real) },
      'checks' => { 'undefined_symbols' => false, 'fvmlib_load_commands' => false }
    }
    Check.safe_write(receipt_real, JSON.pretty_generate(record) + "\n")
    puts "Accepted normal PROF driver link: #{output_real}"
    puts "Receipt: #{receipt_real}"
    record
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid normal PROF driver request: #{error.message}"
  end

  def self_test!
    raise 'install stage format changed' unless Check::STAGE_FORMAT.include?('staged install')
    puts 'original libsys PROF install builder self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
    parser.on('--stage') { options[:stage] = true }
    parser.on('--driver-link') { options[:driver_link] = true }
    parser.on('--aggregate-archive FILE') { |value| options[:aggregate_archive] = value }
    parser.on('--aggregate-receipt FILE') { |value| options[:aggregate_receipt] = value }
    parser.on('--gcrt0-object FILE') { |value| options[:gcrt0_object] = value }
    parser.on('--gcrt0-validation FILE') { |value| options[:gcrt0_validation] = value }
    parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--stage-root DIR') { |value| options[:stage_root] = value }
    parser.on('--stage-receipt FILE') { |value| options[:stage_receipt] = value }
    parser.on('--compiler FILE') { |value| options[:compiler] = value }
    parser.on('--compiler-target TRIPLE') { |value| options[:compiler_target] = value }
    parser.on('--builtins FILE') { |value| options[:builtins_archive] = value }
    parser.on('--source FILE') { |value| options[:source] = value }
    parser.on('--output FILE') { |value| options[:output] = value }
    parser.on('--map FILE') { |value| options[:map] = value }
    parser.on('--trace FILE') { |value| options[:trace] = value }
    parser.on('--receipt FILE') { |value| options[:receipt] = value }
    parser.on('--llvm-nm FILE') { |value| options[:llvm_nm] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
  end.parse!
  begin
    raise Failure, 'unexpected arguments' unless ARGV.empty?
    if options.delete(:self_test)
      LibsysProfInstallBuilder.self_test!
    elsif options.delete(:stage)
      LibsysProfInstallBuilder.stage!(aggregate_archive: options.fetch(:aggregate_archive),
        aggregate_receipt: options.fetch(:aggregate_receipt),
        gcrt0_object: options.fetch(:gcrt0_object),
        gcrt0_validation: options.fetch(:gcrt0_validation),
        sdk_root: options.fetch(:sdk_root), build_root: options.fetch(:build_root),
        stage_root: options.fetch(:stage_root), stage_receipt: options.fetch(:stage_receipt))
    elsif options.delete(:driver_link)
      LibsysProfInstallBuilder.driver_link!(compiler: options.fetch(:compiler),
        compiler_target: options.fetch(:compiler_target),
        stage_root: options.fetch(:stage_root), stage_receipt: options.fetch(:stage_receipt),
        aggregate_archive: options.fetch(:aggregate_archive),
        gcrt0_object: options.fetch(:gcrt0_object),
        builtins_archive: options.fetch(:builtins_archive), source: options.fetch(:source),
        build_root: options.fetch(:build_root), output: options.fetch(:output),
        map: options.fetch(:map), trace: options.fetch(:trace),
        receipt: options.fetch(:receipt), llvm_nm: options.fetch(:llvm_nm),
        llvm_objdump: options.fetch(:llvm_objdump))
    else
      raise LibsysProfInstallBuilder::Failure,
        'select --self-test, --stage, or --driver-link'
    end
  rescue KeyError => error
    warn "build-libsys-prof-install.rb: missing option #{error.message}"
    exit 1
  rescue LibsysProfInstallBuilder::Failure => error
    warn "build-libsys-prof-install.rb: #{error.message}"
    exit 1
  end
end
