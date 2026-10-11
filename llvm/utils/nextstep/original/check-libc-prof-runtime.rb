#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check the bounded original gprof startup/runtime and -pg codegen contracts.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'shellwords'

module NextLibcProfRuntimeCheck
  class CheckFailure < StandardError; end

  REQUIRED_GCRT0_SYMBOLS = {
    '_environ' => 'D', 'start' => 'T', '_exit' => 'T',
    '__init_shlibs' => 'T', '_get_etext' => 'U', '_monstartup' => 'U',
    '_monitor' => 'U', '__cleanup' => 'U', '__exit' => 'U', '_main' => 'U'
  }.freeze
  REQUIRED_GCRT0_RELOCATIONS = %w[
    __init_shlibs _get_etext _monstartup _monitor __cleanup __exit _main
  ].freeze
  REQUIRED_GMON_SYMBOLS = {
    'mcount' => 'T', '_monstartup' => 'T', '_monitor' => 'T'
  }.freeze
  REQUIRED_CALLER_SYMBOLS = {
    '_main' => 'T', '_next_prof_probe_caller' => 'T',
    '_next_prof_probe_target' => 'T', 'mcount' => 'U'
  }.freeze

  module_function

  def require_condition(condition, message)
    raise CheckFailure, message unless condition
  end

  def parse_symbols(output)
    output.each_line.filter_map do |line|
      match = line.match(/\A([A-Za-z_.$][A-Za-z0-9_.$]*)\s+([A-Za-z?])\s+/)
      [match[1], match[2]] if match
    end.to_h
  end

  def require_symbols!(symbols, expected, label)
    expected.each do |name, type|
      require_condition(symbols[name] == type,
                        "#{label} symbol #{name.inspect} must have nm type #{type}, got #{symbols[name].inspect}")
    end
  end

  def run_tool(command, label)
    puts "Running: #{Shellwords.join(command)}"
    stdout, stderr, status = Open3.capture3(*command)
    $stdout.write(stdout) unless stdout.empty?
    $stderr.write(stderr) unless stderr.empty?
    require_condition(status.success?, "#{label} failed with status #{status.exitstatus}")
    stdout
  end

  def inspect_object(object, nm:, objdump:)
    require_condition(File.file?(object), "missing profiler object: #{object}")
    symbols = run_tool([nm, '--format=posix', object], "nm for #{object}")
    headers = run_tool([objdump, '--macho', '--private-headers', object],
                       "Mach-O headers for #{object}")
    relocations = run_tool([objdump, '--macho', '--reloc', object],
                           "relocations for #{object}")
    disassembly = run_tool([objdump, '--macho', '--disassemble',
                            '--symbolize-operands', object],
                           "disassembly for #{object}")
    [symbols, headers, relocations, disassembly]
  end

  def require_m68k_object!(headers, label)
    match = headers.match(/^\s*MH_MAGIC\s+(\d+)\s+\d+\s+\S+\s+(\S+)/)
    require_condition(match, "#{label} has no recognized Mach-O header")
    require_condition(match[1].to_i == 6 && match[2] == 'OBJECT',
                      "#{label} must be an M68k MH_OBJECT, got cputype=#{match[1]} filetype=#{match[2]}")
  end

  def validate_gcrt0!(asm_object:, combined_object:, receipt:, nm:, objdump:,
                      translated_object: nil, translation_receipt: nil,
                      ind_list_source_object: nil)
    adapter = receipt.fetch('adapter')
    require_condition(adapter.fetch('profile') == 'gcrt0',
                      'startup receipt is not for the GCRT0 source profile')
    require_condition(adapter.fetch('instructions') == {
      'addl' => 1, 'addql' => 1, 'addqw' => 2, 'asll' => 1, 'beq' => 3,
      'clrl' => 2, 'jbsr' => 9, 'jsr' => 2, 'link' => 1, 'movl' => 13,
      'nop' => 1, 'pea' => 1, 'subw' => 1, 'tstl' => 3
    }, 'gcrt0 receipt does not contain the exact GCRT0 instruction inventory')
    require_condition(adapter.fetch('loadable_instruction_count') == 41,
                      'gcrt0 must retain all 41 active source instructions')
    asm_symbols, asm_headers, asm_relocations, asm_disassembly = inspect_object(
      asm_object, nm: nm, objdump: objdump
    )
    combined_symbols, combined_headers, combined_relocations, combined_disassembly =
      inspect_object(combined_object, nm: nm, objdump: objdump)
    require_m68k_object!(asm_headers, 'GCRT0 assembly object')
    require_m68k_object!(combined_headers, 'combined GCRT0 object')
    require_symbols!(parse_symbols(asm_symbols), REQUIRED_GCRT0_SYMBOLS.reject {
      |name, _| name == '__init_shlibs'
    }, 'GCRT0 assembly object')
    require_symbols!(parse_symbols(combined_symbols), REQUIRED_GCRT0_SYMBOLS,
                     'combined GCRT0 object')
    REQUIRED_GCRT0_RELOCATIONS.each do |name|
      require_condition(combined_relocations.include?(name),
                        "combined GCRT0 must retain a relocation to #{name}")
    end
    require_condition(asm_disassembly.include?('bsr.l'),
                      'GCRT0 must contain source-level startup calls')
    %w[_get_etext _monstartup _monitor __cleanup __exit].each do |name|
      require_condition(combined_relocations.include?(name),
                        "GCRT0 startup is missing its original profiling call to #{name}")
    end
    translated_record = nil
    if translated_object || translation_receipt || ind_list_source_object
      require_condition(translated_object && translation_receipt &&
                          ind_list_source_object,
                        'translated GCRT0 validation requires the object, translation receipt, and IND_LIST source object')
      translation = JSON.parse(File.read(translation_receipt))
      raw_hash = Digest::SHA256.file(combined_object).hexdigest
      require_condition(translation.fetch('raw_startup_object') == File.realpath(combined_object) &&
                          translation.fetch('raw_startup_sha256') == raw_hash,
                        'GCRT0 indr receipt does not bind the raw combined startup object')
      require_condition(translation.fetch('ind_list_derivation_object') ==
                          File.realpath(ind_list_source_object),
                        'GCRT0 indr receipt uses a different IND_LIST derivation object')
      output_hash = Digest::SHA256.file(translated_object).hexdigest
      require_condition(translation.fetch('output') == File.expand_path(translated_object) &&
                          translation.fetch('output_sha256') == output_hash,
                        'translated GCRT0 bytes differ from their indr receipt')
      translated_symbols_text, translated_headers, translated_relocations, =
        inspect_object(translated_object, nm: nm, objdump: objdump)
      require_m68k_object!(translated_headers, 'IND_LIST-translated GCRT0 object')
      translated_symbols = parse_symbols(translated_symbols_text)
      translated_expected = REQUIRED_GCRT0_SYMBOLS.reject do |name, _type|
        name == '_environ'
      end.merge('__environ' => 'D')
      require_symbols!(translated_symbols, translated_expected,
                       'IND_LIST-translated GCRT0 object')
      require_condition(!translated_symbols.key?('_environ'),
                        'IND_LIST-translated GCRT0 must not retain the raw _environ spelling')
      REQUIRED_GCRT0_RELOCATIONS.each do |name|
        require_condition(translated_relocations.include?(name),
                          "IND_LIST-translated GCRT0 must retain a relocation to #{name}")
      end
      translated_record = {
        'path' => File.realpath(translated_object), 'sha256' => output_hash,
        'symbols' => translated_symbols,
        'indr_receipt' => File.realpath(translation_receipt),
        'indr_receipt_sha256' => Digest::SHA256.file(translation_receipt).hexdigest
      }
    end
    {
      'assembly_object' => { 'path' => File.realpath(asm_object),
                             'sha256' => Digest::SHA256.file(asm_object).hexdigest },
      'combined_object' => { 'path' => File.realpath(combined_object),
                             'sha256' => Digest::SHA256.file(combined_object).hexdigest },
      'translated_object' => translated_record,
      'required_relocations' => REQUIRED_GCRT0_RELOCATIONS,
      'combined_symbols' => parse_symbols(combined_symbols)
    }
  rescue KeyError => error
    raise CheckFailure, "GCRT0 adapter receipt is missing #{error.key.inspect}"
  end

  def validate_gmon!(object:, assembly:, receipt:, nm:, objdump:)
    require_condition(receipt.fetch('profile') == 'PROF runtime, intentionally uninstrumented',
                      'gmon receipt does not identify the uninstrumented PROF runtime')
    require_condition(receipt.fetch('compile_flags_include_pg') == false,
                      'gmon runtime must not be compiled with -pg')
    require_condition(!receipt.fetch('command').include?('-pg'),
                      'gmon compiler command unexpectedly contains -pg')
    require_condition(receipt.fetch('command').include?('-fno-omit-frame-pointer'),
                      'gmon runtime command must retain the A6 frame chain')
    assembly_record = receipt.fetch('assembly')
    require_condition(Digest::SHA256.file(assembly).hexdigest ==
                        assembly_record.fetch('translated_sha256'),
                      'translated gmon assembly differs from its receipt')
    assembly_text = File.read(assembly)
    require_condition(assembly_text.match?(/^\s*\.globl\s+mcount\b/) &&
                        !assembly_text.include?('_mcount'),
                      'gmon.ex must leave the profiler entry as the bare symbol mcount')
    symbols_text, headers, relocations, disassembly = inspect_object(
      object, nm: nm, objdump: objdump
    )
    require_m68k_object!(headers, 'PROF gmon runtime object')
    symbols = parse_symbols(symbols_text)
    require_symbols!(symbols, REQUIRED_GMON_SYMBOLS, 'PROF gmon runtime object')
    require_condition(!symbols.key?('_mcount'),
                      'PROF gmon runtime must not define the pre-gmon.ex _mcount spelling')
    validate_mcount_frame_contract!(disassembly)
    {
      'object' => { 'path' => File.realpath(object),
                    'sha256' => Digest::SHA256.file(object).hexdigest },
      'symbols' => symbols,
      'mcount_frame_contract' => 'link %a6; read saved A6 and caller return PC'
    }
  rescue KeyError => error
    raise CheckFailure, "gmon receipt is missing #{error.key.inspect}"
  end

  def validate_mcount_frame_contract!(disassembly)
    lines = disassembly.lines
    mcount_label = lines.index { |line| line.match?(/^mcount:\s*$/) }
    require_condition(mcount_label, 'PROF gmon object has no bare mcount disassembly label')
    mcount_body = lines.drop(mcount_label + 1).take_while do |line|
      !line.match?(/\A_[A-Za-z0-9_.$]+:\s*\z/)
    end.join
    require_condition(mcount_body.match?(/\blink\.w\s+%a6\b/) &&
                        mcount_body.match?(/move\.l\s+\(%a6\),\s*%a0/) &&
                        mcount_body.match?(/move\.l\s+\(4,%a6\),\s*%a1/),
                      'mcount must retain its A6 frame setup and caller-return-address reads')
    true
  end

  def parse_gmon_output!(bytes)
    require_condition(bytes.bytesize >= 12,
                      'gmon.out is shorter than the 32-bit NeXT profiling header')
    low_pc, high_pc, histogram_size = bytes.byteslice(0, 12).unpack('N3')
    require_condition(low_pc < high_pc,
                      format('gmon.out has an invalid text range 0x%08x..0x%08x',
                             low_pc, high_pc))
    require_condition(histogram_size >= 12 && histogram_size <= bytes.bytesize,
                      "gmon.out histogram size #{histogram_size} is outside the file")
    require_condition(((histogram_size - 12) % 2).zero?,
                      'gmon.out histogram payload is not a sequence of 16-bit counters')
    arc_bytes = bytes.byteslice(histogram_size, bytes.bytesize - histogram_size)
    require_condition(!arc_bytes.empty? && (arc_bytes.bytesize % 12).zero?,
                      'gmon.out must contain one or more complete 12-byte rawarc records')
    arcs = arc_bytes.bytes.each_slice(12).map do |record|
      from_pc, self_pc, count = record.pack('C*').unpack('N3')
      require_condition(from_pc >= low_pc && from_pc < high_pc,
                        format('gmon.out rawarc frompc 0x%08x is outside text range', from_pc))
      require_condition(self_pc >= low_pc && self_pc < high_pc,
                        format('gmon.out rawarc selfpc 0x%08x is outside text range', self_pc))
      require_condition(count.positive?, 'gmon.out contains a rawarc with zero count')
      { 'from_pc' => from_pc, 'self_pc' => self_pc, 'count' => count }
    end
    {
      'text_range' => { 'low_pc' => low_pc, 'high_pc' => high_pc },
      'histogram_size' => histogram_size,
      'histogram_counter_count' => (histogram_size - 12) / 2,
      'rawarc_count' => arcs.length,
      'rawarc_records' => arcs
    }
  end

  def validate_gmon_output!(path:)
    output = File.realpath(path)
    bytes = File.binread(output)
    {
      'path' => output,
      'sha256' => Digest::SHA256.hexdigest(bytes),
      'size' => bytes.bytesize,
      'format' => 'NeXT 32-bit big-endian phdr followed by rawarc records',
      'validation' => parse_gmon_output!(bytes)
    }
  end

  def read_u32(bytes, offset, label)
    require_condition(offset >= 0 && offset + 4 <= bytes.bytesize,
                      "truncated profiler executable while reading #{label}")
    bytes.byteslice(offset, 4).unpack1('N')
  end

  def executable_thread_pc(bytes)
    require_condition(bytes.bytesize >= 28,
                      'profile executable is shorter than a Mach-O header')
    require_condition(read_u32(bytes, 0, 'magic') == 0xfeedface,
                      'profile executable is not big-endian 32-bit Mach-O')
    require_condition(read_u32(bytes, 4, 'CPU type') == 6,
                      'profile executable is not M68k')
    require_condition(read_u32(bytes, 12, 'file type') == 2,
                      'profile output is not MH_EXECUTE')
    command_count = read_u32(bytes, 16, 'load-command count')
    command_bytes = read_u32(bytes, 20, 'load-command size')
    offset = 28
    limit = offset + command_bytes
    require_condition(limit <= bytes.bytesize,
                      'profile executable load commands exceed the file')
    thread_pc = nil
    command_count.times do
      command = read_u32(bytes, offset, 'load-command type')
      size = read_u32(bytes, offset + 4, 'load-command size')
      require_condition(size >= 8 && (size % 4).zero? && offset + size <= limit,
                        'profile executable has invalid load-command bounds')
      require_condition(![6, 12, 13, 0x80000018, 0x8000001c, 0x80000022].include?(command),
                        format('profile executable contains dynamic load command 0x%08x', command))
      if command == 5
        require_condition(thread_pc.nil?,
                          'profile executable has multiple LC_UNIXTHREAD commands')
        require_condition(size == 88, 'profile executable has unexpected M68k thread-state size')
        flavor = read_u32(bytes, offset + 8, 'thread-state flavor')
        count = read_u32(bytes, offset + 12, 'thread-state count')
        require_condition(flavor == 1 && count == 18,
                          'profile executable has unexpected M68k thread state')
        thread_pc = read_u32(bytes, offset + 16 + 17 * 4, 'entry PC')
      end
      offset += size
    end
    require_condition(offset == limit, 'profile executable load-command sizes disagree')
    require_condition(thread_pc, 'profile executable has no LC_UNIXTHREAD entry PC')
    thread_pc
  end

  def validate_profile_link_map!(map_text)
    require_condition(!map_text.match?(/\blibsys_[A-Za-z0-9_]*\.a\b/i),
                      'original PROF fixture must not import an SDK libsys archive')
    true
  end

  def validate_gmon_output_probe_symbols!(symbols_text)
    symbols = parse_symbols(symbols_text)
    require_symbols!(symbols, { '_main' => 'T' },
                     'uninstrumented gmon.out guest verifier')
    require_condition(!symbols.key?('mcount') && !symbols.key?('_mcount'),
                      'gmon.out guest verifier must not reference profiler mcount')
    true
  end

  def validate_profile_executable!(binary:, nm:, map:, input_paths:)
    path = File.realpath(binary)
    bytes = File.binread(path)
    pc = executable_thread_pc(bytes)
    symbols, stderr, status = Open3.capture3(nm, '-nm', path)
    require_condition(status.success?,
                      "llvm-nm failed: #{stderr.strip.empty? ? symbols.strip : stderr.strip}")
    start_addresses = symbols.each_line.filter_map do |line|
      match = line.match(/\A\s*([[:xdigit:]]+)\s+\([^)]*\)\s+external\s+start\s*\z/)
      Integer(match[1], 16) if match
    end
    require_condition(start_addresses.length == 1,
                      "expected one external start symbol, found #{start_addresses.length}")
    start = start_addresses.first
    require_condition(pc == start,
                      format('profile executable PC 0x%08x does not point to start (0x%08x)',
                             pc, start))
    link_map = File.realpath(map)
    map_text = File.read(link_map)
    validate_profile_link_map!(map_text)
    input_records = input_paths.to_h do |label, input|
      real_path = File.realpath(input)
      require_condition(map_text.include?(File.basename(real_path)),
                        "profile link map does not record #{label} #{File.basename(real_path)}")
      [label, { 'path' => real_path,
                'sha256' => Digest::SHA256.file(real_path).hexdigest }]
    end
    {
      'binary' => { 'path' => path, 'sha256' => Digest::SHA256.hexdigest(bytes) },
      'entry_pc' => pc,
      'start_symbol' => start,
      'link_map' => { 'path' => link_map,
                      'sha256' => Digest::SHA256.file(link_map).hexdigest },
      'inputs' => input_records,
      'loaded_dynamic_libraries' => []
    }
  end

  def validate_gmon_output_probe_executable!(binary:, nm:, map:, startup:,
                                             archive:, builtins:, source:)
    symbols_text, stderr, status = Open3.capture3(nm, '--format=posix', binary)
    require_condition(status.success?,
                      "llvm-nm failed for guest verifier: #{stderr.strip.empty? ? symbols_text.strip : stderr.strip}")
    validate_gmon_output_probe_symbols!(symbols_text)
    record = validate_profile_executable!(
      binary: binary, nm: nm, map: map,
      input_paths: {
        'normal translated CRT0' => startup,
        'original STD libc archive' => archive,
        'compiler builtins archive' => builtins
      }
    )
    source_path = File.realpath(source)
    record.merge(
      'purpose' => 'read the prior PROF fixture gmon.out without profiler startup',
      'source' => { 'path' => source_path,
                    'sha256' => Digest::SHA256.file(source_path).hexdigest },
      'symbols' => parse_symbols(symbols_text),
      'profiler_mcount_references' => 0
    )
  end

  def write_executable_stamp!(stamp:, nm:, record:)
    output = File.expand_path(stamp)
    allowed_root = File.realpath('/mnt/build/llvm')
    require_condition(output.start_with?("#{allowed_root}/"),
                      "profiling receipt must remain under #{allowed_root}")
    File.write(output, JSON.pretty_generate({
      'format' => 'NeXT libc-34.1 static PROF executable gate v1',
      'nm' => { 'path' => File.realpath(nm),
                'sha256' => Digest::SHA256.file(nm).hexdigest },
      'result' => record
    }) + "\n")
    puts "Validated original libc PROF executable: #{output}"
  end

  def driver_trace_command(command, source:, depfile:, object:, trace_output:)
    remove_next = false
    filtered = command.each_with_object([]) do |argument, result|
      if remove_next
        remove_next = false
        next
      end
      if %w[-MF -MT -o].include?(argument)
        remove_next = true
      elsif %w[-MD -c].include?(argument) || argument == source ||
          argument == depfile || argument == object
        next
      else
        result << argument
      end
    end
    filtered.concat(['-###', '-S', source, '-o', trace_output])
  end

  def cc1_forwards_pg?(line)
    line && line.match?(/(?:\A|\s)"?-pg"?(?:\s|\z)/)
  end

  def validate_caller!(symbols_text:, relocations:, disassembly:)
    symbols = parse_symbols(symbols_text)
    require_symbols!(symbols, REQUIRED_CALLER_SYMBOLS, 'instrumented caller object')
    require_condition(!symbols.key?('_mcount'),
                      'NeXTSTEP -pg object must reference bare mcount, not _mcount')
    references = relocations.scan(/\bmcount\b/).length
    require_condition(references >= 3,
                      "three instrumented functions should reference mcount, found #{references}")
    frame_prologues = disassembly.scan(/\blink\.w\s+%a6\b/).length
    require_condition(frame_prologues >= 3,
                      "all three -pg probe functions need A6 frame records, found #{frame_prologues}")
    {
      'symbols' => symbols,
      'mcount_relocation_references' => references,
      'a6_frame_prologues' => frame_prologues
    }
  end

  def run_caller_probe!(options)
    source = File.realpath(options.fetch(:source))
    source_hash = Digest::SHA256.file(source).hexdigest
    output_dir = File.expand_path(options.fetch(:output_dir))
    allowed_root = File.realpath('/mnt/build/llvm')
    require_condition(output_dir.start_with?("#{allowed_root}/"),
                      "profiling probe outputs must remain under #{allowed_root}")
    FileUtils.mkdir_p(output_dir)
    object = File.join(output_dir, 'libc-prof-caller-probe.o')
    depfile = File.join(output_dir, 'libc-prof-caller-probe.d')
    trace_path = File.join(output_dir, 'libc-prof-caller-driver-trace.txt')
    receipt_path = File.join(output_dir, 'libc-prof-caller-receipt.json')
    compiler = File.realpath(options.fetch(:clang))
    command = [compiler, '--target=m68k-next-nextstep',
               "--sysroot=#{File.realpath(options.fetch(:sysroot))}"]
    command << options.fetch(:resource_dir_flag) if options[:resource_dir_flag]
    command.concat(%w[
      -Wno-extra-tokens -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings
      -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables
      -fno-asynchronous-unwind-tables -msoft-float
      -fno-omit-frame-pointer -fno-inline -MD
    ])
    command << "-O#{options.fetch(:optimization_level)}"
    command << '-pg'
    command.concat(['-MF', depfile, '-MT', object, '-c', source, '-o', object])
    trace_command = driver_trace_command(
      command, source: source, depfile: depfile, object: object,
      trace_output: File.join(output_dir, 'driver-only.s')
    )
    trace_stdout, trace_stderr, trace_status = Open3.capture3(*trace_command)
    File.write(trace_path, trace_stderr + trace_stdout)
    require_condition(trace_status.success?,
                      "Clang -### profiling driver probe failed with status #{trace_status.exitstatus}")
    trace_text = trace_stderr + trace_stdout
    cc1_line = trace_text.lines.find { |line| line.include?('-cc1') }
    forwarded_pg = cc1_forwards_pg?(cc1_line)

    puts "Running: #{Shellwords.join(command)}"
    stdout, stderr, status = Open3.capture3(*command)
    $stdout.write(stdout) unless stdout.empty?
    $stderr.write(stderr) unless stderr.empty?
    require_condition(status.success?,
                      "compiling the -pg caller probe failed with status #{status.exitstatus}")
    require_condition(File.file?(object), 'Clang produced no -pg caller object')
    symbols_text, headers, relocations, disassembly = inspect_object(
      object, nm: options.fetch(:nm), objdump: options.fetch(:objdump)
    )
    require_m68k_object!(headers, 'instrumented caller object')
    validation = validate_caller!(symbols_text: symbols_text,
                                  relocations: relocations,
                                  disassembly: disassembly)
    require_condition(forwarded_pg,
                      'NeXTSTEP driver accepted -pg but omitted -pg from the cc1 command')
    version, version_stderr, version_status = Open3.capture3(compiler, '--version')
    require_condition(version_status.success?, 'could not query compiler version for -pg receipt')
    receipt = {
      'format' => 'NeXTSTEP -pg mcount caller gate receipt v1',
      'source' => { 'path' => source, 'sha256' => source_hash },
      'compiler' => { 'path' => compiler,
                      'sha256' => Digest::SHA256.file(compiler).hexdigest,
                      'version' => version.strip,
                      'version_stderr' => version_stderr.strip },
      'compile_command' => command,
      'driver_trace' => { 'path' => trace_path,
                          'sha256' => Digest::SHA256.file(trace_path).hexdigest,
                          'cc1_contains_pg' => forwarded_pg,
                          'cc1_line' => cc1_line&.strip },
      'object' => { 'path' => File.realpath(object),
                    'sha256' => Digest::SHA256.file(object).hexdigest },
      'validation' => validation
    }
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    stamp = File.join(output_dir, 'libc-prof-caller-validated.json')
    File.write(stamp, JSON.pretty_generate({
      'receipt' => receipt_path,
      'receipt_sha256' => Digest::SHA256.file(receipt_path).hexdigest,
      'mcount_relocation_references' => validation.fetch('mcount_relocation_references')
    }) + "\n")
    puts "Validated original -pg mcount caller: #{stamp}"
  end

  def write_object_stamp!(mode:, options:, record:)
    stamp = File.expand_path(options.fetch(:stamp))
    allowed_root = File.realpath('/mnt/build/llvm')
    require_condition(stamp.start_with?("#{allowed_root}/"),
                      "profiling receipt must remain under #{allowed_root}")
    tools = %i[nm objdump].to_h do |key|
      path = File.realpath(options.fetch(key))
      [key.to_s, { 'path' => path,
                   'sha256' => Digest::SHA256.file(path).hexdigest }]
    end
    File.write(stamp, JSON.pretty_generate({
      'format' => 'NeXT libc-34.1 profiling object gate v1',
      'mode' => mode,
      'tools' => tools,
      'result' => record
    }) + "\n")
    puts "Validated original libc profiling #{mode}: #{stamp}"
  end

  def run!(options)
    case options.fetch(:mode)
    when 'caller'
      run_caller_probe!(options)
    when 'gcrt0'
      receipt = JSON.parse(File.read(options.fetch(:receipt)))
      record = validate_gcrt0!(asm_object: options.fetch(:asm_object),
                               combined_object: options.fetch(:combined_object),
                               receipt: receipt, nm: options.fetch(:nm),
                               objdump: options.fetch(:objdump),
                               translated_object: options[:translated_object],
                               translation_receipt: options[:translation_receipt],
                               ind_list_source_object: options[:ind_list_source_object])
      write_object_stamp!(mode: 'gcrt0', options: options, record: record)
    when 'gmon'
      receipt = JSON.parse(File.read(options.fetch(:receipt)))
      record = validate_gmon!(object: options.fetch(:object),
                              assembly: options.fetch(:assembly),
                              receipt: receipt, nm: options.fetch(:nm),
                              objdump: options.fetch(:objdump))
      write_object_stamp!(mode: 'gmon PROF runtime', options: options,
                          record: record)
    when 'gmon-output'
      record = validate_gmon_output!(path: options.fetch(:output))
      stamp = File.expand_path(options.fetch(:stamp))
      allowed_root = File.realpath('/mnt/build/llvm')
      require_condition(stamp.start_with?("#{allowed_root}/"),
                        "profiling receipt must remain under #{allowed_root}")
      File.write(stamp, JSON.pretty_generate({
        'format' => 'NeXT libc-34.1 guest gmon.out validation v1',
        'result' => record
      }) + "\n")
      puts "Validated guest gmon.out: #{stamp}"
    when 'executable'
      record = validate_profile_executable!(
        binary: options.fetch(:binary), nm: options.fetch(:nm),
        map: options.fetch(:map),
        input_paths: {
          'translated GCRT0' => options.fetch(:startup),
          'original uninstrumented gmon runtime' => options.fetch(:gmon_object),
          'instrumented caller' => options.fetch(:caller_object),
          'original STD libc archive' => options.fetch(:archive),
          'compiler builtins archive' => options.fetch(:builtins)
        }
      )
      write_executable_stamp!(stamp: options.fetch(:stamp),
                              nm: options.fetch(:nm), record: record)
    when 'output-probe-executable'
      record = validate_gmon_output_probe_executable!(
        binary: options.fetch(:binary), nm: options.fetch(:nm),
        map: options.fetch(:map), startup: options.fetch(:startup),
        archive: options.fetch(:archive), builtins: options.fetch(:builtins),
        source: options.fetch(:source)
      )
      write_executable_stamp!(stamp: options.fetch(:stamp),
                              nm: options.fetch(:nm), record: record)
    else
      raise CheckFailure, "unsupported profiling gate mode: #{options.fetch(:mode).inspect}"
    end
  rescue KeyError => error
    raise CheckFailure, "missing required profiling-gate input: #{error.key.inspect}"
  rescue JSON::ParserError => error
    raise CheckFailure, "invalid profiling-gate receipt: #{error.message}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'check-libc-prof-runtime.rb --mode caller|gcrt0|gmon|gmon-output|output-probe-executable [options]'
      parser.on('--mode MODE') { |value| options[:mode] = value }
      parser.on('--source FILE') { |value| options[:source] = value }
      parser.on('--clang FILE') { |value| options[:clang] = value }
      parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
      parser.on('--resource-dir-flag ARG') { |value| options[:resource_dir_flag] = value }
      parser.on('--nm FILE') { |value| options[:nm] = value }
      parser.on('--objdump FILE') { |value| options[:objdump] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--optimization-level LEVEL') do |value|
        options[:optimization_level] = value
      end
      parser.on('--output FILE') { |value| options[:output] = value }
      parser.on('--binary FILE') { |value| options[:binary] = value }
      parser.on('--map FILE') { |value| options[:map] = value }
      parser.on('--startup FILE') { |value| options[:startup] = value }
      parser.on('--gmon-object FILE') { |value| options[:gmon_object] = value }
      parser.on('--caller-object FILE') { |value| options[:caller_object] = value }
      parser.on('--archive FILE') { |value| options[:archive] = value }
      parser.on('--builtins FILE') { |value| options[:builtins] = value }
      parser.on('--stamp FILE') { |value| options[:stamp] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--assembly FILE') { |value| options[:assembly] = value }
      parser.on('--object FILE') { |value| options[:object] = value }
      parser.on('--asm-object FILE') { |value| options[:asm_object] = value }
      parser.on('--combined-object FILE') { |value| options[:combined_object] = value }
      parser.on('--translated-object FILE') { |value| options[:translated_object] = value }
      parser.on('--translation-receipt FILE') { |value| options[:translation_receipt] = value }
      parser.on('--ind-list-source-object FILE') do |value|
        options[:ind_list_source_object] = value
      end
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    if options[:mode] == 'caller'
      %i[source clang sysroot nm objdump output_dir optimization_level].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
      abort 'unsupported --optimization-level' unless %w[0 1 2 3 s z].include?(options[:optimization_level])
    elsif options[:mode] == 'gcrt0'
      %i[receipt asm_object combined_object nm objdump stamp].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
    elsif options[:mode] == 'gmon'
      %i[receipt assembly object nm objdump stamp].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
    elsif options[:mode] == 'gmon-output'
      %i[output stamp].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
    elsif options[:mode] == 'executable'
      %i[binary nm map startup gmon_object caller_object archive builtins stamp].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
    elsif options[:mode] == 'output-probe-executable'
      %i[binary nm map startup archive builtins source stamp].each do |key|
        abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
    else
      abort 'missing or unsupported --mode'
    end
    NextLibcProfRuntimeCheck.run!(options)
  rescue StandardError => error
    warn "original libc profiling gate failed: #{error.message}"
    exit 1
  end
end
