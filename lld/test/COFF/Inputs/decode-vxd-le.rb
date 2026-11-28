#!/usr/bin/env ruby
# Independent, bounds-checked LE/VxD reader for local acceptance work.
#
# This is intentionally not run by lit: Ruby is optional for ordinary LLVM
# builds. It decodes the tables used by Chicago's loader and can simulate the
# supported 32-bit fixups under two distinct object base maps.

require 'json'
require 'optparse'

class LEError < StandardError; end

class LEImage
  HEADER_SIZE = 0xAC
  VXD_HEADER_SIZE = 0xC4
  OBJECT_SIZE = 0x18
  RESOURCE_SIZE = 14
  PAGE_FLAGS = { 0 => 'legal', 1 => 'iterated', 2 => 'invalid', 3 => 'zeroed', 4 => 'range' }.freeze
  SOURCE_WIDTH = { 0 => 1, 2 => 2, 3 => 4, 5 => 2, 6 => 6, 7 => 4, 8 => 4 }.freeze
  SOURCE_NAME = { 0 => 'byte', 2 => 'selector16', 3 => 'pointer16:16', 5 => 'offset16', 6 => 'pointer16:32', 7 => 'offset32', 8 => 'relative32' }.freeze
  RELATIVE_TABLES = %i[obj_table_off obj_page_map_off iter_data_map rsrc_table_off
                       res_name_table entry_table_off dir_table_off fixup_page_off
                       fixup_rec_off imp_mod_off imp_proc_off page_checksum].freeze

  attr_reader :header, :objects, :pages, :fixups, :entries, :imports, :resources,
              :ddb, :file_size

  def initialize(data)
    @data = data.b
    @file_size = @data.bytesize
    parse_header
    parse_objects_and_pages
    parse_entries
    parse_imports
    parse_resources
    parse_fixups
    parse_ddb
    parse_vxd_version_resource
  end

  def u8(off, limit = @file_size, what = 'byte')
    check_range(off, 1, limit, what)
    @data.getbyte(off)
  end

  def u16(off, limit = @file_size, what = 'word')
    check_range(off, 2, limit, what)
    @data.getbyte(off) | (@data.getbyte(off + 1) << 8)
  end

  def u24be(off, limit = @file_size, what = '24-bit page index')
    check_range(off, 3, limit, what)
    (@data.getbyte(off) << 16) | (@data.getbyte(off + 1) << 8) | @data.getbyte(off + 2)
  end

  def u32(off, limit = @file_size, what = 'dword')
    check_range(off, 4, limit, what)
    @data.getbyte(off) | (@data.getbyte(off + 1) << 8) |
      (@data.getbyte(off + 2) << 16) | (@data.getbyte(off + 3) << 24)
  end

  def s16(off, limit = @file_size, what = 'signed word')
    value = u16(off, limit, what)
    value >= 0x8000 ? value - 0x10000 : value
  end

  def s32(value)
    value >= 0x80000000 ? value - 0x100000000 : value
  end

  def check_range(off, len, limit, what)
    if off.negative? || len.negative? || off > limit || len > limit - off
      raise LEError, "#{what} out of bounds: offset 0x#{off.to_i.to_s(16)}, length 0x#{len.to_i.to_s(16)}, limit 0x#{limit.to_i.to_s(16)}"
    end
  end

  def relative_range(rel, len, what, optional: false)
    if optional && rel.zero?
      return nil
    end
    abs = @le_off + rel
    check_range(abs, len, @file_size, what)
    abs
  end

  def table_end(abs_start, rel_start, what)
    candidates = RELATIVE_TABLES.filter_map do |field|
      rel = @header[field]
      @le_off + rel if rel.positive? && rel > rel_start
    end
    candidates << @header[:data_pages_off] if @header[:data_pages_off] > abs_start
    candidates << @header[:nonres_name_off] if @header[:nonres_name_off] > abs_start
    abs_end = candidates.select { |candidate| candidate <= @file_size }.min || @file_size
    raise LEError, "#{what} starts beyond its next table" if abs_end < abs_start
    abs_end
  end

  def parse_header
    check_range(0, 0x40, @file_size, 'MZ header')
    raise LEError, 'missing MZ signature' unless @data.byteslice(0, 2) == 'MZ'
    @le_off = u32(0x3c, @file_size, 'MZ e_lfanew')
    check_range(@le_off, HEADER_SIZE, @file_size, 'LE header')
    raise LEError, 'missing LE signature at MZ e_lfanew' unless @data.byteslice(@le_off, 2) == 'LE'

    fields = {
      byte_order: [2, :u8], word_order: [3, :u8], format_level: [4, :u32],
      cpu_type: [8, :u16], os_type: [10, :u16], module_version: [12, :u32],
      module_flags: [16, :u32], num_pages: [20, :u32], start_object: [24, :u32],
      eip: [28, :u32], stack_object: [32, :u32], esp: [36, :u32],
      page_size: [40, :u32], last_page_size: [44, :u32], fixup_size: [48, :u32],
      fixup_checksum: [52, :u32], loader_size: [56, :u32], loader_checksum: [60, :u32],
      obj_table_off: [64, :u32], obj_count: [68, :u32], obj_page_map_off: [72, :u32],
      iter_data_map: [76, :u32], rsrc_table_off: [80, :u32], rsrc_count: [84, :u32],
      res_name_table: [88, :u32], entry_table_off: [92, :u32], dir_table_off: [96, :u32],
      dir_count: [100, :u32], fixup_page_off: [104, :u32], fixup_rec_off: [108, :u32],
      imp_mod_off: [112, :u32], imp_mod_count: [116, :u32], imp_proc_off: [120, :u32],
      page_checksum: [124, :u32], data_pages_off: [128, :u32], preload_pages: [132, :u32],
      nonres_name_off: [136, :u32], nonres_name_len: [140, :u32], nonres_checksum: [144, :u32],
      auto_data_obj: [148, :u32], debug_info_off: [152, :u32], debug_info_len: [156, :u32],
      inst_preload: [160, :u32], inst_demand: [164, :u32], heap_size: [168, :u32]
    }
    @header = fields.to_h do |name, (offset, kind)|
      [name, public_send(kind, @le_off + offset, @file_size, "LE header #{name}")]
    end
    check_range(@le_off, VXD_HEADER_SIZE, @file_size, 'VxD LE header extension')
    @header[:vxd_resource_file_offset] = u32(@le_off + 0xB8, @file_size, 'VxD version resource offset')
    @header[:vxd_resource_length] = u32(@le_off + 0xBC, @file_size, 'VxD version resource length')
    @header[:vxd_device_id] = u16(@le_off + 0xC0, @file_size, 'VxD header device ID')
    @header[:vxd_ddk_version] = u16(@le_off + 0xC2, @file_size, 'VxD header DDK version')
    @header[:le_header_file_offset] = @le_off
    raise LEError, "unsupported byte/word order #{@header[:byte_order]}/#{@header[:word_order]}" unless @header[:byte_order].zero? && @header[:word_order].zero?
    page_size = @header[:page_size]
    if page_size < 512 || page_size > 65_536 || (page_size & (page_size - 1)) != 0
      raise LEError, "invalid LE page size #{page_size}"
    end
    if @header[:last_page_size] > page_size
      raise LEError, "last-page size #{@header[:last_page_size]} exceeds page size #{page_size}"
    end
    if @header[:obj_count] > 65_535 || @header[:num_pages] > 0x1000000
      raise LEError, 'unreasonable object or page count'
    end
    if @header[:start_object].positive? && @header[:start_object] > @header[:obj_count]
      raise LEError, "start object #{@header[:start_object]} is out of range"
    end
    if @header[:stack_object].positive? && @header[:stack_object] > @header[:obj_count]
      raise LEError, "stack object #{@header[:stack_object]} is out of range"
    end
  end

  def parse_objects_and_pages
    count = @header[:obj_count]
    object_abs = relative_range(@header[:obj_table_off], count * OBJECT_SIZE, 'LE object table', optional: count.zero?)
    @objects = []
    count.times do |index|
      off = object_abs + index * OBJECT_SIZE
      @objects << {
        number: index + 1, virtual_size: u32(off), reloc_base: u32(off + 4),
        flags: u32(off + 8), page_map_index: u32(off + 12),
        page_map_count: u32(off + 16), reserved: u32(off + 20), pages: []
      }
    end

    total_pages = @objects.sum { |object| object[:page_map_count] }
    unless total_pages == @header[:num_pages]
      raise LEError, "object page-map counts total #{total_pages}, header says #{@header[:num_pages]}"
    end
    map_abs = relative_range(@header[:obj_page_map_off], total_pages * 4, 'LE object page map', optional: total_pages.zero?)
    @pages = []
    next_global_page = 0
    @objects.each do |object|
      first = object[:page_map_index]
      count_for_object = object[:page_map_count]
      if count_for_object.positive? && first.zero?
        raise LEError, "object #{object[:number]} has a zero one-based page-map index"
      end
      if first + count_for_object - 1 > total_pages
        raise LEError, "object #{object[:number]} page-map range exceeds #{total_pages} entries"
      end
      object[:memory] = ("\0".b * object[:virtual_size]) if object[:virtual_size] <= 16 * 1024 * 1024
      object[:initialized_bytes] = 0
      count_for_object.times do |local_page|
        global_index = first - 1 + local_page
        off = map_abs + global_index * 4
        page_index = u24be(off, @file_size, 'LE page-map data index')
        flags = u8(off + 3, @file_size, 'LE page-map flags')
        flag_name = PAGE_FLAGS[flags]
        raise LEError, "unknown page-map flags 0x#{flags.to_s(16)}" unless flag_name
        if page_index.zero? && flags.zero?
          # Chicago's loader treats a legal zero page index as already zeroed.
        elsif flags.zero?
          if page_index > @header[:num_pages]
            raise LEError, "page data index #{page_index} exceeds #{@header[:num_pages]} pages"
          end
          data_off = @header[:data_pages_off] + (page_index - 1) * @header[:page_size]
          amount = if page_index == @header[:num_pages] && @header[:last_page_size].positive?
                     @header[:last_page_size]
                   else
                     @header[:page_size]
                   end
          check_range(data_off, amount, @file_size, "page #{page_index} data")
          dest = local_page * @header[:page_size]
          copy_len = [amount, [object[:virtual_size] - dest, 0].max].min
          if copy_len.positive?
            object[:memory][dest, copy_len] = @data.byteslice(data_off, copy_len) if object[:memory]
            object[:initialized_bytes] += copy_len
          end
        elsif flags == 1
          raise LEError, 'iterated/compressed LE pages are not supported by this decoder'
        elsif page_index.positive? && flags != 2
          raise LEError, "non-legal page type #{flag_name} unexpectedly has data index #{page_index}"
        end
        page = { global_index: next_global_page, object: object[:number], object_page: local_page,
                 data_page_index: page_index, flags: flags, type: flag_name }
        object[:pages] << page
        @pages << page
        next_global_page += 1
      end
      object[:zero_fill_bytes] = object[:virtual_size] - object[:initialized_bytes]
    end
  end

  def object_memory(number)
    object = @objects.fetch(number - 1) { raise LEError, "object index #{number} is out of range" }
    return object[:memory] if object[:memory]
    raise LEError, "object #{number} is too large to materialize (over 16 MB)"
  end

  def parse_entries
    @entries = []
    rel = @header[:entry_table_off]
    return if rel.zero?
    abs = relative_range(rel, 1, 'LE entry table')
    limit = table_end(abs, rel, 'entry table')
    cursor = abs
    ordinal = 1
    terminated = false
    while cursor < limit
      count = u8(cursor, limit, 'entry bundle count')
      cursor += 1
      if count.zero?
        terminated = true
        break
      end
      type = u8(cursor, limit, 'entry bundle type')
      cursor += 1
      if type == 0
        count.times do
          @entries << { ordinal: ordinal, empty: true }
          ordinal += 1
        end
        next
      end
      raise LEError, "unsupported entry bundle type #{type}" unless (1..4).cover?(type)
      object_or_reserved = u16(cursor, limit, 'entry bundle object')
      cursor += 2
      count.times do
        flags = u8(cursor, limit, 'entry flags')
        cursor += 1
        if type == 1
          offset = u16(cursor, limit, '16-bit entry offset')
          cursor += 2
          @entries << { ordinal: ordinal, object: object_or_reserved, offset: offset, flags: flags, type: type }
        elsif type == 2
          offset = u16(cursor, limit, 'call-gate entry offset')
          selector = u16(cursor + 2, limit, 'call-gate selector')
          cursor += 4
          @entries << { ordinal: ordinal, object: object_or_reserved, offset: offset, selector: selector, flags: flags, type: type }
        elsif type == 3
          offset = u32(cursor, limit, '32-bit entry offset')
          cursor += 4
          @entries << { ordinal: ordinal, object: object_or_reserved, offset: offset, flags: flags, type: type }
        else
          module_or_ordinal = u16(cursor, limit, 'forwarder module ordinal')
          proc_offset = u32(cursor + 2, limit, 'forwarder procedure offset')
          cursor += 6
          @entries << { ordinal: ordinal, forwarder_module: module_or_ordinal,
                        forwarder_procedure_offset: proc_offset, flags: flags, type: type }
        end
        ordinal += 1
      end
    end
    raise LEError, 'entry table has no zero-count terminator' unless terminated
    @entries.each do |entry|
      next unless entry[:object]
      obj = @objects.fetch(entry[:object] - 1) { raise LEError, "entry ordinal #{entry[:ordinal]} has out-of-range object #{entry[:object]}" }
      if entry[:offset] > obj[:virtual_size]
        raise LEError, "entry ordinal #{entry[:ordinal]} offset exceeds object #{entry[:object]}"
      end
    end
  end

  def parse_length_prefixed_strings(rel, count, label)
    return [] if count.zero?
    raise LEError, "#{label} has entries but a zero table offset" if rel.zero?
    abs = relative_range(rel, 1, label)
    limit = table_end(abs, rel, label)
    cursor = abs
    Array.new(count) do |index|
      length = u8(cursor, limit, "#{label} string #{index + 1} length")
      cursor += 1
      check_range(cursor, length, limit, "#{label} string #{index + 1}")
      value = @data.byteslice(cursor, length).force_encoding(Encoding::UTF_8).scrub
      cursor += length
      value
    end
  end

  def parse_imports
    @imports = { modules: parse_length_prefixed_strings(@header[:imp_mod_off], @header[:imp_mod_count], 'import module table'),
                 procedures: {} }
  end

  def procedure_name(offset)
    rel = @header[:imp_proc_off]
    raise LEError, 'import-by-name fixup has a zero procedure table offset' if rel.zero?
    abs = relative_range(rel + offset, 1, 'import procedure name')
    limit = table_end(@le_off + rel, rel, 'import procedure table')
    length = u8(abs, limit, 'import procedure name length')
    check_range(abs + 1, length, limit, 'import procedure name')
    name = @data.byteslice(abs + 1, length).force_encoding(Encoding::UTF_8).scrub
    @imports[:procedures][offset] = name
    name
  end

  def parse_resources
    count = @header[:rsrc_count]
    rel = @header[:rsrc_table_off]
    @resources = []
    return if count.zero?
    raise LEError, 'resource count is nonzero but resource table offset is zero' if rel.zero?
    abs = relative_range(rel, count * RESOURCE_SIZE, 'LE resource table')
    count.times do |index|
      off = abs + index * RESOURCE_SIZE
      type = u16(off)
      name = u16(off + 2)
      size = u32(off + 4)
      object_num = u16(off + 8)
      data_offset = u32(off + 10)
      obj = @objects.fetch(object_num - 1) { raise LEError, "resource #{index + 1} has out-of-range object #{object_num}" }
      if data_offset > obj[:virtual_size] || size > obj[:virtual_size] - data_offset
        raise LEError, "resource #{index + 1} exceeds object #{object_num}"
      end
      payload = object_memory(object_num).byteslice(data_offset, size)
      @resources << { index: index + 1, type_id: type, name_id: name, size: size,
                      object: object_num, offset: data_offset, version_info: parse_version_info(payload) }
    end
  end

  def parse_version_info(payload)
    return nil if payload.nil? || payload.bytesize < 6
    declared = payload.unpack1('v')
    return nil if declared < 6 || declared > payload.bytesize
    # Retail Win95 VxDs use an ANSI key with no wType word; llvm-rc emits the
    # standard UTF-16 key and zero wType. Accept both resource payload forms.
    ansi_key = "VS_VERSION_INFO\0".b
    wide_key = "VS_VERSION_INFO\0".encode(Encoding::UTF_16LE).b
    if payload.byteslice(4, ansi_key.bytesize) == ansi_key
      layout = 'legacy-vxd-ansi'
      value_length = payload.byteslice(2, 2).unpack1('v')
      value_start = (4 + ansi_key.bytesize + 3) & ~3
    elsif payload.byteslice(6, wide_key.bytesize) == wide_key && payload.byteslice(4, 2).unpack1('v').zero?
      layout = 'win32-utf16'
      value_length = payload.byteslice(2, 2).unpack1('v')
      value_start = (6 + wide_key.bytesize + 3) & ~3
    else
      return nil
    end
    return nil if value_length < 52 || value_start + value_length > declared
    signature = payload.byteslice(value_start, 4).unpack1('V')
    return nil unless signature == 0xFEEF04BD
    fixed = payload.byteslice(value_start, 52).unpack('V13')
    { layout: layout, signature: fixed[0], struct_version: fixed[1], file_version_ms: fixed[2],
      file_version_ls: fixed[3], product_version_ms: fixed[4], product_version_ls: fixed[5],
      file_flags_mask: fixed[6], file_flags: fixed[7], file_os: fixed[8],
      file_type: fixed[9], file_subtype: fixed[10], file_date_ms: fixed[11], file_date_ls: fixed[12] }
  end

  def parse_fixups
    @fixups = []
    @fixup_record_bytes = 0
    size = @header[:fixup_size]
    return if size.zero?
    page_count = @header[:num_pages]
    page_table_size = (page_count + 1) * 4
    raise LEError, 'fixup section is shorter than its page table' if size < page_table_size
    # LE fixup_size spans the page table, records, import tables, and any gap
    # before data pages. The final page-table sentinel gives record bytes only.
    page_abs = relative_range(@header[:fixup_page_off], page_table_size, 'LE fixup page table')
    section_end_rel = @header[:fixup_page_off] + size
    relative_range(@header[:fixup_page_off], size, 'LE fixup section')
    if @header[:fixup_rec_off] < @header[:fixup_page_off] + page_table_size
      raise LEError, 'LE fixup record table overlaps the page table'
    end
    offsets = Array.new(page_count + 1) { |i| u32(page_abs + i * 4) }
    offsets.each_cons(2) do |left, right|
      raise LEError, 'fixup-page offsets are not monotonic' if right < left
    end
    @fixup_record_bytes = offsets.last
    record_end_rel = @header[:fixup_rec_off] + @fixup_record_bytes
    if record_end_rel > section_end_rel
      raise LEError, "final fixup-page sentinel #{@fixup_record_bytes} exceeds the fixup section"
    end
    rec_abs = relative_range(@header[:fixup_rec_off], @fixup_record_bytes, 'LE fixup record table')
    offsets.each_with_index do |start_offset, page_index|
      next if page_index == page_count
      end_offset = offsets[page_index + 1]
      parse_page_fixups(rec_abs, start_offset, end_offset, page_index)
    end
  end

  def parse_page_fixups(rec_abs, start_offset, end_offset, page_index)
    page = @pages.fetch(page_index) { raise LEError, "fixup page #{page_index + 1} has no object page" }
    cursor = rec_abs + start_offset
    limit = rec_abs + end_offset
    while cursor < limit
      record_start = cursor
      source_flags = u8(cursor, limit, 'fixup source flags')
      target_flags = u8(cursor + 1, limit, 'fixup target flags')
      cursor += 2
      source_type = source_flags & 0x0F
      source_name = SOURCE_NAME[source_type]
      width = SOURCE_WIDTH[source_type]
      raise LEError, "unsupported fixup source type #{source_type}" unless source_name && width
      source_list = (source_flags & 0x20) != 0
      if source_list
        source_count = u8(cursor, limit, 'fixup source-list count')
        cursor += 1
        raise LEError, 'empty fixup source list' if source_count.zero?
        source_offsets = nil
      else
        source_offsets = [s16(cursor, limit, 'fixup source offset')]
        cursor += 2
      end

      target_type = target_flags & 3
      target = { type: target_type }
      index_16 = (target_flags & 0x40) != 0
      offset_32 = (target_flags & 0x10) != 0
      ordinal_8 = (target_flags & 0x80) != 0
      index_width = index_16 ? 2 : 1
      if target_type == 0
        target[:object] = index_width == 2 ? u16(cursor, limit, 'fixup target object') : u8(cursor, limit, 'fixup target object')
        cursor += index_width
        if target[:object].zero? || target[:object] > @objects.length
          raise LEError, "fixup target object #{target[:object]} is out of range"
        end
        target[:offset] = offset_32 ? u32(cursor, limit, 'fixup target offset') : u16(cursor, limit, 'fixup target offset')
        cursor += offset_32 ? 4 : 2
        target[:name] = 'internal'
      elsif target_type == 1
        target[:module_index] = index_width == 2 ? u16(cursor, limit, 'import module index') : u8(cursor, limit, 'import module index')
        cursor += index_width
        module_name = @imports[:modules].fetch(target[:module_index] - 1) { raise LEError, "import module index #{target[:module_index]} is out of range" }
        if ordinal_8
          target[:ordinal] = u8(cursor, limit, 'import ordinal')
          cursor += 1
        elsif offset_32
          target[:ordinal] = u32(cursor, limit, 'import ordinal')
          cursor += 4
        else
          target[:ordinal] = u16(cursor, limit, 'import ordinal')
          cursor += 2
        end
        target[:module] = module_name
        target[:name] = "#{module_name}.##{target[:ordinal]}"
      elsif target_type == 2
        target[:module_index] = index_width == 2 ? u16(cursor, limit, 'import module index') : u8(cursor, limit, 'import module index')
        cursor += index_width
        target[:procedure_offset] = offset_32 ? u32(cursor, limit, 'import procedure offset') : u16(cursor, limit, 'import procedure offset')
        cursor += offset_32 ? 4 : 2
        module_name = @imports[:modules].fetch(target[:module_index] - 1) { raise LEError, "import module index #{target[:module_index]} is out of range" }
        target[:module] = module_name
        target[:procedure] = procedure_name(target[:procedure_offset])
        target[:name] = "#{module_name}.#{target[:procedure]}"
      else
        target[:ordinal] = index_width == 2 ? u16(cursor, limit, 'entry-table ordinal') : u8(cursor, limit, 'entry-table ordinal')
        cursor += index_width
        entry = @entries.find { |item| item[:ordinal] == target[:ordinal] && item[:object] }
        raise LEError, "internal entry target ordinal #{target[:ordinal]} is unresolved" unless entry
        target[:object] = entry[:object]
        target[:offset] = entry[:offset]
        target[:name] = "entry:#{target[:ordinal]}"
      end

      if (target_flags & 0x04) != 0
        target[:addend] = if (target_flags & 0x20) != 0
                            s32(u32(cursor, limit, '32-bit fixup addend'))
                          else
                            value = u16(cursor, limit, '16-bit fixup addend')
                            value >= 0x8000 ? value - 0x10000 : value
                          end
        cursor += (target_flags & 0x20) != 0 ? 4 : 2
      else
        target[:addend] = 0
      end

      if source_list
        source_offsets = Array.new(source_count) do
          value = s16(cursor, limit, 'fixup source-list offset')
          cursor += 2
          value
        end
      end

      fixup = { page: page_index + 1, object: page[:object], object_page: page[:object_page],
                source_type: source_type, source: source_name, width: width,
                source_offsets: source_offsets, target: target, record_offset: record_start - rec_abs }
      source_offsets.each do |source_offset|
        logical_offset = page[:object_page] * @header[:page_size] + source_offset
        if logical_offset.negative? || logical_offset > @objects[page[:object] - 1][:virtual_size] ||
           width > @objects[page[:object] - 1][:virtual_size] - logical_offset
          raise LEError, "fixup source #{source_offset} on object #{page[:object]} page #{page[:object_page]} exceeds its virtual size"
        end
      end
      @fixups << fixup
      raise LEError, "fixup record at 0x#{record_start.to_s(16)} did not advance" if cursor <= record_start
    end
  end

  def parse_ddb
    first = @entries.find { |entry| entry[:ordinal] == 1 && entry[:object] }
    @ddb = nil
    return unless first
    memory = object_memory(first[:object])
    check_range(first[:offset], 0x3C, memory.bytesize, 'ordinal-1 DDB')
    off = first[:offset]
    @ddb = {
      ordinal: 1, object: first[:object], offset: off,
      ddk_version: memory.byteslice(off + 4, 2).unpack1('v'),
      device_id: memory.byteslice(off + 6, 2).unpack1('v'),
      device_major: memory.getbyte(off + 8), device_minor: memory.getbyte(off + 9),
      flags: memory.byteslice(off + 10, 2).unpack1('v'),
      name_raw: memory.byteslice(off + 12, 8), name: memory.byteslice(off + 12, 8).delete(" \0"),
      control_proc: memory.byteslice(off + 24, 4).unpack1('V'),
      service_table: memory.byteslice(off + 48, 4).unpack1('V'),
      service_count: memory.byteslice(off + 52, 4).unpack1('V')
    }
  end

  def parse_vxd_version_resource
    offset = @header[:vxd_resource_file_offset]
    length = @header[:vxd_resource_length]
    @vxd_version_resource = nil
    if offset.zero? && length.zero?
      return
    end
    raise LEError, 'VxD version resource has only one of offset and length' if offset.zero? || length.zero?
    check_range(offset, length, @file_size, 'VxD version resource wrapper')
    raise LEError, 'VxD version resource wrapper is shorter than 12 bytes' if length < 12
    type = @data.byteslice(offset, 3)
    name = @data.byteslice(offset + 3, 3)
    flags = u16(offset + 6, offset + length, 'VxD version resource flags')
    payload_size = u32(offset + 8, offset + length, 'VxD version resource payload size')
    unless type == "\xff\x10\x00".b && name == "\xff\x01\x00".b
      raise LEError, 'VxD version resource wrapper is not numeric RT_VERSION ID 1'
    end
    raise LEError, 'VxD version resource payload length disagrees with wrapper size' unless payload_size == length - 12
    payload = @data.byteslice(offset + 12, payload_size)
    version = parse_version_info(payload)
    raise LEError, 'VxD version resource has an invalid VS_VERSION_INFO payload' unless version
    @vxd_version_resource = { file_offset: offset, wrapper_length: length,
                              type_id: 16, name_id: 1, flags: flags,
                              payload_size: payload_size, version_info: version }
  end

  def default_base_maps
    stride1 = [@objects.map { |object| object[:virtual_size] }.max.to_i + 0x10000, 0x100000].max
    stride2 = [stride1 * 2, 0x200000].max
    [
      @objects.each_index.map { |i| 0x10000000 + i * stride1 },
      @objects.each_index.map { |i| 0x50000000 + i * stride2 }
    ]
  end

  def simulate(base_maps, import_addresses = {})
    raise LEError, 'provide exactly two object base maps for rebasing simulation' unless base_maps.length == 2
    base_maps.each_with_index do |map, index|
      raise LEError, "base map #{index + 1} needs #{@objects.length} object bases" unless map.length == @objects.length
    end
    results = base_maps.map do |bases|
      @fixups.flat_map do |fixup|
        fixup[:source_offsets].map do |source_offset|
          target = fixup[:target]
          address = if target[:type] == 0 || target[:type] == 3
                      bases[target[:object] - 1] + target[:offset]
                    else
                      import_addresses[target[:name]]
                    end
          next({ source_object: fixup[:object], target_object: target[:object],
                 source_offset: fixup_offset(fixup, source_offset),
                 source: fixup[:source], target: target[:name], resolved: false }) if address.nil?
          address = (address + target[:addend]) & 0xFFFFFFFF
          source_addr = bases[fixup[:object] - 1] + fixup_offset(fixup, source_offset)
          value = case fixup[:source_type]
                  when 7 then address
                  when 8 then (address - (source_addr + 4)) & 0xFFFFFFFF
                  when 0 then address & 0xFF
                  when 5 then address & 0xFFFF
                  else nil
                  end
          { source_object: fixup[:object], target_object: target[:object],
            source_offset: fixup_offset(fixup, source_offset),
            source: fixup[:source], target: target[:name], target_address: address,
            value: value, resolved: !value.nil? }
        end
      end
    end
    { maps: base_maps, map_1: results[0], map_2: results[1] }
  end

  def fixup_offset(fixup, source_offset)
    fixup[:object_page] * @header[:page_size] + source_offset
  end

  def output(base_maps, import_addresses, require_rebase, linked_rel32_checks = [],
             cross_page_off32_checks = [])
    simulations = simulate(base_maps, import_addresses)
    linked_relative_relocations = linked_rel32_checks.map do |spec|
      object_num, source_offset, target_offset, addend = spec
      memory = object_memory(object_num)
      check_range(source_offset, 4, memory.bytesize, 'linked same-object REL32 source')
      expected = (target_offset + addend - source_offset - 4) & 0xFFFFFFFF
      actual = memory.byteslice(source_offset, 4).unpack1('V')
      unless actual == expected
        raise LEError, "linked REL32 object #{object_num} source 0x#{source_offset.to_s(16)} is 0x#{actual.to_s(16)}, expected 0x#{expected.to_s(16)}"
      end
      { object: object_num, source_offset: source_offset, target_offset: target_offset,
        addend: addend, displacement: actual }
    end
    cross_page_fixup_checks = cross_page_off32_checks.map do |object_num, source_offset|
      page_offset = source_offset % @header[:page_size]
      unless page_offset == @header[:page_size] - 3
        raise LEError, "cross-page OFF32 source 0x#{source_offset.to_s(16)} must begin three bytes before a page boundary"
      end
      matches = @fixups.select do |fixup|
        fixup[:object] == object_num && fixup[:source] == 'offset32' &&
          fixup[:width] == 4 && fixup[:source_offsets].any? do |offset|
            fixup_offset(fixup, offset) == source_offset
          end
      end
      unless matches.length == 2
        raise LEError, "cross-page OFF32 object #{object_num} source 0x#{source_offset.to_s(16)} has #{matches.length} records, expected one per page"
      end
      logical_sources = matches.map do |fixup|
        [fixup, fixup[:source_offsets].find do |offset|
          fixup_offset(fixup, offset) == source_offset
        end]
      end
      pages = logical_sources.map { |fixup, _offset| fixup[:object_page] }.sort
      unless pages == [source_offset / @header[:page_size],
                       source_offset / @header[:page_size] + 1]
        raise LEError, "cross-page OFF32 object #{object_num} source has records on pages #{pages.inspect}"
      end
      encoded_offsets = logical_sources.sort_by { |fixup, _offset| fixup[:object_page] }
                                       .map { |_fixup, offset| offset }
      unless encoded_offsets == [@header[:page_size] - 3, -3]
        raise LEError, "cross-page OFF32 object #{object_num} source offsets are #{encoded_offsets.inspect}, expected [#{@header[:page_size] - 3}, -3]"
      end
      targets = matches.map { |fixup| fixup[:target] }
      unless targets.uniq.length == 1 && targets.first[:type] == 0
        raise LEError, "cross-page OFF32 object #{object_num} source records disagree on their internal target"
      end
      { object: object_num, source_offset: source_offset,
        page_offsets: encoded_offsets, target: targets.first }
    end
    if require_rebase
      comparisons = []
      simulations[:map_1].zip(simulations[:map_2]).each do |first, second|
        next unless first[:resolved] && second[:resolved]
        comparisons << { first: first, second: second, changed: first[:value] != second[:value] }
      end
      cross_object_relative = @fixups.any? do |fixup|
        fixup[:source_type] == 8 && fixup[:target][:object] && fixup[:object] != fixup[:target][:object]
      end
      changed_cross = comparisons.any? do |pair|
        a = pair[:first]
        b = pair[:second]
        a[:source] == 'relative32' && a[:target_object] &&
          a[:source_object] != a[:target_object] && pair[:changed]
      end
      same_rows = simulations[:map_1].zip(simulations[:map_2]).select do |a, b|
        a[:resolved] && b[:resolved] && a[:source] == 'relative32' &&
          a[:target_object] == a[:source_object]
      end
      raise LEError, 'rebasing check needs at least one cross-object relative fixup' if !cross_object_relative || !changed_cross
      raise LEError, 'same-object relative fixups changed under rebasing' if same_rows.any? { |a, b| a[:value] != b[:value] }
    end
    {
      header: @header,
      objects: @objects.map { |object| object.reject { |key, _| key == :memory } },
      pages: @pages, entries: @entries, ddb: @ddb,
      imports: @imports, resources: @resources,
      vxd_version_resource: @vxd_version_resource,
      linked_relative_relocations: linked_relative_relocations,
      cross_page_fixup_checks: cross_page_fixup_checks,
      fixup_count: @fixups.length,
      fixup_record_bytes: @fixup_record_bytes,
      fixups: @fixups,
      rebasing: simulations
    }
  end

