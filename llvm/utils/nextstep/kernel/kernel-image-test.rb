#!/usr/bin/env ruby
# Synthetic MH_PRELOAD validation tests. These exercise the maintained image
# checker without requiring a successful link of the complete RELEASE kernel.
require 'fileutils'
require 'open3'
require 'stringio'
require 'tmpdir'

require_relative 'kernel-image'

def check(condition, message)
  raise message unless condition
end

def expect_rejected(path, nm, expected)
  begin
    KernelImage.validate_image(path, nm)
  rescue ArgumentError => error
    check(error.message.include?(expected),
          "expected rejection containing #{expected.inspect}, got #{error.message.inspect}")
    return
  end
  raise "accepted invalid synthetic image; expected #{expected.inspect}"
end

def pack_words(*values)
  values.pack('N*')
end

def fixed_name(name)
  name.b.ljust(16, "\0")
end

def section(name, segment, address, size, file_offset, flags = 0)
  fixed_name(name) + fixed_name(segment) + pack_words(address, size, file_offset, 2,
    0, 0, flags, 0, 0)
end

def segment(name, address, size, file_offset, file_size, sections)
  command_size = 56 + sections.sum(&:bytesize)
  pack_words(1, command_size) + fixed_name(name) +
    pack_words(address, size, file_offset, file_size, 7, 5, sections.length, 0) +
    sections.join
end

def fixture
  base = 0x0400_0000
  text_command = segment('__TEXT', base, 4, 388, 4,
                         [section('__text', '__TEXT', base, 4, 388)])
  data_command = segment('__DATA', base + 4, 4, 392, 0,
                         [section('__bss', '__DATA', base + 4, 4, 0, 1)])
  symtab_offset = 392
  string_offset = symtab_offset + 12
  strings = "\0_start\0".b
  symtab_command = pack_words(2, 24, symtab_offset, 1, string_offset, strings.bytesize)
  thread_words = [1, 18] + Array.new(17, 0) + [base]
  thread_command = pack_words(5, 16 + (thread_words.length - 2) * 4) + pack_words(*thread_words)
  commands = [text_command, data_command, symtab_command, thread_command].join
  header = pack_words(0xfeed_face, 6, 2, 5, 4, commands.bytesize, 0)
  nlist = pack_words(1) + [0x0f, 1].pack('C*') + [0].pack('n') + pack_words(base)
  header + commands + "\x4e\x75".b + "\0\0".b + nlist + strings
end

def mutate(bytes)
  result = bytes.dup
  yield result
  result
end

def put_word(bytes, offset, value)
  bytes[offset, 4] = pack_words(value)
end

def run(arguments)
  abort 'usage: kernel-image-test.rb --nm LLVM_NM' unless arguments.length == 2 && arguments.first == '--nm'
  nm = arguments.last
  Dir.mktmpdir('next-kernel-image-test-') do |directory|
    image = File.join(directory, 'fixture.mach')
    bytes = fixture
    File.binwrite(image, bytes)
    validation = KernelImage.validate_image(image, nm)
    check(validation.fetch(:file_type) == 'MH_PRELOAD', 'valid synthetic image was not accepted')
    check(validation.fetch(:entry_address) == 0x0400_0000, 'wrong synthetic entry result')

    # LC_UNIXTHREAD starts after the two 124-byte segments and 24-byte symtab.
    thread_offset = 28 + 124 + 124 + 24
    wrong_pc = mutate(bytes) { |data| put_word(data, thread_offset + 16 + 17 * 4, 0x0400_0004) }
    File.binwrite(image, wrong_pc)
    expect_rejected(image, nm, 'LC_UNIXTHREAD PC')

    dynamic_command = mutate(bytes) { |data| put_word(data, 28 + 124 + 124, 0xc) }
    File.binwrite(image, dynamic_command)
    expect_rejected(image, nm, 'unsupported load command')

    vm_gap = mutate(bytes) do |data|
      put_word(data, 28 + 124 + 24, 0x0400_0008)
      put_word(data, 28 + 124 + 56 + 32, 0x0400_0008)
    end
    File.binwrite(image, vm_gap)
    expect_rejected(image, nm, '__DATA does not immediately follow __TEXT in memory')

    file_gap = mutate(bytes) { |data| put_word(data, 28 + 124 + 32, 396) }
    File.binwrite(image, file_gap)
    expect_rejected(image, nm, 'TEXT and __DATA file payloads are not contiguous')

    section_outside = mutate(bytes) { |data| put_word(data, 28 + 56 + 40, 400) }
    File.binwrite(image, section_outside)
    expect_rejected(image, nm, 'invalid file extent/alignment')
  end
  puts 'Synthetic MH_PRELOAD checks passed (valid image and 5 rejected mutations)'
