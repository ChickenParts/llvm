#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Package the accepted full-libsys PROF guest driver and its independent gmon verifier.

require 'digest'
require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'optparse'
require 'tmpdir'

require_relative 'check-libsys-prof-install'
require_relative 'check-libc-prof-runtime'

module LibsysProfGuestBundleBuilder
  Check = LibsysProfInstallCheck
  RuntimeCheck = NextLibcProfRuntimeCheck
  Failure = Check::Failure

  FORMAT = 'NeXT original full libsys PROF guest bundle v1'
  DRIVER_TARGET = 'm68k-next-nextstep'
  ARCHIVE_MEMBER_COUNT = 862
  SOURCE_OBJECT_COUNT = 643
  ALIAS_OBJECT_COUNT = 219
  PROJECT_COUNTS = {
    'libc' => 546, 'libm' => 31, 'libsound' => 9, 'libobjc' => 18,
    'libstreams' => 10, 'libdb' => 12, 'librld' => 17
  }.freeze
  OBJECT_PROJECTS = {
    'libc' => 'libc', 'libm' => 'libm', 'libsound' => 'sound',
    'libobjc' => 'libobjc', 'libstreams' => 'streams',
    'libdb' => 'libdb', 'librld' => 'rld'
  }.freeze
  PROJECT_ORDER = PROJECT_COUNTS.keys.freeze
  PROF_MEMBER_GLOB = 'profile_obj/*.o sorted bytewise within each project'
  PROF_INTERMEDIATE_COMMAND = 'ar cq libsys_p_INDR.a <project>/profile_obj/*.o'
  PROF_INDR_COMMAND = 'indr libc/IND_LIST libsys_p_INDR.a libsys_p.a'
  PROF_INDEX_COMMAND = 'ranlib libsys_p.a'
  GMON_PURPOSE = 'read the prior PROF fixture gmon.out without profiler startup'
  OUTPUT_NAME = 'bundle-receipt.json'

  module_function

  def require_condition(condition, message)
    raise Failure, message unless condition
  end

  def sha256(path)
    Check.sha256(path)
  end

  def parse_json(path, label)
    Check.parse_json(path, label)
  end

  def record_for(path, label)
    real = Check.canonical_file(path, label)
    { 'path' => real, 'sha256' => sha256(real) }
  end

  def validate_record!(record, label, tool: false)
    require_condition(record.is_a?(Hash), "#{label} record is malformed")
    expected_path = record.fetch('path')
    real = if tool
             Check.canonical_tool(expected_path, label)
           else
             Check.canonical_file(expected_path, label)
           end
    require_condition(real == File.realpath(expected_path), "#{label} path differs")
    Check.validate_sha!(record.fetch('sha256'), label)
    require_condition(record.fetch('sha256') == sha256(real), "#{label} hash differs")
    { 'path' => real, 'sha256' => sha256(real) }
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid #{label} record: #{error.message}"
  end

  def require_build_input!(path, build_root, label)
    real = File.realpath(path)
    build = File.realpath(build_root)
    require_condition(Check.inside?(real, build), "#{label} is outside the input build root: #{real}")
    real
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve #{label}: #{error.message}"
  end

  def validate_full_aggregate_receipt!(receipt, archive:, llvm_ar:)
    recipe = receipt.fetch('recipe')
    require_condition(recipe.fetch('project_order') == PROJECT_ORDER,
                      'libsys_p PROF project order differs from the original recipe')
    require_condition(recipe.fetch('member_glob') == PROF_MEMBER_GLOB,
                      'libsys_p PROF member glob differs from the original recipe')
    require_condition(recipe.fetch('intermediate_command') == PROF_INTERMEDIATE_COMMAND &&
                      recipe.fetch('indr_command') == PROF_INDR_COMMAND &&
                      recipe.fetch('index_command') == PROF_INDEX_COMMAND,
                      'libsys_p PROF aggregate commands differ from the original recipe')

    projects = receipt.fetch('projects')
    project_pairs = projects.map do |project|
      require_condition(project.fetch('expected_member_count') ==
                        PROJECT_COUNTS.fetch(project.fetch('name')),
                        'libsys_p PROF project expected member count changed')
      [project.fetch('name'), project.fetch('member_count')]
    end
    expected_pairs = PROJECT_ORDER.map { |name| [name, PROJECT_COUNTS.fetch(name)] }
    require_condition(project_pairs == expected_pairs,
                      'libsys_p PROF source-project membership differs from the original recipe')
    objects = receipt.fetch('objects')
    require_condition(objects.length == SOURCE_OBJECT_COUNT,
                      "libsys_p PROF has #{objects.length} source objects; expected #{SOURCE_OBJECT_COUNT}")
    actual_project_counts = objects.each_with_object(Hash.new(0)) do |object, counts|
      project = object.fetch('project')
      raise Failure, "libsys_p PROF object has an unknown project: #{project}" unless
        OBJECT_PROJECTS.value?(project)
      counts[project] += 1
    end
    expected_object_counts = PROJECT_COUNTS.to_h do |project, count|
      [OBJECT_PROJECTS.fetch(project), count]
    end
    require_condition(actual_project_counts == expected_object_counts,
                      'libsys_p PROF source-object sequence differs from project counts')
    expected_object_sequence = PROJECT_ORDER.flat_map do |project|
      Array.new(PROJECT_COUNTS.fetch(project), OBJECT_PROJECTS.fetch(project))
    end
    require_condition(objects.map { |object| object.fetch('project') } == expected_object_sequence,
                      'libsys_p PROF source-object project order differs from the original recipe')
    PROJECT_ORDER.each do |project|
      object_project = OBJECT_PROJECTS.fetch(project)
      member_names = objects.select { |object| object.fetch('project') == object_project }
        .map { |object| object.fetch('member') }
      require_condition(member_names == member_names.sort_by(&:b),
                        "libsys_p PROF #{project} members are not bytewise sorted")
    end
    aliases = receipt.fetch('alias_objects')
    require_condition(aliases.length == ALIAS_OBJECT_COUNT,
                      "libsys_p PROF has #{aliases.length} aliases; expected #{ALIAS_OBJECT_COUNT}")

    expected_members = (0...ALIAS_OBJECT_COUNT).map { |index| format('INDR%05d.o', index) }
    require_condition(aliases.map { |entry| entry.fetch('member') } == expected_members,
                      'libsys_p PROF alias members differ from the original indr sequence')
    require_condition(aliases.map { |entry| entry.fetch('archive_index') } ==
                      (0...ALIAS_OBJECT_COUNT).to_a,
                      'libsys_p PROF alias member order differs from the original archive')
    object_indices = objects.map { |entry| entry.fetch('archive_index') }
    require_condition(object_indices == (ALIAS_OBJECT_COUNT...ARCHIVE_MEMBER_COUNT).to_a,
                      'libsys_p PROF source objects are not ordered after aliases')
    expected_members.concat(objects.map { |entry| entry.fetch('member') })

    archive_record = receipt.fetch('archive')
    require_condition(archive_record.fetch('member_count') == ARCHIVE_MEMBER_COUNT &&
                      archive_record.fetch('source_object_count') == SOURCE_OBJECT_COUNT &&
                      archive_record.fetch('alias_object_count') == ALIAS_OBJECT_COUNT,
                      'libsys_p PROF archive summary counts differ from the original recipe')
    receipt_members = Check.aggregate_members(receipt)
    require_condition(receipt_members == expected_members,
                      'libsys_p PROF receipt member list differs from ordered object records')
    output, error, status = Open3.capture3(llvm_ar, 't', archive)
    require_condition(status.success?,
      "llvm-ar failed to list libsys_p.a: #{error.strip.empty? ? output.strip : error.strip}")
    actual_members = output.lines.map(&:chomp)
    require_condition(actual_members == expected_members,
                      'actual libsys_p.a members differ from the accepted PROF recipe/order receipt')
    {
      'source_object_count' => SOURCE_OBJECT_COUNT,
      'alias_object_count' => ALIAS_OBJECT_COUNT,
      'member_count' => ARCHIVE_MEMBER_COUNT,
      'project_order' => PROJECT_ORDER,
      'project_counts' => PROJECT_COUNTS,
      'members' => actual_members
    }
  rescue KeyError => error
    raise Failure, "invalid original libsys PROF aggregate contract: #{error.message}"
  end

  def read_driver_acceptance!(driver_binary:, driver_validation:, driver_map: nil,
                              driver_trace: nil, stage_receipt:, aggregate_archive:,
                              aggregate_receipt:, gcrt0_object:, gcrt0_validation:,
                              input_build_root:, llvm_nm:, llvm_objdump:, llvm_ar:)
    input_root = Check.canonical_directory(input_build_root, 'PROF producer build root')
    binary = Check.canonical_file(driver_binary, 'normal PROF driver executable')
    validation_path = Check.canonical_file(driver_validation,
                                           'normal PROF driver validation receipt')
    validation = parse_json(validation_path, 'normal PROF driver validation receipt')
    require_condition(validation['format'] == Check::DRIVER_FORMAT,
                      'normal PROF driver receipt format changed')
    require_condition(validation['profile'] == 'PROF',
                      'normal driver receipt is not for the PROF profile')
    require_condition(validation['target'] == DRIVER_TARGET,
                      "normal driver target is not #{DRIVER_TARGET}")
    checks = validation.fetch('checks')
    require_condition(checks == { 'undefined_symbols' => false,
                                  'fvmlib_load_commands' => false },
                      'normal driver receipt does not contain passing link checks')

    output_record = validate_record!(validation.fetch('output'), 'normal PROF driver executable')
    require_condition(output_record.fetch('path') == binary,
                      'normal PROF driver receipt names a different executable')
    require_build_input!(binary, input_root, 'normal PROF driver executable')
    require_build_input!(validation_path, input_root, 'normal PROF driver receipt')

    aggregate = Check.canonical_file(aggregate_archive, 'source-built libsys_p.a')
    aggregate_record = Check.validate_aggregate_receipt!(archive: aggregate,
                                                          receipt: aggregate_receipt)
    aggregate_receipt_real = Check.canonical_file(aggregate_receipt,
                                                   'source-built libsys_p receipt')
    require_build_input!(aggregate, input_root, 'source-built libsys_p.a')
    require_build_input!(aggregate_receipt_real, input_root, 'libsys_p receipt')
    aggregate_members = Check.aggregate_members(aggregate_record)
    require_condition(aggregate_members.length == ARCHIVE_MEMBER_COUNT,
      "source-built libsys_p.a has #{aggregate_members.length} members; expected #{ARCHIVE_MEMBER_COUNT}")
    aggregate_contract = validate_full_aggregate_receipt!(aggregate_record,
      archive: aggregate, llvm_ar: Check.canonical_tool(llvm_ar, 'llvm-ar'))

    gcrt0 = Check.canonical_file(gcrt0_object, 'translated PROF gcrt0.o')
    gcrt0_receipt = Check.canonical_file(gcrt0_validation,
                                         'translated PROF gcrt0 validation receipt')
    Check.validate_gcrt0_receipt!(object: gcrt0, receipt: gcrt0_receipt)
    require_build_input!(gcrt0, input_root, 'translated PROF gcrt0.o')
    require_build_input!(gcrt0_receipt, input_root, 'gcrt0 validation receipt')

    stage_receipt_real = Check.canonical_file(stage_receipt, 'libsys PROF install receipt')
    stage = parse_json(stage_receipt_real, 'libsys PROF install receipt')
    stage_root = Check.canonical_directory(stage.fetch('stage_root'), 'staged PROF sysroot')
    Check.validate_stage_receipt!(stage_receipt: stage_receipt_real,
      stage_root: stage_root, aggregate_archive: aggregate, gcrt0_object: gcrt0)
    require_build_input!(stage_receipt_real, input_root, 'libsys PROF install receipt')
    require_build_input!(stage_root, input_root, 'staged PROF sysroot')
    stage_aggregate = stage.fetch('aggregate')
    require_condition(File.realpath(stage_aggregate.fetch('receipt_path')) == aggregate_receipt_real,
                      'stage receipt names a different libsys_p receipt')
    require_condition(stage_aggregate.fetch('receipt_sha256') == sha256(aggregate_receipt_real),
                      'stage receipt libsys_p receipt hash differs')
    stage_gcrt0 = stage.fetch('gcrt0')
    require_condition(File.realpath(stage_gcrt0.fetch('validation_path')) == gcrt0_receipt,
                      'stage receipt names a different translated gcrt0 validation receipt')
    require_condition(stage_gcrt0.fetch('validation_sha256') == sha256(gcrt0_receipt),
                      'stage receipt translated gcrt0 validation receipt hash differs')
    require_condition(File.realpath(validation.fetch('stage_receipt_path')) == stage_receipt_real,
                      'normal driver receipt names a different staged install receipt')
    require_condition(validation.fetch('stage_receipt_sha256') == sha256(stage_receipt_real),
                      'normal driver receipt staged-install hash differs')

    staged_archive = Check.canonical_file(File.join(stage_root, 'usr/lib/libsys_p.a'),
                                          'staged source-built libsys_p.a')
    staged_gcrt0 = Check.canonical_file(File.join(stage_root, 'usr/lib/gcrt0.o'),
                                        'staged translated gcrt0.o')
    builtins = validate_record!(validation.fetch('builtins'), 'compiler builtins archive')
    source = validate_record!(validation.fetch('source'), 'normal PROF driver source')
    compiler = validate_record!(validation.fetch('compiler'), 'normal PROF Clang compiler',
                                tool: true)
    map = validate_record!(validation.fetch('map'), 'normal PROF driver link map')
    trace = validate_record!(validation.fetch('trace'), 'normal PROF driver trace')
    require_build_input!(map.fetch('path'), input_root, 'normal PROF driver link map')
    require_build_input!(trace.fetch('path'), input_root, 'normal PROF driver trace')
    require_condition(driver_map.nil? || File.realpath(driver_map) == map.fetch('path'),
                      'normal PROF driver map input differs from its receipt')
    require_condition(driver_trace.nil? || File.realpath(driver_trace) == trace.fetch('path'),
                      'normal PROF driver trace input differs from its receipt')

    trace_text = File.binread(trace.fetch('path'))
    Check.validate_driver_trace!(trace: trace_text, stage_root: stage_root,
      gcrt0_object: staged_gcrt0, aggregate_archive: staged_archive,
      builtins_archive: builtins.fetch('path'))
    map_text = File.binread(map.fetch('path'))
    Check.validate_link_map!(map: map_text, stage_root: stage_root,
      gcrt0_object: staged_gcrt0, aggregate_archive: staged_archive,
      builtins_archive: builtins.fetch('path'))
    selected_members = map_text.lines.filter_map do |line|
      match = line.match(/#{Regexp.escape(staged_archive)}\(([^()\r\n]+)\)/)
      match[1] if match
    end
    require_condition(!selected_members.empty?,
                      'normal PROF driver did not select any members from libsys_p.a')

    nm = Check.canonical_tool(llvm_nm, 'llvm-nm')
    objdump = Check.canonical_tool(llvm_objdump, 'llvm-objdump')
    nm_output, nm_error, nm_status = Open3.capture3(nm, '--format=posix', binary)
    require_condition(nm_status.success?,
      "llvm-nm failed for normal PROF driver: #{nm_error.strip.empty? ? nm_output.strip : nm_error.strip}")
    Check.validate_no_undefined_symbols!(nm_output)
    objdump_output, objdump_error, objdump_status = Open3.capture3(
      objdump, '--macho', '--private-headers', binary)
    require_condition(objdump_status.success?,
      "llvm-objdump failed for normal PROF driver: #{objdump_error.strip.empty? ? objdump_output.strip : objdump_error.strip}")
    Check.validate_no_fvmlib!(objdump_output)

    executable_pc = RuntimeCheck.executable_thread_pc(File.binread(binary))
    start_symbols, start_error, start_status = Open3.capture3(nm, '-nm', binary)
    require_condition(start_status.success?,
      "llvm-nm failed to read normal PROF driver start symbol: #{start_error.strip.empty? ? start_symbols.strip : start_error.strip}")
    start_addresses = start_symbols.each_line.filter_map do |line|
      match = line.match(/\A\s*([[:xdigit:]]+)\s+\([^)]*\)\s+external\s+start\s*\z/)
      Integer(match[1], 16) if match
    end
    require_condition(start_addresses.length == 1,
                      "expected one normal PROF driver start symbol, found #{start_addresses.length}")
    require_condition(executable_pc == start_addresses.first,
      format('normal PROF driver PC 0x%08x does not point to start (0x%08x)',
             executable_pc, start_addresses.first))

    {
      'binary' => output_record,
      'validation_receipt' => record_for(validation_path, 'normal PROF driver receipt'),
      'map' => map,
      'trace' => trace,
      'source' => source,
      'compiler' => compiler,
      'builtins' => builtins,
      'target' => validation.fetch('target'),
      'entry_pc' => executable_pc,
      'selected_prof_members' => selected_members,
      'validation' => validation,
      'stage' => {
        'receipt' => record_for(stage_receipt_real, 'libsys PROF install receipt'),
        'root' => stage_root
      },
      'aggregate' => {
        'archive' => record_for(aggregate, 'source-built libsys_p.a'),
        'receipt' => record_for(aggregate_receipt_real, 'source-built libsys_p receipt'),
        'member_count' => aggregate_members.length,
        'recipe' => aggregate_contract
      },
      'gcrt0' => {
        'object' => record_for(gcrt0, 'translated PROF gcrt0.o'),
        'validation' => record_for(gcrt0_receipt, 'gcrt0 validation receipt')
      },
      'protected' => [
        binary, validation_path, map.fetch('path'), trace.fetch('path'), stage_receipt_real,
        stage_root, aggregate, aggregate_receipt_real, gcrt0, gcrt0_receipt,
        source.fetch('path'), compiler.fetch('path'), builtins.fetch('path'), nm, objdump
      ]
    }
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid normal PROF driver acceptance: #{error.message}"
  end

  def read_gmon_probe_acceptance!(binary:, validation_receipt:, input_build_root:)
    input_root = Check.canonical_directory(input_build_root, 'PROF producer build root')
    binary_real = Check.canonical_file(binary, 'independent gmon.out verifier executable')
    validation_real = Check.canonical_file(validation_receipt,
                                           'independent gmon.out verifier receipt')
    validation = parse_json(validation_real, 'independent gmon.out verifier receipt')
    require_condition(validation['format'] == 'NeXT libc-34.1 static PROF executable gate v1',
                      'gmon.out verifier receipt format changed')
    result = validation.fetch('result')
    require_condition(result['purpose'] == GMON_PURPOSE,
                      'gmon.out verifier does not use normal startup to read prior output')
    require_condition(result['profiler_mcount_references'] == 0,
                      'gmon.out verifier has profiler mcount references')
    require_condition(result['loaded_dynamic_libraries'] == [],
                      'gmon.out verifier is not statically linked')
    binary_record = validate_record!(result.fetch('binary'),
                                     'independent gmon.out verifier executable')
    require_condition(binary_record.fetch('path') == binary_real,
                      'gmon.out verifier receipt names a different executable')
    require_build_input!(binary_real, input_root, 'gmon.out verifier executable')
    require_build_input!(validation_real, input_root, 'gmon.out verifier receipt')

    nm_record = validate_record!(validation.fetch('nm'), 'gmon verifier llvm-nm', tool: true)
    map = validate_record!(result.fetch('link_map'), 'gmon verifier link map')
    source = validate_record!(result.fetch('source'), 'gmon verifier source')
    require_build_input!(map.fetch('path'), input_root, 'gmon verifier link map')
    symbols_text, symbols_error, symbols_status = Open3.capture3(
      nm_record.fetch('path'), '--format=posix', binary_real)
    require_condition(symbols_status.success?,
      "llvm-nm failed for gmon verifier: #{symbols_error.strip.empty? ? symbols_text.strip : symbols_error.strip}")
    Check.validate_no_undefined_symbols!(symbols_text)
    RuntimeCheck.validate_gmon_output_probe_symbols!(symbols_text)
    input_records = result.fetch('inputs')
    expected_labels = [
      'normal translated CRT0',
      'original STD libc archive',
      'compiler builtins archive'
    ]
    require_condition(input_records.keys.sort == expected_labels.sort,
                      'gmon verifier receipt input set changed')
    inputs = input_records.to_h do |label, record|
      [label, validate_record!(record, "gmon verifier #{label}")]
    end
    fresh = RuntimeCheck.validate_gmon_output_probe_executable!(
      binary: binary_real, nm: nm_record.fetch('path'), map: map.fetch('path'),
      startup: inputs.fetch('normal translated CRT0').fetch('path'),
      archive: inputs.fetch('original STD libc archive').fetch('path'),
      builtins: inputs.fetch('compiler builtins archive').fetch('path'),
      source: source.fetch('path'))
    compare_record!(fresh.fetch('binary'), binary_record,
                    'gmon verifier executable acceptance data')
    compare_record!(fresh.fetch('link_map'), map, 'gmon verifier link map acceptance data')
    compare_record!(fresh.fetch('source'), source, 'gmon verifier source acceptance data')
    inputs.each do |label, record|
      compare_record!(fresh.fetch('inputs').fetch(label), record,
                      "gmon verifier #{label} acceptance data")
    end
    require_condition(fresh.fetch('profiler_mcount_references') == 0,
                      'gmon.out verifier has profiler mcount references')
    require_condition(fresh.fetch('symbols') == result.fetch('symbols'),
                      'gmon.out verifier symbol receipt differs from the executable')

    {
      'binary' => binary_record,
      'validation_receipt' => record_for(validation_real,
                                         'independent gmon.out verifier receipt'),
      'map' => map,
      'source' => source,
      'nm' => nm_record,
      'inputs' => inputs,
      'purpose' => fresh.fetch('purpose'),
      'profiler_mcount_references' => 0,
      'entry_pc' => fresh.fetch('entry_pc'),
      'selected_libsys_members' => [],
      'protected' => [binary_real, validation_real, map.fetch('path'),
                      source.fetch('path'), nm_record.fetch('path'),
                      *inputs.values.map { |record| record.fetch('path') }]
    }
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid independent gmon.out verifier acceptance: #{error.message}"
  end

  def compare_record!(actual, expected, label)
    require_condition(actual.fetch('path') == expected.fetch('path'),
                      "#{label} path differs")
    require_condition(actual.fetch('sha256') == expected.fetch('sha256'),
                      "#{label} hash differs")
  end

  def bundle_files(driver:, gmon_probe:, aggregate:, stage_receipt:, gcrt0_validation:)
    [
      [driver.fetch('binary').fetch('path'), 'bin/libsys-prof-driver-probe', 'profiled normal-driver executable'],
      [gmon_probe.fetch('binary').fetch('path'), 'bin/libc-prof-gmon-output-probe', 'unprofiled normal-CRT0 gmon.out verifier'],
      [aggregate.fetch('archive').fetch('path'), 'archive/libsys_p.a', 'source-built original libsys PROF archive'],
      [driver.fetch('validation_receipt').fetch('path'), 'provenance/libsys-prof-driver-validated.json', 'normal-driver acceptance receipt'],
      [driver.fetch('map').fetch('path'), 'provenance/libsys-prof-driver.map', 'normal-driver link map'],
      [driver.fetch('trace').fetch('path'), 'provenance/libsys-prof-driver-trace.txt', 'normal-driver trace'],
      [driver.fetch('source').fetch('path'), 'provenance/libc-prof-caller-probe.c', 'normal-driver source'],
      [stage_receipt.fetch('path'), 'provenance/libsys-prof-install-receipt.json', 'staged install receipt'],
      [aggregate.fetch('receipt').fetch('path'), 'provenance/libsys_p-receipt.json', 'ordered libsys_p receipt'],
      [driver.fetch('gcrt0').fetch('object').fetch('path'), 'provenance/gcrt0.o', 'translated PROF startup object'],
      [gcrt0_validation.fetch('path'), 'provenance/gcrt0-validated.json', 'translated PROF startup validation receipt'],
      [gmon_probe.fetch('validation_receipt').fetch('path'), 'provenance/libc-prof-gmon-output-probe-validated.json', 'normal-CRT0 verifier acceptance receipt'],
      [gmon_probe.fetch('map').fetch('path'), 'provenance/libc-prof-gmon-output-probe.map', 'normal-CRT0 verifier link map'],
      [gmon_probe.fetch('source').fetch('path'), 'provenance/libc-prof-gmon-output-probe.c', 'normal-CRT0 verifier source']
    ].map do |source, relative, role|
      { 'source' => source, 'path' => relative, 'role' => role }
    end
  end

  def validate_output_root!(root:, build_root:, protected:)
    build = Check.canonical_directory(build_root, 'guest bundle output build root')
    bundle = Check.validate_build_path!(root, build, protected, 'PROF guest bundle root')
    receipt = File.join(bundle, OUTPUT_NAME)
    Check.reject_symlink_components!(receipt, 'PROF guest bundle receipt')
    raise Failure, 'PROF guest bundle receipt must be inside the bundle root' unless
      Check.inside?(receipt, bundle) && receipt != bundle
    temporary = "#{bundle}.tmp"
    Check.reject_symlink_components!(temporary, 'temporary PROF guest bundle')
    raise Failure, "temporary PROF guest bundle already exists: #{temporary}" if
      File.exist?(temporary) || File.symlink?(temporary)
    [bundle, receipt, temporary]
  end

  def empty_output_tree?(root)
    empty = true
    Find.find(root) do |path|
      next if path == root
      stat = File.lstat(path)
      raise Failure, "PROF guest bundle output contains a symlink: #{path}" if stat.symlink?
      empty = false unless stat.directory?
    end
    empty
  end

  def bundle!(driver_binary:, driver_validation:, stage_receipt:, aggregate_archive:,
              aggregate_receipt:, gcrt0_object:, gcrt0_validation:,
              gmon_probe_binary:, gmon_probe_validation:, input_build_root:,
              build_root:, bundle_root:, llvm_nm:, llvm_objdump:, llvm_ar:)
    driver = read_driver_acceptance!(driver_binary: driver_binary,
      driver_validation: driver_validation, stage_receipt: stage_receipt,
      aggregate_archive: aggregate_archive, aggregate_receipt: aggregate_receipt,
      gcrt0_object: gcrt0_object, gcrt0_validation: gcrt0_validation,
      input_build_root: input_build_root, llvm_nm: llvm_nm,
      llvm_objdump: llvm_objdump, llvm_ar: llvm_ar)
    gmon_probe = read_gmon_probe_acceptance!(binary: gmon_probe_binary,
      validation_receipt: gmon_probe_validation, input_build_root: input_build_root)
    gcrt0_receipt = record_for(gcrt0_validation, 'translated PROF gcrt0 validation receipt')
    stage_receipt_record = driver.fetch('stage').fetch('receipt')
    files_to_copy = bundle_files(driver: driver, gmon_probe: gmon_probe,
      aggregate: driver.fetch('aggregate'), stage_receipt: stage_receipt_record,
      gcrt0_validation: gcrt0_receipt)
    protected = driver.fetch('protected') + gmon_probe.fetch('protected') +
      files_to_copy.map { |entry| entry.fetch('source') } + [__dir__]
    bundle, receipt_path, temporary = validate_output_root!(root: bundle_root,
      build_root: build_root, protected: protected)

    if File.exist?(bundle) || File.symlink?(bundle)
      Check.reject_symlink_components!(bundle, 'existing PROF guest bundle')
      raise Failure, "existing PROF guest bundle is not a directory: #{bundle}" unless
        File.directory?(bundle)
      validate_bundle!(bundle_root: bundle, receipt: File.join(bundle, OUTPUT_NAME)) unless
        empty_output_tree?(bundle)
    end
    backup = "#{bundle}.previous"
    Check.reject_symlink_components!(backup, 'previous PROF guest bundle')
    raise Failure, "previous PROF guest bundle already exists: #{backup}" if
      File.exist?(backup) || File.symlink?(backup)

    FileUtils.mkdir_p(temporary)
    moved_old_bundle = false
    begin
      copied_files = files_to_copy.map do |entry|
        source = Check.canonical_file(entry.fetch('source'), entry.fetch('role'))
        destination = File.join(temporary,
                                Check.safe_relative_path(entry.fetch('path'), 'bundle file path'))
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.cp(source, destination, preserve: true)
        {
          'path' => entry.fetch('path'),
          'role' => entry.fetch('role'),
          'source_path' => source,
          'source_sha256' => sha256(source),
          'sha256' => sha256(destination)
        }
      end
      copied_files.each do |record|
        require_condition(record.fetch('sha256') == record.fetch('source_sha256'),
                          "bundled file hash differs: #{record.fetch('path')}")
      end
      receipt = {
        'format' => FORMAT,
        'profile' => 'PROF',
        'scope' => 'guest bundle for the full source-built original libsys_p.a normal-driver executable',
        'origin' => {
          'input_build_root' => File.realpath(input_build_root),
          'archive' => driver.fetch('aggregate'),
          'install' => driver.fetch('stage'),
          'gcrt0' => driver.fetch('gcrt0'),
          'driver' => driver.reject { |key, _value| %w[protected validation].include?(key) },
          'driver_validation_receipt' => driver.fetch('validation_receipt'),
          'gmon_output_probe' => gmon_probe.reject { |key, _value| key == 'protected' },
          'gmon_output_probe_validation_receipt' => gmon_probe.fetch('validation_receipt'),
          'helper' => record_for(__FILE__, 'guest bundle builder')
        },
        'files' => copied_files
      }
      temp_receipt = File.join(temporary, OUTPUT_NAME)
      Check.safe_write(temp_receipt, JSON.pretty_generate(receipt) + "\n")
      validate_bundle!(bundle_root: temporary, receipt: temp_receipt)

      if File.exist?(bundle)
        File.rename(bundle, backup)
        moved_old_bundle = true
      end
      begin
        File.rename(temporary, bundle)
      rescue Exception
        File.rename(backup, bundle) if moved_old_bundle && !File.exist?(bundle)
        moved_old_bundle = false
        raise
      end
      FileUtils.rm_rf(backup) if moved_old_bundle
      moved_old_bundle = false
      puts "Built source-derived full PROF guest bundle: #{bundle}"
      puts "Driver: #{File.join(bundle, 'bin/libsys-prof-driver-probe')}"
      puts "Verifier: #{File.join(bundle, 'bin/libc-prof-gmon-output-probe')}"
      puts "Receipt: #{File.join(bundle, OUTPUT_NAME)}"
      receipt
    rescue Exception
      FileUtils.rm_rf(temporary) if File.exist?(temporary) || File.symlink?(temporary)
      if moved_old_bundle && !File.exist?(bundle) && File.exist?(backup)
        File.rename(backup, bundle)
      end
      raise
    end
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid full PROF guest bundle request: #{error.message}"
  end

  def validate_bundle!(bundle_root:, receipt:)
    root = Check.canonical_directory(bundle_root, 'PROF guest bundle root')
    receipt_real = Check.canonical_file(receipt, 'PROF guest bundle receipt')
    require_condition(Check.inside?(receipt_real, root),
                      'PROF guest bundle receipt is outside the bundle root')
    data = parse_json(receipt_real, 'PROF guest bundle receipt')
    require_condition(data['format'] == FORMAT, 'PROF guest bundle receipt format changed')
    require_condition(data['profile'] == 'PROF', 'PROF guest bundle receipt profile changed')
    origin = data.fetch('origin')
    require_condition(origin.fetch('driver').fetch('target') == DRIVER_TARGET,
                      'PROF guest bundle normal driver target changed')
    require_condition(origin.fetch('gmon_output_probe').fetch('purpose') == GMON_PURPOSE,
                      'PROF guest bundle gmon verifier purpose changed')
    require_condition(origin.fetch('gmon_output_probe').fetch('profiler_mcount_references') == 0,
                      'PROF guest bundle gmon verifier references mcount')
    files = data.fetch('files')
    require_condition(files.is_a?(Array) && files.map { |item| item.fetch('path') }.uniq.length == files.length,
                      'PROF guest bundle file list is malformed or duplicated')
    seen = {}
    files.each do |record|
      relative = Check.safe_relative_path(record.fetch('path'), 'bundle file path')
      path = Check.canonical_file(File.join(root, relative), "bundled #{relative}")
      require_condition(Check.inside?(path, root), "bundle file escapes its root: #{relative}")
      Check.validate_sha!(record.fetch('sha256'), "bundled #{relative}")
      require_condition(record.fetch('sha256') == sha256(path),
                        "bundled file hash differs: #{relative}")
      require_condition(record.fetch('source_sha256') == record.fetch('sha256'),
                        "bundled file does not match its accepted source: #{relative}")
      Check.validate_sha!(record.fetch('source_sha256'), "source for #{relative}")
      seen[relative] = record
    end
    required = {
      'bin/libsys-prof-driver-probe' => origin.fetch('driver').fetch('binary').fetch('sha256'),
      'bin/libc-prof-gmon-output-probe' => origin.fetch('gmon_output_probe').fetch('binary').fetch('sha256'),
      'archive/libsys_p.a' => origin.fetch('archive').fetch('archive').fetch('sha256')
    }
    required.each do |relative, expected_hash|
      require_condition(seen.key?(relative), "PROF guest bundle is missing #{relative}")
      require_condition(seen.fetch(relative).fetch('sha256') == expected_hash,
                        "PROF guest bundle #{relative} is not bound to its accepted input")
    end
    expected_sources = {
      'bin/libsys-prof-driver-probe' => origin.fetch('driver').fetch('binary'),
      'bin/libc-prof-gmon-output-probe' => origin.fetch('gmon_output_probe').fetch('binary'),
      'archive/libsys_p.a' => origin.fetch('archive').fetch('archive'),
      'provenance/libsys-prof-driver-validated.json' => origin.fetch('driver_validation_receipt'),
      'provenance/libsys-prof-driver.map' => origin.fetch('driver').fetch('map'),
      'provenance/libsys-prof-driver-trace.txt' => origin.fetch('driver').fetch('trace'),
      'provenance/libc-prof-caller-probe.c' => origin.fetch('driver').fetch('source'),
      'provenance/libsys-prof-install-receipt.json' => origin.fetch('install').fetch('receipt'),
      'provenance/libsys_p-receipt.json' => origin.fetch('archive').fetch('receipt'),
      'provenance/gcrt0.o' => origin.fetch('gcrt0').fetch('object'),
      'provenance/gcrt0-validated.json' => origin.fetch('gcrt0').fetch('validation'),
      'provenance/libc-prof-gmon-output-probe-validated.json' =>
        origin.fetch('gmon_output_probe_validation_receipt'),
      'provenance/libc-prof-gmon-output-probe.map' =>
        origin.fetch('gmon_output_probe').fetch('map'),
      'provenance/libc-prof-gmon-output-probe.c' =>
        origin.fetch('gmon_output_probe').fetch('source')
    }
    expected_sources.each do |relative, source|
      record = seen.fetch(relative)
      require_condition(record.fetch('source_path') == source.fetch('path') &&
                        record.fetch('source_sha256') == source.fetch('sha256') &&
                        record.fetch('sha256') == source.fetch('sha256'),
                        "bundled provenance is not bound to its accepted source: #{relative}")
    end
    recipe = origin.fetch('archive').fetch('recipe')
    require_condition(recipe.fetch('member_count') == ARCHIVE_MEMBER_COUNT &&
                      recipe.fetch('source_object_count') == SOURCE_OBJECT_COUNT &&
                      recipe.fetch('alias_object_count') == ALIAS_OBJECT_COUNT &&
                      recipe.fetch('project_order') == PROJECT_ORDER &&
                      recipe.fetch('project_counts') == PROJECT_COUNTS,
                      'PROF guest bundle archive recipe receipt changed')

    expected_paths = files.map { |record| record.fetch('path') }.sort + [OUTPUT_NAME]
    actual_paths = []
    Find.find(root) do |path|
      next if path == root
      stat = File.lstat(path)
      raise Failure, "PROF guest bundle contains a symlink: #{path}" if stat.symlink?
      next if stat.directory?
      raise Failure, "PROF guest bundle contains a non-file: #{path}" unless stat.file?
      actual_paths << path.delete_prefix(root + File::SEPARATOR)
    end
    require_condition(actual_paths.sort == expected_paths.sort,
                      'PROF guest bundle contents differ from its receipt')
    data
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid PROF guest bundle receipt: #{error.message}"
  end

  def self_test!
    raise 'bundle profile changed' unless FORMAT.include?('full libsys PROF guest bundle')
    raise 'normal driver target changed' unless DRIVER_TARGET == 'm68k-next-nextstep'
    raise 'libsys_p archive membership changed' unless ARCHIVE_MEMBER_COUNT == 862
    puts 'original full PROF guest bundle helper self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
    parser.on('--driver-binary FILE') { |value| options[:driver_binary] = value }
    parser.on('--driver-validation FILE') { |value| options[:driver_validation] = value }
    parser.on('--stage-receipt FILE') { |value| options[:stage_receipt] = value }
    parser.on('--aggregate-archive FILE') { |value| options[:aggregate_archive] = value }
    parser.on('--aggregate-receipt FILE') { |value| options[:aggregate_receipt] = value }
    parser.on('--gcrt0-object FILE') { |value| options[:gcrt0_object] = value }
    parser.on('--gcrt0-validation FILE') { |value| options[:gcrt0_validation] = value }
    parser.on('--gmon-probe-binary FILE') { |value| options[:gmon_probe_binary] = value }
    parser.on('--gmon-probe-validation FILE') { |value| options[:gmon_probe_validation] = value }
    parser.on('--input-build-root DIR') { |value| options[:input_build_root] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--bundle-root DIR') { |value| options[:bundle_root] = value }
    parser.on('--llvm-nm FILE') { |value| options[:llvm_nm] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
    parser.on('--llvm-ar FILE') { |value| options[:llvm_ar] = value }
    parser.on('--receipt FILE') { |value| options[:receipt] = value }
    parser.on('--validate-bundle') { options[:validate_bundle] = true }
  end.parse!
  begin
    raise Failure, 'unexpected arguments' unless ARGV.empty?
    if options.delete(:self_test)
      LibsysProfGuestBundleBuilder.self_test!
    elsif options.delete(:validate_bundle)
      LibsysProfGuestBundleBuilder.validate_bundle!(
        bundle_root: options.fetch(:bundle_root), receipt: options.fetch(:receipt))
    else
      LibsysProfGuestBundleBuilder.bundle!(**options)
    end
  rescue KeyError => error
    warn "build-libsys-prof-guest-bundle.rb: missing option #{error.message}"
    exit 1
  rescue LibsysProfGuestBundleBuilder::Failure => error
    warn "build-libsys-prof-guest-bundle.rb: #{error.message}"
    exit 1
  end
end