end

def integer(value)
  Integer(value, 0)
rescue ArgumentError
  raise LEError, "invalid integer #{value.inspect}"
end

def build_test_le
  # Three one-page objects: executable code, an initialized writable DDB, and
  # a zero-filled writable object. The fixups cover positive and negative
  # addends, an inter-object REL32, and a same-object REL32.
  data = "\0".b * 0x3000
  data.setbyte(0, 'M'.ord)
  data.setbyte(1, 'Z'.ord)
  le = 0x80
  data[0x3c, 4] = [le].pack('V')
  h = le
  data[h, 2] = 'LE'.b
  put16 = ->(off, val) { data[off, 2] = [val].pack('v') }
  put32 = ->(off, val) { data[off, 4] = [val].pack('V') }
  put16.call(h + 8, 2)
  put16.call(h + 10, 4)
  put32.call(h + 20, 3)       # 3 pages
  put32.call(h + 40, 0x1000)
  put32.call(h + 44, 0x1000)
  put32.call(h + 48, 16 + 35) # four page offsets plus 35 record bytes
  put32.call(h + 64, 0xC4)
  put32.call(h + 68, 3)
  put32.call(h + 72, 0x10C)
  put32.call(h + 92, 0x118)
  put32.call(h + 104, 0x122)
  put32.call(h + 108, 0x132)
  put32.call(h + 128, 0x1000)
  put16.call(h + 0xC0, 0x0489)
  put16.call(h + 0xC2, 0x0400)
  # Object table: size, base, flags, 1-based map index, map count, reserved.
  [0x1000, 0x2003, 0x2003].each_with_index do |_size, index|
    object_off = h + 0xC4 + index * 0x18
    put32.call(object_off, 0x1000)
    put32.call(object_off + 8, [0x2005, 0x2003, 0x2003][index])
    put32.call(object_off + 12, index + 1)
    put32.call(object_off + 16, 1)
  end
  # All pages are assigned in file order; page 3 is zero-fill.
  data[h + 0x10C, 12] = [0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 0, 3].pack('C*')
  # Entry table: one 32-bit entry, object 2, offset 0, then terminator.
  data[h + 0x118, 10] = [1, 3, 2, 0, 1, 0, 0, 0, 0, 0].pack('C*')
  # Fixup page offsets. The record stream is page 1 only.
  data[h + 0x122, 16] = [0, 35, 35, 35].pack('V*')
  # 1) OFF32 object 2+4 at source 4, additive +4.
  # 2) REL32 object 2+0 at source 8, additive -4.
  # 3) REL32 object 1+32 at source 12, no additive.
  records = [
    7, 0x34, 4, 0, 2, 4, 0, 0, 0, 4, 0, 0, 0,
    8, 0x34, 8, 0, 2, 0, 0, 0, 0, 0xFC, 0xFF, 0xFF, 0xFF,
    8, 0x10, 12, 0, 1, 32, 0, 0, 0
  ]
  # Use actual size for the three records (13 + 13 + 9 = 35 bytes).
  fixup_size = 16 + records.length
  put32.call(h + 48, fixup_size)
  # Relocate the records table directly after the page table.
  put32.call(h + 108, 0x132)
  data[h + 0x122, 16] = [0, records.length, records.length, records.length].pack('V*')
  data[h + 0x132, records.length] = records.pack('C*')
  # Data pages are file-relative and each contains a deterministic marker.
  data[0x1000, 0x1000] = "\x90".b * 0x1000
  data[0x2000, 0x1000] = "\x00".b * 0x1000
  ddb = "\0".b * 0x3C
  ddb[4, 2] = [0x0400].pack('v')
  ddb[6, 2] = [0x0489].pack('v')
  ddb[8, 2] = [1, 2].pack('C*')
  ddb[12, 8] = 'SAMPLE  '.b
  data[0x2000, ddb.bytesize] = ddb
  data
