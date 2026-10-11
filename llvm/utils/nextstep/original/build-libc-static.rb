#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Rebuild the historical libc-34.1 STD archive in an output-only directory.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

HISTORICAL_GROUP_ORDER = %w[
  ansi des gen inet net ns stdio next/gen next/compat-4.1 next/net
  next/stdio next/sys next/ansi compat-4.1 compat-sys5 gnu rpc yp
  netinfo mach threads internat
].freeze

SOURCE_TOOL_PATHS = %w[
  sgcmds-18/usr.bin/lorder/lorder.sh
  sgcmds-18/usr.bin/tsort/tsort.c
  cc-31.1/misc/indr.c
  sgcmds-18/usr.bin/vers_string/vers_string.csh
].freeze

class StaticLibcBuild
  class Failure < StandardError; end

  def self.tool_path(path)
    invoked_path = File.expand_path(path)
    raise Failure, "missing executable tool: #{invoked_path}" unless
      File.file?(invoked_path) && File.executable?(invoked_path)
    File.realpath(invoked_path)
    invoked_path
  end

  def self.verify_manifest(source_root, libc_root, manifest_path)
    builder = allocate
    builder.instance_variable_set(:@source_root, File.realpath(source_root))
    builder.instance_variable_set(:@libc_root, File.realpath(libc_root))
    builder.instance_variable_set(:@manifest_path, File.realpath(manifest_path))
    manifest = builder.send(:load_manifest)
    builder.send(:validate_makefile_manifest, manifest)
    puts "Verified original libc Makefile manifest: #{HISTORICAL_GROUP_ORDER.length} groups"
  end

  def initialize(options)
    @options = options
    @source_root = File.realpath(options.fetch(:source_root))
    @libc_root = File.realpath(options.fetch(:libc_root))
    @manifest_path = File.realpath(options.fetch(:manifest))
    @output_dir = File.expand_path(options.fetch(:output_dir))
    @optimization_level = options.fetch(:optimization_level)
    fail "unsupported optimization level #{@optimization_level.inspect}" unless
      @optimization_level.match?(/\A(?:0|1|2|3|s|z)\z/)
    @tools = %i[ar ranlib nm objcopy mc linker compiler].to_h do |key|
      path = self.class.tool_path(options.fetch(key))
      [key, path]
    end
    @group_archives = parse_group_archives(options.fetch(:group_archives))
    @version_object = File.realpath(options.fetch(:version_object))
    @version_receipt_path = File.realpath(options.fetch(:version_receipt))
    @version_receipt = JSON.parse(File.read(@version_receipt_path))
    @ansi_object = File.realpath(options.fetch(:ansi_object))
    @crt0_object = File.realpath(options.fetch(:crt0_object))
    @manifest = load_manifest
    validate_inputs
  end

  def fail(message)
    raise Failure, message
  end

  def run!
    FileUtils.mkdir_p(@output_dir)
    Dir.mktmpdir('next-libc-static-', @output_dir) do |temporary|
      objects_dir = File.join(temporary, 'objects')
      FileUtils.mkdir_p(objects_dir)
      provenance = stage_objects(objects_dir)
      object_names = Dir.children(objects_dir).grep(/\.o\z/).sort
      fail 'original libc extraction produced no objects' if object_names.empty?
      object_paths = object_names.map { |name| File.join(objects_dir, name) }

      symbols = read_nm(object_paths)
      lorder_input = lorder_pairs(object_names, symbols)
      order = bsd_tsort(lorder_input)
      order_path = File.join(temporary, 'lorder-order.txt')
      File.write(order_path, order.join("\n") + "\n")
      edges_path = File.join(temporary, 'lorder-input.txt')
      File.write(edges_path, lorder_input.map { |a, b| "#{a} #{b}" }.join("\n") + "\n")

      base_archive = File.join(temporary, 'libc.a.tmp')
      archive_objects(base_archive, objects_dir, order)
      run_tool([@tools.fetch(:ranlib), base_archive], 'index original lorder archive')

      aliases = calculate_indirections(base_archive, temporary)
      alias_map = File.join(temporary, 'indr-symbol-map.txt')
      File.write(alias_map, aliases.map { |name| "#{name} _#{name}" }.join("\n") +
                            (aliases.empty? ? '' : "\n"))

      translated_archive = File.join(temporary, 'libc.a.translated')
      if aliases.empty?
        FileUtils.cp(base_archive, translated_archive)
      else
        run_tool([@tools.fetch(:objcopy), "--redefine-syms=#{alias_map}",
                  base_archive, translated_archive], 'apply historical indr renames')
      end
      translated_names = archive_members(translated_archive)
      fail 'indr changed the lorder archive member list' unless translated_names == order

      translated_dir = File.join(temporary, 'translated')
      FileUtils.mkdir_p(translated_dir)
      run_tool([@tools.fetch(:ar), 'x', translated_archive],
               'extract the symbol-translated original archive', chdir: translated_dir)
      extracted_names = Dir.children(translated_dir).sort
      fail 'translated archive extraction differs from its member list' unless
        extracted_names == translated_names.sort

      alias_objects = build_alias_objects(aliases, temporary)
      final_archive = File.join(@output_dir, 'libc_static.a')
      FileUtils.rm_f(final_archive)
      final_inputs = alias_objects + order.map { |name| File.join(translated_dir, name) }
      run_tool([@tools.fetch(:ar), 'cr', final_archive, *final_inputs],
               'create original libc_static.a')
      run_tool([@tools.fetch(:ranlib), final_archive], 'index original libc_static.a')

      expected_members = alias_objects.map { |path| File.basename(path) } + order
      actual_members = archive_members(final_archive)
      fail 'combined archive does not preserve alias-first and lorder member order' unless
        actual_members == expected_members
      verify_alias_objects(aliases, alias_objects)
      alias_probe = verify_indirection_link(aliases, symbols, final_archive, temporary)

      output = {
        'format' => 'NeXT Mach-O static libc archive receipt v1',
        'historical_group_order' => HISTORICAL_GROUP_ORDER,
        'source_root' => @source_root,
        'libc_root' => @libc_root,
        'archived_recipe_sources' => @manifest.fetch('tool_sources'),
        'root_makefile_sha256' => @manifest.fetch('root_sha256'),
        'group_makefiles' => @manifest.fetch('groups').to_h do |group, record|
          [group, { 'sha256' => record.fetch(:sha256),
                    'cfiles' => record.fetch(:cfiles),
                    'sfiles' => record.fetch(:sfiles) }]
        end,
        'group_archives' => provenance.fetch(:archives),
        'generated_objects' => provenance.fetch(:generated_objects),
        'version_source' => @version_receipt,
        'extraction_collisions' => provenance.fetch(:collisions),
        'optional_libcsave' => provenance.fetch(:libcsave),
        'object_count' => order.length,
        'tsort_cycle_breaks' => @tsort_cycle_breaks,
        'lorder_input_sha256' => Digest::SHA256.file(edges_path).hexdigest,
        'lorder_input_path' => File.join(@output_dir, 'lorder-input.txt'),
        'lorder_order_sha256' => Digest::SHA256.file(order_path).hexdigest,
        'lorder_order_path' => File.join(@output_dir, 'lorder-order.txt'),
        'base_archive_sha256' => Digest::SHA256.file(base_archive).hexdigest,
        'ansi_test_object_sha256' => Digest::SHA256.file(@ansi_object).hexdigest,
        'crt0_object_sha256' => Digest::SHA256.file(@crt0_object).hexdigest,
        'ind_list' => aliases,
        'ind_list_sha256' => Digest::SHA256.hexdigest(aliases.join("\n") +
                                                       (aliases.empty? ? '' : "\n")),
        'indr_semantics' => 'rename each _name to __name throughout all members; prepend N_INDR _name -> __name members in sorted IND_LIST order',
        'alias_objects' => alias_objects.map do |path|
          { 'member' => File.basename(path),
            'sha256' => Digest::SHA256.file(path).hexdigest }
        end,
        'tools' => @tools.to_h do |name, path|
          [name.to_s, tool_record(path)]
        end,
        'archive' => File.realpath(final_archive),
        'archive_sha256' => Digest::SHA256.file(final_archive).hexdigest,
        'archive_members' => actual_members,
        'linker_command' => @partial_link_command,
        'linker_output_sha256' => @partial_link_sha256,
        'archive_link_probe' => alias_probe,
        'compile_configuration' => {
          'target' => 'm68k-next-nextstep', 'cpu' => 'M68040',
          'optimization_level' => @optimization_level,
          'float_abi' => 'soft-float',
          'source_scoped_fpu_flags' => {
            'gnu/fixdfsi.c' => '-m68881',
            'gnu/fixunsdfsi.c' => '-m68881'
          },
          'ansi_test_optimization_level' => '0',
          'version_object_flags' => ['-fkeep-static-consts']
        },
        'archive_manifest_sha256' => Digest::SHA256.file(@manifest_path).hexdigest,
        'build_helper_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
        'tool_locale' => 'C'
      }
      receipt_path = File.join(@output_dir, 'receipt.json')
      File.write(receipt_path, JSON.pretty_generate(output) + "\n")
      FileUtils.cp(edges_path, File.join(@output_dir, 'lorder-input.txt'))
      FileUtils.cp(order_path, File.join(@output_dir, 'lorder-order.txt'))
      puts "Built original libc_static.a: objects=#{order.length} aliases=#{aliases.length} sha256=#{output.fetch('archive_sha256')}"
      puts "Receipt: #{receipt_path}"
    end
  end

  private

  def parse_group_archives(values)
    entries = {}
    values.each do |value|
      group, kind, path = value.split('|', 3)
      fail "invalid --group-archive value: #{value.inspect}" unless
        group && kind && path && %w[c s mixed].include?(kind)
      fail "unexpected libc group in archive map: #{group}" unless
        HISTORICAL_GROUP_ORDER.include?(group)
      fail "duplicate #{kind} archive for #{group}" if
        (entries[group] ||= {}).key?(kind)
      archive = File.realpath(path)
      fail "missing group archive: #{archive}" unless File.file?(archive)
      entries.fetch(group)[kind] = archive
    end
    entries
  end

  def load_manifest
    lines = File.readlines(@manifest_path, chomp: true)
    root_line = lines.find { |line| line.start_with?('root|') }
    fail 'archive manifest has no pinned libc root Makefile' unless root_line
    _root, root_sha, groups, empty = root_line.split('|', -1)
    fail 'invalid archive manifest root record' unless
      root_sha&.match?(/\A[0-9a-f]{64}\z/) && empty == ''
    order = groups.split
    fail 'archive manifest group order differs from original SUBDIR order' unless
      order == HISTORICAL_GROUP_ORDER

    records = {}
    tool_sources = {}
    lines.each do |line|
      next if line.empty? || line.start_with?('#', 'root|')
      if line.start_with?('tool|')
        _tool, relative, sha, extra = line.split('|', -1)
        fail "invalid static libc tool-source manifest entry: #{line.inspect}" unless
          SOURCE_TOOL_PATHS.include?(relative) && sha&.match?(/\A[0-9a-f]{64}\z/) && extra.nil?
        fail "duplicate static libc tool-source record: #{relative}" if tool_sources.key?(relative)
        tool_sources[relative] = sha
        next
      end
      group, sha, cfiles, sfiles, extra = line.split('|', -1)
      fail "invalid static libc group manifest entry: #{line.inspect}" unless
        group && sha&.match?(/\A[0-9a-f]{64}\z/) && cfiles && sfiles && extra.nil?
      fail "duplicate static libc group record: #{group}" if records.key?(group)
      c = cfiles.split
      s = sfiles.split
      fail "invalid CFILES in archive manifest for #{group}" unless
        c.all? { |name| name.match?(/\A[A-Za-z0-9_]+\.c\z/) }
      fail "invalid SFILES in archive manifest for #{group}" unless
        s.all? { |name| name.match?(/\A[A-Za-z0-9_]+\.s\z/) }
      records[group] = { sha256: sha, cfiles: c, sfiles: s }
    end
    fail 'archive manifest group set differs from original SUBDIR' unless
      records.keys == HISTORICAL_GROUP_ORDER
    fail 'archive manifest tool-source set differs from original recipe inputs' unless
      tool_sources.keys.sort == SOURCE_TOOL_PATHS.sort
    { 'root_sha256' => root_sha, 'groups' => records,
      'tool_sources' => tool_sources }
  end

  def validate_inputs
    validate_makefile_manifest(@manifest)

    fail 'archive map must describe every original libc group' unless
      @group_archives.keys.sort == HISTORICAL_GROUP_ORDER.sort
    @manifest.fetch('groups').each do |group, record|
      expected_kinds = if group == 'threads'
                         %w[mixed]
                       else
                         kinds = []
                         kinds << 'c' unless record.fetch(:cfiles).empty?
                         kinds << 's' unless record.fetch(:sfiles).empty?
                         kinds
                       end
      actual_kinds = @group_archives.fetch(group).keys.sort
      fail "libc/#{group} archive kinds differ (expected #{expected_kinds.sort}, got #{actual_kinds})" unless
        actual_kinds == expected_kinds.sort
    end
    [@version_object, @version_receipt_path, @ansi_object, @crt0_object].each do |path|
      fail "missing static libc link input: #{path}" unless File.file?(path)
    end
    version_source = File.realpath(@version_receipt.fetch('source_path'))
    fail 'libc version source receipt does not match the generated source' unless
      Digest::SHA256.file(version_source).hexdigest == @version_receipt.fetch('source_sha256')
    expected_version_script_sha = manifest_tool_source_sha(
      'sgcmds-18/usr.bin/vers_string/vers_string.csh')
    fail 'libc version source receipt does not match the pinned vers_string script' unless
      @version_receipt.fetch('script_sha256') == expected_version_script_sha
  end

  def manifest_tool_source_sha(relative)
    @manifest.fetch('tool_sources').fetch(relative)
  end

  def validate_makefile_manifest(manifest)
    fail "missing original source root: #{@source_root}" unless File.directory?(@source_root)
    manifest.fetch('tool_sources').each do |relative, expected_sha|
      path = File.join(@source_root, relative)
      fail "missing archived libc recipe source: #{path}" unless File.file?(path)
      actual_sha = Digest::SHA256.file(path).hexdigest
      fail "archived recipe source SHA-256 differs from pinned manifest: #{relative}" unless
        actual_sha == expected_sha
    end

    root_makefile = File.join(@libc_root, 'Makefile')
    fail "missing original root Makefile: #{root_makefile}" unless File.file?(root_makefile)
    actual_root_sha = Digest::SHA256.file(root_makefile).hexdigest
    fail "libc root Makefile SHA-256 differs from pinned recipe: #{actual_root_sha}" unless
      actual_root_sha == manifest.fetch('root_sha256')

    manifest.fetch('groups').each do |group, record|
      makefile = File.join(@libc_root, group, 'Makefile')
      fail "missing original libc/#{group} Makefile" unless File.file?(makefile)
      actual_sha = Digest::SHA256.file(makefile).hexdigest
      fail "libc/#{group} Makefile SHA-256 differs from pinned recipe: #{actual_sha}" unless
        actual_sha == record.fetch(:sha256)
      assignments = make_assignments(makefile)
      %w[CFILES SFILES].each do |name|
        fail "#{makefile} must have exactly one #{name} assignment" unless
          File.binread(makefile).scan(/^\s*#{name}\s*=/).length == 1
      end
      actual_cfiles = expand_make_variables(assignments.fetch('CFILES'), assignments).split
      actual_sfiles = expand_make_variables(assignments.fetch('SFILES'), assignments).split
      fail "libc/#{group} expanded CFILES differ from pinned recipe" unless
        actual_cfiles == record.fetch(:cfiles)
      fail "libc/#{group} expanded SFILES differ from pinned recipe" unless
        actual_sfiles == record.fetch(:sfiles)
    end
  end

  def make_assignments(path)
    lines = File.binread(path).lines
    values = {}
    index = 0
    while index < lines.length
      match = lines[index].chomp.match(/\A\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)\z/)
      unless match
        index += 1
        next
      end
      name, value = match.captures
      chunks = [value.sub(/\\\s*\z/, ' ')]
      while value.match?(/\\\s*\z/)
        index += 1
        fail "unterminated #{name} assignment in #{path}" if index >= lines.length
        value = lines[index].chomp
        chunks << value.sub(/\\\s*\z/, ' ')
      end
      values[name] = chunks.join
      index += 1
    end
    values
  end

  def expand_make_variables(value, assignments, stack = [])
    value.gsub(/\$\(([A-Za-z_][A-Za-z0-9_]*)\)/) do
      name = Regexp.last_match(1)
      fail "unresolved make variable #{name}" unless assignments.key?(name)
      fail "recursive make variable #{name}" if stack.include?(name)
      expand_make_variables(assignments.fetch(name), assignments, stack + [name])
    end
  end

  def expected_members(group, kind)
    record = @manifest.fetch('groups').fetch(group)
    sources = case kind
              when 'c' then record.fetch(:cfiles).uniq
              when 's' then record.fetch(:sfiles)
              when 'mixed' then record.fetch(:cfiles) + record.fetch(:sfiles)
              else fail "invalid archive kind #{kind}"
              end
    sources.map do |source|
      if kind == 'c'
        "#{source}.obj"
      else
        "#{File.basename(source, File.extname(source))}.o"
      end
    end
  end

  def archive_members(archive)
    stdout, stderr, status = capture_tool(@tools.fetch(:ar), 't', archive)
    fail "could not list archive #{archive}: #{stderr}#{stdout}" unless status.success?
    members = stdout.lines.map(&:strip).reject(&:empty?)
    fail "archive has duplicate member names: #{archive}" unless members.uniq == members
    members
  end

  def run_tool(command, purpose, chdir: nil)
    process_options = chdir ? { chdir: chdir } : {}
    stdout, stderr, status = capture_tool(*command, **process_options)
    return [stdout, stderr] if status.success?
    fail "#{purpose} failed (#{command.join(' ')}): #{stderr}#{stdout}"
  end

  def tool_record(path)
    version, = capture_tool(path, '--version')
    { 'path' => path, 'resolved_path' => File.realpath(path),
      'sha256' => Digest::SHA256.file(path).hexdigest,
      'version' => version.lines.first.to_s.strip }
  end

  def capture_tool(*command, **options)
    Open3.capture3({ 'LC_ALL' => 'C' }, *command, **options)
  end

  def stage_objects(objects_dir)
    archive_records = []
    collisions = []
    owners = {}
    HISTORICAL_GROUP_ORDER.each do |group|
      @group_archives.fetch(group).each do |kind, archive|
        members = archive_members(archive)
        expected = expected_members(group, kind)
        fail "libc/#{group} #{kind} archive members differ from its Makefile recipe" unless
          members == expected
        members.each do |member|
          fail "unsafe archive member name #{member.inspect}" unless
            member.match?(/\A[A-Za-z0-9_.+-]+\z/)
          if kind == 'c'
            object_name = member.sub(/\.c\.obj\z/, '.o')
            fail "unexpected C archive member suffix #{member}" if object_name == member
          else
            object_name = member
          end
          data, stderr, status = capture_tool(@tools.fetch(:ar), 'p', archive, member)
          fail "could not extract #{archive}(#{member}): #{stderr}" unless status.success?
          path = File.join(objects_dir, object_name)
          if owners.key?(object_name)
            collisions << { 'member' => object_name, 'overwritten' => owners.fetch(object_name),
                            'replacement' => { 'group' => group, 'kind' => kind,
                                               'archive' => archive, 'member' => member } }
          end
          File.binwrite(path, data)
          owners[object_name] = { 'group' => group, 'kind' => kind,
                                 'archive' => archive, 'member' => member,
                                 'sha256' => Digest::SHA256.hexdigest(data) }
        end
        archive_records << {
          'group' => group, 'kind' => kind, 'path' => archive,
          'sha256' => Digest::SHA256.file(archive).hexdigest,
          'members' => members
        }
      end
    end

    version_member = 'libc_vers.o'
    version_data = File.binread(@version_object)
    if owners.key?(version_member)
      collisions << { 'member' => version_member, 'overwritten' => owners.fetch(version_member),
                      'replacement' => { 'group' => 'generated-version',
                                         'path' => @version_object,
                                         'sha256' => Digest::SHA256.hexdigest(version_data) } }
    end
    File.binwrite(File.join(objects_dir, version_member), version_data)
    owners[version_member] = { 'group' => 'generated-version',
                               'path' => @version_object,
                               'sha256' => Digest::SHA256.hexdigest(version_data) }
    generated_objects = [{ 'member' => version_member,
                           'path' => @version_object,
                           'sha256' => Digest::SHA256.hexdigest(version_data) }]

    optional = File.expand_path('../save/gnusoftfloat.o', @libc_root)
    if File.file?(optional)
      data = File.binread(optional)
      if owners.key?('gnusoftfloat.o')
        collisions << { 'member' => 'gnusoftfloat.o',
                        'overwritten' => owners.fetch('gnusoftfloat.o'),
                        'replacement' => { 'group' => 'optional-libcsave',
                                           'path' => optional,
                                           'sha256' => Digest::SHA256.hexdigest(data) } }
      end
      File.binwrite(File.join(objects_dir, 'gnusoftfloat.o'), data)
      owners['gnusoftfloat.o'] = { 'group' => 'optional-libcsave',
                                   'path' => optional,
                                   'sha256' => Digest::SHA256.hexdigest(data) }
      libcsave = { 'path' => optional, 'present' => true,
                   'sha256' => Digest::SHA256.file(optional).hexdigest,
                   'historical_recipe' => 'copied before lorder archive creation' }
    else
      libcsave = { 'path' => optional, 'present' => false,
                   'historical_recipe' => 'optional cp failure ignored; no member copied' }
    end
    { archives: archive_records, generated_objects: generated_objects,
      collisions: collisions, owners: owners,
      libcsave: libcsave }
  end

  def read_nm(paths)
    stdout, stderr, status = capture_tool(@tools.fetch(:nm), '-g', *paths)
    fail "llvm-nm could not inspect extracted libc objects: #{stderr}#{stdout}" unless
      status.success?
    names = paths.to_h { |path| [File.basename(path), path] }
    current = names.keys.first if names.length == 1
    seen = current ? [current] : []
    records = []
    stdout.each_line do |line|
      stripped = line.strip
      next if stripped.empty? || stripped == 'no symbols'
      heading = if stripped.end_with?(':')
                  stripped.delete_suffix(':')
                elsif stripped.end_with?(': no symbols')
                  stripped.delete_suffix(': no symbols')
                end
      if heading
        member = File.basename(heading)
        fail "llvm-nm reported an unknown object heading: #{stripped}" unless names.key?(member)
        current = member
        seen << current
        next
      end
      fail "llvm-nm symbol line has no member header: #{line.inspect}" unless current
      fields = stripped.split
      next if fields.length < 2
      type = fields[-2]
      symbol = fields[-1]
      next unless type.match?(/\A[A-Za-z?]\z/)
      records << { member: current, type: type, symbol: symbol }
    end
    fail 'llvm-nm did not report every extracted object' unless seen.uniq.sort == names.keys.sort
    records
  end

  def lorder_pairs(object_names, symbols)
    definitions = []
    references = []
    object_names.each do |member|
      symbols.select { |entry| entry.fetch(:member) == member }.each do |entry|
        pair = [entry.fetch(:symbol), member]
        if %w[T D].include?(entry.fetch(:type))
          definitions << pair
        else
          references << pair
        end
      end
    end
    definitions.sort!
    references.sort!
    pairs = object_names.map { |member| [member, member] }
    defs_by_symbol = definitions.group_by(&:first)
    refs_by_symbol = references.group_by(&:first)
    (defs_by_symbol.keys & refs_by_symbol.keys).sort.each do |symbol|
      refs_by_symbol.fetch(symbol).each do |_name, reference_member|
        defs_by_symbol.fetch(symbol).each do |_name, definition_member|
          pairs << [reference_member, definition_member]
        end
      end
    end
    pairs
  end

  def bsd_tsort(pairs)
    @tsort_cycle_breaks = []
    nodes = []
    incoming = {}
    pairs.each do |before, after|
      nodes << before unless incoming.key?(before)
      incoming[before] ||= []
      nodes << after unless incoming.key?(after)
      incoming[after] ||= []
      next if before == after || incoming.fetch(after).include?(before)
      incoming.fetch(after).unshift(before)
    end
    live = nodes.to_h { |name| [name, true] }
    output = []
    until live.empty?
      available = nodes.find do |name|
        live[name] && incoming.fetch(name).none? { |predecessor| live[predecessor] }
      end
      unless available
        available = bsd_find_cycle(nodes, incoming, live)
        @tsort_cycle_breaks << available
      end
      fail 'historical tsort could not break a dependency cycle' unless available
      output << available
      live.delete(available)
    end
    output
  end

  def bsd_find_cycle(nodes, incoming, live)
    first = nodes.find { |name| live[name] }
    visited = {}
    visit = lambda do |name|
      return nil unless live[name]
      return name if visited[name]
      visited[name] = true
      incoming.fetch(name).each do |predecessor|
        found = visit.call(predecessor)
        return found if found
      end
      nil
    end
    cycle_node = visit.call(first)
    fail 'historical tsort cycle walk found no cycle' unless cycle_node
    cycle_node
  end

  def calculate_indirections(base_archive, temporary)
    ansi_symbols = filter_ansi_symbols(read_nm([@ansi_object]))
    partial = File.join(temporary, 'tmp-ansi2')
    command = [@tools.fetch(:linker), '-arch', 'm68k', '-r', '-o', partial,
               @crt0_object, @ansi_object, base_archive]
    run_tool(command, 'derive original libc IND_LIST with relocatable link')
    linked_symbols = filter_ansi_symbols(read_nm([partial]))
    aliases = (ansi_symbols ^ linked_symbols).sort
    invalid = aliases.reject { |name| name.match?(/\A_[A-Za-z0-9_]+\z/) }
    fail "IND_LIST contains unsupported historical symbol names: #{invalid.inspect}" unless
      invalid.empty?
    @partial_link_command = command
    @partial_link_sha256 = Digest::SHA256.file(partial).hexdigest
    aliases
  end

  def filter_ansi_symbols(records)
    records.filter_map do |entry|
      next unless %w[T U D C B].include?(entry.fetch(:type))
      symbol = entry.fetch(:symbol)
      symbol if symbol.match?(/\A_[^_][^ ]*\z/)
    end.uniq.sort
  end

  def archive_objects(archive, objects_dir, order)
    paths = order.map { |member| File.join(objects_dir, member) }
    run_tool([@tools.fetch(:ar), 'cr', archive, *paths],
             'create lorder-sorted libc.a.tmp', chdir: objects_dir)
    fail 'lorder archive member list differs from computed tsort order' unless
      archive_members(archive) == order
  end

  def build_alias_objects(aliases, temporary)
    alias_dir = File.join(temporary, 'indirect')
    FileUtils.mkdir_p(alias_dir)
    aliases.each_with_index.map do |name, index|
      member = format('INDR%05d.o', index)
      source = File.join(alias_dir, member.sub(/\.o\z/, '.s'))
      object = File.join(alias_dir, member)
      internal = "_#{name}"
      File.write(source, ".globl #{name}\n.set #{name}, #{internal}\n")
      run_tool([@tools.fetch(:mc), '--triple=m68k-next-nextstep',
                '-mcpu=M68030', '-filetype=obj', source, '-o', object],
               "assemble historical indr member #{member}")
      object
    end
  end

  def verify_alias_objects(aliases, paths)
    fail 'generated indirect-object count differs from IND_LIST' unless paths.length == aliases.length
    return if aliases.empty?
    stdout, stderr, status = capture_tool(@tools.fetch(:nm), '-g', *paths)
    fail "could not verify historical indirect objects: #{stderr}#{stdout}" unless status.success?
    alias_names = stdout.lines.filter_map do |line|
      match = line.strip.match(/\AI\s+(\S+)\s+\(indirect for (\S+)\)\z/)
      match && [match[1], match[2]]
    end
    expected = aliases.map { |name| [name, "_#{name}"] }
    fail 'generated archive aliases differ from sorted IND_LIST' unless alias_names == expected
  end

  def verify_indirection_link(aliases, symbols, archive, temporary)
    return { 'status' => 'no IND_LIST aliases' } if aliases.empty?
    defined_symbols = symbols.select { |entry| %w[T D].include?(entry.fetch(:type)) }
                             .map { |entry| entry.fetch(:symbol) }.uniq
    candidate = aliases.find { |name| defined_symbols.include?(name) }
    fail 'IND_LIST has no alias whose internal target is defined in the libc objects' unless candidate

    source = File.join(temporary, 'alias-link-probe.s')
    object = File.join(temporary, 'alias-link-probe.o')
    linked = File.join(temporary, 'alias-link-probe-linked.o')
    File.write(source, ".globl _libc_indr_probe\n_libc_indr_probe:\n  jsr #{candidate}\n  rts\n")
    run_tool([@tools.fetch(:mc), '--triple=m68k-next-nextstep',
              '-mcpu=M68040', '-filetype=obj', source, '-o', object],
             'assemble static libc alias link probe')
    command = [@tools.fetch(:linker), '-arch', 'm68k', '-r', '-o', linked,
               object, archive]
    run_tool(command, 'link a consumer through an original libc N_INDR alias')
    records = read_nm([linked])
    fail "libc N_INDR alias #{candidate} did not resolve through the archive" if
      records.any? { |entry| entry.fetch(:symbol) == candidate && entry.fetch(:type) == 'U' }
    { 'status' => 'passed', 'alias' => candidate,
      'target' => "_#{candidate}", 'command' => command,
      'output_sha256' => Digest::SHA256.file(linked).hexdigest }
  end
