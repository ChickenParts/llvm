#!/usr/bin/env ruby
# Validate and receipt the original RELEASE kernel's linked NeXT MH_PRELOAD.
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

module KernelImage
  module_function

  def require_image(condition, message)
    raise ArgumentError, message unless condition
  end

  def words(bytes, offset, count)
    part = bytes.byteslice(offset, count * 4)
    require_image(part && part.bytesize == count * 4, 'truncated Mach-O record')
    part.unpack('N*')
  end

  def fixed_name(bytes, offset)
    bytes.byteslice(offset, 16).split("\0", 2).first
  end

  def parse_macho(bytes)
    require_image(bytes.bytesize >= 28, 'truncated Mach-O header')
    magic, cpu, subtype, file_type, command_count, command_bytes, flags = words(bytes, 0, 7)
    require_image(magic == 0xfeedface && cpu == 6 && subtype == 2,
                  'expected big-endian 32-bit M68040 Mach-O')
    require_image(file_type == 5, 'expected MH_PRELOAD')
    require_image((flags & 4).zero?, 'dyld-linked preload is unsupported')
    commands_end = 28 + command_bytes
    require_image(commands_end <= bytes.bytesize && command_count.positive? &&
                  command_count <= command_bytes / 8,
                  'invalid load command extent/count')

    offset = 28
    commands = []
    segments = []
    command_count.times do
      require_image(offset + 8 <= commands_end, 'truncated load command')
      command, length = words(bytes, offset, 2)
      require_image(length >= 8 && (length % 4).zero? && offset + length <= commands_end,
                    'invalid load command size')
      require_image([1, 2, 5].include?(command),
                    "unsupported load command 0x#{command.to_s(16)}")
      record = {command: command, offset: offset, size: length}
      if command == 1 # LC_SEGMENT
        require_image(length >= 56, 'truncated segment command')
        vmaddr, vmsize, fileoff, filesize, _maxprot, _initprot, section_count =
          words(bytes, offset + 24, 7)
        require_image(length == 56 + 68 * section_count,
                      'invalid segment section count')
        require_image(filesize <= vmsize && fileoff + filesize <= bytes.bytesize &&
                      vmaddr + vmsize <= 0x1_0000_0000,
                      'invalid segment extent')
        name = fixed_name(bytes, offset + 8)
        segment = {name: name, address: vmaddr, size: vmsize,
                   file_offset: fileoff, file_size: filesize, sections: []}
        section_count.times do |index|
          section_offset = offset + 56 + index * 68
          section_name = fixed_name(bytes, section_offset)
          section_segment = fixed_name(bytes, section_offset + 16)
          address, size, file_offset, alignment = words(bytes, section_offset + 32, 4)
          section_flags = words(bytes, section_offset + 56, 1).first
          section_type = section_flags & 0xff
          require_image(section_segment == name,
                        "section #{section_name} names segment #{section_segment}, expected #{name}")
          require_image(alignment <= 31 && address + size <= 0x1_0000_0000,
                        "invalid extent/alignment for #{name},#{section_name}")
          alignment_bytes = 1 << alignment
          require_image((address % alignment_bytes).zero?,
                        "section #{name},#{section_name} violates its address alignment")
          if size.positive? && ![1, 12, 18].include?(section_type)
            require_image(file_offset + size <= bytes.bytesize &&
                          file_offset >= fileoff && file_offset + size <= fileoff + filesize &&
                          (file_offset % alignment_bytes).zero?,
                          "section #{name},#{section_name} has an invalid file extent/alignment")
          end
          if size.positive?
            require_image(address >= vmaddr && address + size <= vmaddr + vmsize,
                          "section #{name},#{section_name} lies outside its segment")
          end
          segment[:sections] << {name: section_name, address: address, size: size,
                                 file_offset: file_offset, alignment: alignment}
        end
        segments << segment
        record[:segment] = name
      elsif command == 5 # LC_UNIXTHREAD
        require_image(length >= 16, 'truncated LC_UNIXTHREAD')
        flavor, state_words = words(bytes, offset + 8, 2)
        require_image(flavor == 1 && state_words == 18 && length == 16 + state_words * 4,
                      'expected NeXT M68k register thread state')
        record[:thread_pc] = words(bytes, offset + length - 4, 1).first
      end
      commands << record
      offset += length
    end
    require_image(offset == commands_end, 'load command size/count mismatch')
    thread_commands = commands.select { |command| command[:command] == 5 }
    require_image(thread_commands.length == 1, 'expected exactly one LC_UNIXTHREAD command')
    {cpu: cpu, subtype: subtype, file_type: file_type, flags: flags,
     commands: commands, segments: segments, commands_end: commands_end,
     thread_pc: thread_commands.first.fetch(:thread_pc)}
  end

  def nm_output(nm, option, image)
    stdout, stderr, status = Open3.capture3(nm, option, '--format=posix', image)
    require_image(status.success?, "llvm-nm #{option} failed: #{stderr.strip}")
    stdout
  end

  def entry_address(output)
    matches = output.lines.map(&:split).select { |fields| fields.first == '_start' }
    require_image(matches.length == 1 && matches.first[1] == 'T' &&
                  matches.first[2]&.match?(/\A[0-9a-fA-F]+\z/),
                  '_start must be one defined text symbol')
    Integer(matches.first[2], 16)
  end

  def validate_image(path, nm)
    bytes = File.binread(path)
    macho = parse_macho(bytes)
    segments = macho.fetch(:segments)
    require_image(segments.length >= 2 && segments.first(2).map { |segment| segment[:name] } ==
                  %w[__TEXT __DATA],
                  'MH_PRELOAD must place __TEXT and __DATA first')
    text, data = segments.first(2)
    require_image(text[:address] == 0x0400_0000,
                  '__TEXT must start at 0x04000000')
    [text, data].each do |segment|
      require_image((segment[:address] % 4).zero? &&
                    (segment[:file_offset] % 4).zero?,
                    "#{segment[:name]} violates the requested 4-byte segment alignment")
    end
    require_image(text[:file_size].positive? &&
                  text[:file_offset] >= macho.fetch(:commands_end),
                  '__TEXT has no valid payload after the load commands')
    require_image(text[:size] == text[:file_size],
                  '__TEXT VM and file payloads are not the same size')
    require_image(data[:address] == text[:address] + text[:size],
                  '__DATA does not immediately follow __TEXT in memory')
    require_image(data[:file_offset] == text[:file_offset] + text[:file_size],
                  '__TEXT and __DATA file payloads are not contiguous')
    text_section = text.fetch(:sections).find { |section| section[:name] == '__text' }
    require_image(text_section && text_section[:size].positive?,
                  '__TEXT has no nonempty __text section')

    defined = nm_output(nm, '--defined-only', path)
    entry = entry_address(defined)
    require_image(entry == text[:address],
                  "_start resolves to 0x#{entry.to_s(16)}, expected __TEXT start 0x#{text[:address].to_s(16)}")
    thread_pc = macho.fetch(:thread_pc)
    require_image(thread_pc == entry,
                  "LC_UNIXTHREAD PC 0x#{thread_pc.to_s(16)} does not match _start at 0x#{entry.to_s(16)}")
    undefined = nm_output(nm, '--undefined-only', path)
    require_image(undefined.strip.empty?,
                  "final MH_PRELOAD has unresolved symbols:\n#{undefined.lines.first(40).join.rstrip}")

    {format: 'Mach-O 32-bit big-endian M68040', file_type: 'MH_PRELOAD',
     text_address: text[:address], segment_alignment: 4, entry_symbol: '_start',
     entry_address: entry, thread_pc: thread_pc, undefined_symbols: [],
     load_command_count: macho.fetch(:commands).length,
     load_command_bytes: macho.fetch(:commands_end) - 28,
     segments: segments.map do |segment|
       {name: segment[:name], address: segment[:address], size: segment[:size],
        file_offset: segment[:file_offset], file_size: segment[:file_size],
        sections: segment[:sections]}
     end}
  end

  def file_record(path, root)
    full_path = File.expand_path(path, root)
    require_image(File.file?(full_path), "required link input is missing: #{full_path}")
    real_path = File.realpath(full_path)
    require_image(full_path == real_path && real_path.start_with?(root + File::SEPARATOR),
                  "link input must be a regular build-owned file: #{full_path}")
    {path: Pathname.new(full_path).relative_path_from(Pathname.new(root)).to_s,
     sha256: Digest::SHA256.file(full_path).hexdigest,
     size_bytes: File.size(full_path)}
  end

  def owned_output_paths(root, image, receipt)
    outputs = [image, receipt].map do |path|
      full_path = File.expand_path(path, root)
      require_image(full_path.start_with?(root + File::SEPARATOR),
                    "link output must be inside the consumer build tree: #{full_path}")
      parent = File.dirname(full_path)
      require_image(File.directory?(parent), "link output directory is missing: #{parent}")
      parent_real = File.realpath(parent)
      require_image(parent_real == parent && parent_real.start_with?(root + File::SEPARATOR),
                    "link output directory must be build-owned: #{parent}")
      require_image(!File.directory?(full_path),
                    "refusing to replace a directory with a link output: #{full_path}")
      full_path
    end
    require_image(outputs.uniq.length == 2, 'image and receipt outputs must be different files')
    outputs
  end

  def remove_owned_outputs(paths)
    paths.each do |path|
      next unless File.exist?(path) || File.symlink?(path)

      unless File.symlink?(path)
        require_image(File.file?(path), "refusing to remove a non-file link output: #{path}")
      end
      File.unlink(path)
    end
  end

  def run_linker(linker, arguments, root, diagnostics)
    linker_path = File.expand_path(linker, Dir.pwd)
    require_image(File.file?(linker_path) && File.executable?(linker_path),
                  "linker is not executable: #{linker_path}")
    File.realpath(linker_path)
    command = [linker_path, *arguments]
    diagnostics.puts("Running #{Shellwords.join(command)}")
    diagnostics.flush if diagnostics.respond_to?(:flush)
    status = Open3.popen2e(linker_path, *arguments, chdir: root) do |stdin, output, waiter|
      stdin.close
      begin
        loop do
          diagnostics.write(output.readpartial(8192))
          diagnostics.flush if diagnostics.respond_to?(:flush)
        end
      rescue EOFError
        # The linker completed and closed its merged diagnostic stream.
      end
      waiter.value
    end
    require_image(status.success?, "linker failed with exit status #{status.exitstatus || status.termsig}")
  end

  def run_link_transaction(build_root:, image:, receipt:, linker:, link_arguments:,
                            diagnostics: $stdout)
    root = File.realpath(build_root)
    outputs = owned_output_paths(root, image, receipt)
    remove_owned_outputs(outputs)
    validated = false
    begin
      run_linker(linker, link_arguments, root, diagnostics)
      yield
      validated = true
    ensure
      remove_owned_outputs(outputs) unless validated
    end
  end

  def validate_and_receipt(options)
    root = File.realpath(options.fetch(:build_root))
    revision = options.fetch(:revision)
    require_image(revision.match?(/\A[0-9a-f]{40}\z/),
                  'receipt requires a full 40-character lowercase Git revision')
    image_path = File.expand_path(options.fetch(:image), root)
    image_real = File.realpath(image_path)
    require_image(image_path == image_real && image_real.start_with?(root + File::SEPARATOR),
                  'linked image must be a regular file in the consumer build tree')

    manifest = JSON.parse(File.read(options.fetch(:manifest)))
    object_order = manifest.fetch('object_order')
    require_image(object_order.length == 254 && object_order.last == '../fpsp/fpsp.o',
                  'RELEASE OBJS must contain the 253 original inputs plus final FPSP object')
    expected_objects = ['assym/locore.o'] + object_order.map do |object|
      if object == '../fpsp/fpsp.o'
        'fpsp/fpsp.o'
      else
        require_image(File.basename(object) == object, "unexpected nonlocal RELEASE object: #{object}")
        "kernel/#{object}"
      end
    end + ['kernel/ioconf.o', 'kernel/RELEASE/vers.o', 'kernel/RELEASE/mach.swap']
    actual_objects = options.fetch(:objects)
    require_image(actual_objects == expected_objects,
                  'final link object paths/order differ from the original RELEASE recipe')

    version_source = File.read(File.join(root, 'kernel/RELEASE/vers.c'))
    require_image(version_source.include?("+#{revision[0, 12]}\\n"),
                  'generated version source does not carry the configured Git suffix')
    original_swap = File.join(root, 'kernel/swapgeneric.o')
    mach_swap = File.join(root, 'kernel/RELEASE/mach.swap')
    require_image(Digest::SHA256.file(original_swap).hexdigest == Digest::SHA256.file(mach_swap).hexdigest,
                  'mach.swap is not an exact copy of swapgeneric.o')

    validation = validate_image(image_path, options.fetch(:nm))
    identity_records = options.fetch(:identities).to_h do |label, path|
      require_image(label.match?(/\A[a-z0-9][a-z0-9_-]*\z/), "invalid identity label: #{label}")
      require_image(File.file?(path), "identity input is missing: #{path}")
      [label, {path: File.realpath(path), sha256: Digest::SHA256.file(path).hexdigest}]
    end
    require_image(identity_records.length == options.fetch(:identities).length,
                  'duplicate identity label')
    object_records = actual_objects.map do |object|
      record = file_record(object, root)
      record.merge(role: object == 'kernel/RELEASE/mach.swap' ? 'swap-module' : 'link-object')
    end
    linker_path = File.expand_path(options.fetch(:linker), root)
    require_image(File.file?(linker_path), "linker is missing: #{linker_path}")
    File.realpath(linker_path)
    receipt = {
      format: 'NeXT mk-108.1 RELEASE kernel MH_PRELOAD receipt v1',
      status: 'static-image-validated; guest boot not tested',
      git_revision: revision,
      link: {
        architecture: 'm68k', file_type: 'MH_PRELOAD', entry: '_start',
        text_address: 0x0400_0000, segment_alignment: 4,
        arguments: ['-arch', 'm68k', '-static', '-preload', '-e', '_start',
                    '-segaddr', '__TEXT', '0x04000000', '-segalign', '4'],
        libraries: [], linker: {path: linker_path,
                                sha256: Digest::SHA256.file(linker_path).hexdigest},
        object_order: object_records
      },
      identities: identity_records,
      image: {path: image_real, sha256: Digest::SHA256.file(image_real).hexdigest,
              size_bytes: File.size(image_real), validation: validation}
    }
    File.write(options.fetch(:receipt), JSON.pretty_generate(receipt) + "\n")
    puts "Validated #{image_real}: MH_PRELOAD M68040, _start=0x#{validation.fetch(:entry_address).to_s(16)}, 0 unresolved symbols"
    puts "Receipt: #{options.fetch(:receipt)}"
  end

  def run(arguments)
    options = {identities: [], objects: [], link_arguments: []}
    OptionParser.new do |parser|
      parser.banner = 'kernel-image.rb --link --build-root DIR --image PATH --receipt PATH --manifest PATH --linker PATH --nm PATH --revision HASH --identity LABEL=PATH --object PATH --linker-arg ARG'
      parser.on('--link', 'run the linker and validate/publish the image receipt transactionally') do
        options[:link] = true
      end
      parser.on('--build-root DIR') { |value| options[:build_root] = value }
      parser.on('--image PATH') { |value| options[:image] = value }
      parser.on('--receipt PATH') { |value| options[:receipt] = value }
      parser.on('--manifest PATH') { |value| options[:manifest] = value }
      parser.on('--linker PATH') { |value| options[:linker] = value }
      parser.on('--nm PATH') { |value| options[:nm] = value }
      parser.on('--revision HASH') { |value| options[:revision] = value }
      parser.on('--identity VALUE') do |value|
        label, path = value.split('=', 2)
        require_image(label && path, "identity must use LABEL=PATH syntax: #{value}")
        options[:identities] << [label, path]
      end
      parser.on('--object PATH') { |value| options[:objects] << value }
      parser.on('--linker-arg ARG') { |value| options[:link_arguments] << value }
    end.parse!(arguments)
    require_image(arguments.empty? &&
                  %i[build_root image receipt manifest linker nm revision].all? { |key| options[key] },
                  'required kernel image receipt arguments are missing')
    require_image(options[:link], 'image receipt generation requires transactional --link mode')
    require_image(!options[:link_arguments].empty?, 'transactional link requires linker arguments')
    run_link_transaction(build_root: options.fetch(:build_root),
      image: options.fetch(:image), receipt: options.fetch(:receipt),
      linker: options.fetch(:linker), link_arguments: options.fetch(:link_arguments)) do
      validate_and_receipt(options)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    KernelImage.run(ARGV)
  rescue ArgumentError, Errno::ENOENT, Errno::EACCES, JSON::ParserError => error
    warn "kernel image operation failed: #{error.message}"
    exit 1
  end
end