end

def expect_rejected(label)
  begin
    yield
  rescue LEError
    return
  end
  raise LEError, "self test expected rejection: #{label}"
end

def run_self_test
  valid = build_test_le
  image = LEImage.new(valid)
  raise LEError, 'synthetic entry ordinal 1 did not resolve to the DDB' unless image.ddb && image.entries.first[:ordinal] == 1 && image.ddb[:object] == 2
  raise LEError, 'synthetic header identity does not match the DDB' unless image.header[:vxd_device_id] == image.ddb[:device_id] && image.header[:vxd_ddk_version] == image.ddb[:ddk_version]
  raise LEError, 'synthetic BSS object is not zero-filled' unless image.objects[2][:zero_fill_bytes] == 0x1000 && image.object_memory(3).bytes.all?(&:zero?)
  maps = [[0x10000000, 0x11000000, 0x12000000], [0x50000000, 0x52000000, 0x54000000]]
  simulated = image.simulate(maps)
  off32_a = simulated[:map_1].find { |entry| entry[:source] == 'offset32' }
  off32_b = simulated[:map_2].find { |entry| entry[:source] == 'offset32' }
  raise LEError, 'synthetic OFF32 did not change with object bases' unless off32_a[:value] != off32_b[:value]
  relative = simulated[:map_1].zip(simulated[:map_2]).select { |a, _b| a[:source] == 'relative32' }
  raise LEError, 'synthetic REL32 cases missing' unless relative.length == 2
  raise LEError, 'same-object REL32 changed under rebasing' unless relative.last[0][:value] == relative.last[1][:value]
  raise LEError, 'cross-object REL32 did not change under rebasing' unless relative.first[0][:value] != relative.first[1][:value]
  raise LEError, 'positive addend was not applied' unless off32_a[:target_address] == maps[0][1] + 8
  raise LEError, 'negative addend was not applied' unless relative.first[0][:target_address] == maps[0][1] - 4
  image.output(maps, {}, true)
  expect_rejected('truncated object table') { LEImage.new(valid.byteslice(0, 0x80 + 0xC4 + 0x18)) }
  bad_page = valid.dup
  bad_page[0x80 + 104, 4] = [0x4000].pack('V')
  expect_rejected('fixup-page table outside file') { LEImage.new(bad_page) }
  bad_target = valid.dup
  bad_target[0x80 + 0x132 + 4, 1] = [4].pack('C')
  expect_rejected('out-of-range fixup object') { LEImage.new(bad_target) }
  puts 'decode-vxd-le.rb self-test: PASS (tables, malformed bounds, target index, two base maps)'