end

def test_link_transaction
  Dir.mktmpdir('next-kernel-link-transaction-') do |root|
    release = File.join(root, 'kernel', 'RELEASE')
    FileUtils.mkdir_p(release)
    linker = File.join(root, 'fake-linker.rb')
    File.write(linker, <<~'RUBY')
      #!/usr/bin/env ruby
      mode, image = ARGV
      File.binwrite(image, mode == 'checker-failure' ? 'malformed image' : 'partial image')
      warn "synthetic linker diagnostic: #{mode}"
      exit(mode == 'link-failure' ? 9 : 0)
    RUBY
    File.chmod(0o755, linker)
    linker_alias = File.join(root, 'ld64.lld')
    File.symlink(linker, linker_alias)
    image = 'kernel/RELEASE/mach.sys'
    receipt = 'kernel/RELEASE/mach.sys.receipt.json'
    image_path = File.join(root, image)
    receipt_path = File.join(root, receipt)

    File.write(image_path, 'stale image')
    File.write(receipt_path, 'stale receipt')
    linker_checker_ran = false
    diagnostics = StringIO.new
    begin
      KernelImage.run_link_transaction(
        build_root: root, image: image, receipt: receipt, linker: linker_alias,
        link_arguments: ['link-failure', image], diagnostics: diagnostics) do
        linker_checker_ran = true
      end
      raise 'accepted nonzero fake linker status'
    rescue ArgumentError => error
      check(error.message.include?('linker failed'), 'wrong fake linker failure')
    end
    check(diagnostics.string.include?('synthetic linker diagnostic: link-failure'),
          'fake linker diagnostic was not streamed')
    check(diagnostics.string.include?("Running #{linker_alias} "),
          'linker alias was not preserved in the executed command')
    check(!linker_checker_ran, 'checker ran after the fake linker failed')
    check(!File.exist?(image_path) && !File.exist?(receipt_path),
          'linker failure left an image or receipt behind')

    File.write(image_path, 'stale image')
    File.write(receipt_path, 'stale receipt')
    diagnostics = StringIO.new
    begin
      KernelImage.run_link_transaction(
        build_root: root, image: image, receipt: receipt, linker: linker_alias,
        link_arguments: ['checker-failure', image], diagnostics: diagnostics) do
        File.write(receipt_path, 'partial receipt')
        raise ArgumentError, 'synthetic checker failure'
      end
      raise 'accepted fake checker failure'
    rescue ArgumentError => error
      check(error.message == 'synthetic checker failure', 'wrong fake checker failure')
    end
    check(diagnostics.string.include?('synthetic linker diagnostic: checker-failure'),
          'successful fake linker diagnostic was not streamed')
    check(!File.exist?(image_path) && !File.exist?(receipt_path),
          'checker failure left an image or receipt behind')

    KernelImage.run_link_transaction(
      build_root: root, image: image, receipt: receipt, linker: linker_alias,
      link_arguments: ['success', image], diagnostics: StringIO.new) do
      File.write(receipt_path, 'validated receipt')
    end
    check(File.file?(image_path) && File.read(receipt_path) == 'validated receipt',
          'successful transaction did not preserve validated outputs')
  end
  puts 'Transactional link cleanup passed (linker failure, checker failure, success)'
end

run(ARGV)
test_link_transaction