end

def self_test!
  builder = StaticLibcBuild.allocate
  graph = [['a.o', 'a.o'], ['b.o', 'b.o'], ['c.o', 'c.o'],
           ['a.o', 'b.o'], ['b.o', 'c.o']]
  actual = builder.send(:bsd_tsort, graph)
  raise "BSD tsort self-test mismatch: #{actual.inspect}" unless actual == %w[a.o b.o c.o]

  cycle = [['a.o', 'a.o'], ['b.o', 'b.o'], ['a.o', 'b.o'], ['b.o', 'a.o']]
  actual_cycle = builder.send(:bsd_tsort, cycle)
  raise "BSD tsort cycle self-test mismatch: #{actual_cycle.inspect}" unless
    actual_cycle == %w[a.o b.o]
  raise 'BSD tsort cycle-break node mismatch' unless
    builder.instance_variable_get(:@tsort_cycle_breaks) == ['a.o']
  raise 'historical group order self-test mismatch' unless HISTORICAL_GROUP_ORDER.length == 22

  Dir.mktmpdir('next-libc-ranlib-alias-') do |dir|
    archive_driver = File.join(dir, 'llvm-ar')
    ranlib_alias = File.join(dir, 'llvm-ranlib')
    File.write(archive_driver, "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, archive_driver)
    File.symlink(File.basename(archive_driver), ranlib_alias)
    resolved = StaticLibcBuild.tool_path(ranlib_alias)
    raise 'ranlib alias self-test lost the invoked program name' unless
      resolved == ranlib_alias && File.realpath(resolved) == archive_driver
  end
  puts 'original static libc lorder/tsort self-test passed'
end

if $PROGRAM_NAME == __FILE__
  begin
    options = { group_archives: [] }
    OptionParser.new do |parser|
      parser.banner = 'build-libc-static.rb --libc-root DIR --manifest FILE --output-dir DIR [options]'
      parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--manifest FILE') { |value| options[:manifest] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
      parser.on('--version-object FILE') { |value| options[:version_object] = value }
      parser.on('--version-receipt FILE') { |value| options[:version_receipt] = value }
      parser.on('--group-archive GROUP|KIND|FILE') do |value|
        options[:group_archives] << value
      end
      parser.on('--ansi-object FILE') { |value| options[:ansi_object] = value }
      parser.on('--crt0-object FILE') { |value| options[:crt0_object] = value }
      parser.on('--ar FILE') { |value| options[:ar] = value }
      parser.on('--ranlib FILE') { |value| options[:ranlib] = value }
      parser.on('--nm FILE') { |value| options[:nm] = value }
      parser.on('--objcopy FILE') { |value| options[:objcopy] = value }
      parser.on('--mc FILE') { |value| options[:mc] = value }
      parser.on('--linker FILE') { |value| options[:linker] = value }
      parser.on('--compiler FILE') { |value| options[:compiler] = value }
      parser.on('--verify-manifest') { options[:verify_manifest] = true }
      parser.on('--self-test') { options[:self_test] = true }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    if options[:self_test]
      self_test!
    elsif options[:verify_manifest]
      abort 'missing required options: source_root, libc_root, manifest' unless
        options[:source_root] && options[:libc_root] && options[:manifest]
      StaticLibcBuild.verify_manifest(options.fetch(:source_root), options.fetch(:libc_root),
                                      options.fetch(:manifest))
    else
      required = %i[source_root libc_root manifest output_dir optimization_level version_object
                    version_receipt ansi_object crt0_object ar ranlib
                    nm objcopy mc linker compiler]
      missing = required.reject { |key| options.key?(key) }
      abort "missing required options: #{missing.join(', ')}" unless missing.empty?
      StaticLibcBuild.new(options).run!
    end
  rescue StandardError => error
    warn "original static libc build failed: #{error.message}"
    exit 1
  end
end