end

options = { base_maps: [], import_addresses: {}, require_rebase: false,
            linked_rel32_checks: [], cross_page_off32_checks: [], self_test: false }
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: decode-vxd-le.rb [options] image.vxd'
  opts.on('--base-map=LIST', 'Comma-separated object bases; pass twice to choose both maps') do |list|
    options[:base_maps] << list.split(',').map { |item| integer(item) }
  end
  opts.on('--import=NAME=ADDRESS', 'Resolve an import such as VMM.GetVersion=0x12345678 or VMM.#7=0x12345678') do |arg|
    name, address = arg.split('=', 2)
    raise LEError, "invalid import mapping #{arg.inspect}" unless name && address
    options[:import_addresses][name] = integer(address)
  end
  opts.on('--check-linked-rel32=OBJECT:SOURCE:TARGET[:ADDEND]', 'Check a same-object REL32 already resolved into an LE object') do |arg|
    fields = arg.split(':')
    raise LEError, "invalid linked REL32 specification #{arg.inspect}" unless (3..4).cover?(fields.length)
    options[:linked_rel32_checks] << fields.map { |field| integer(field) }.then do |values|
      values << 0 if values.length == 3
      values
    end
  end
  opts.on('--require-rebase', 'Require cross-object REL32 to change and same-object REL32 to remain stable') do
    options[:require_rebase] = true
  end
  opts.on('--check-cross-page-off32=OBJECT:SOURCE', 'Check paired OFF32 fixups for a field crossing a page boundary') do |arg|
    fields = arg.split(':')
    raise LEError, "invalid cross-page OFF32 specification #{arg.inspect}" unless fields.length == 2
    options[:cross_page_off32_checks] << fields.map { |field| integer(field) }
  end
  opts.on('--self-test', 'Run bounds and rebasing checks against a synthetic LE image') do
    options[:self_test] = true
  end
  opts.on('-h', '--help', 'Show this help') { puts opts; exit 0 }
end

begin
  parser.parse!
  if options[:self_test]
    run_self_test
    exit 0
  end
  raise LEError, 'expected exactly one image path' unless ARGV.length == 1
  data = File.binread(ARGV.fetch(0))
  image = LEImage.new(data)
  maps = options[:base_maps].empty? ? image.default_base_maps : options[:base_maps]
  result = image.output(maps, options[:import_addresses], options[:require_rebase],
                        options[:linked_rel32_checks],
                        options[:cross_page_off32_checks])
  puts JSON.pretty_generate(result)
rescue LEError, OptionParser::ParseError, Errno::ENOENT => error
  warn "decode-vxd-le.rb: #{error.message}"
  exit 1
end
