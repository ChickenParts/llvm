require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/prepare-rom-c'

class ROMCAdapterTest < Minitest::Test
  ROOT = ENV.fetch('NEXT_ROM_ROOT', '/home/blanham/projects/NeXT/references/original-source/NeXTROM')

  def test_pinned_original_sources_and_output_hashes
    Dir.mktmpdir do |directory|
      NextROMC::INPUTS.each_key do |relative|
        next if relative == 'next/spl.h'
        output = File.join(directory, relative)
        receipt = output + '.json'
        input = File.join(ROOT, relative)
        hash = Digest::SHA256.file(input).hexdigest
        report = NextROMC.prepare(rom_root: ROOT, source: input, output: output, provenance: receipt)
        assert_equal hash, Digest::SHA256.file(input).hexdigest
        assert_equal hash, report.fetch(:input_sha256)
        assert_equal Digest::SHA256.file(output).hexdigest, report.fetch(:output_sha256)
        refute_match(/\(\((?:int|short|char)\s*\*\)\s*\w+\)\+\+/, File.read(output))
      end
    end
  end

  def test_status_register_macros_preserve_reads_writes_and_barriers
    input = File.read('/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1/next/spl.h')
    result = NextROMC.adapt(input, 'next/spl.h')
    assert_equal 2, result.scan('move.w %%sr,%0').size
    assert_equal 2, result.scan('move.w %0,%%sr').size
    assert_equal 2, result.scan('"memory", "cc"').size
    refute_includes result, '"=m" (*(char *)0)'
    assert_equal 2, result.scan('unsigned short ret').size
  end

  def test_status_register_macros_generate_real_m68040_read_and_write_instructions
    mach_root = ENV.fetch('NEXT_MACH_ROOT', '/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1')
    toolchain = ENV.fetch('NEXT_TOOLCHAIN_ROOT', '/mnt/build/llvm/metachicken-llvm')
    Dir.mktmpdir do |directory|
      header = File.join(directory, 'next/spl.h')
      NextROMC.prepare(rom_root: mach_root, source: File.join(mach_root, 'next/spl.h'),
                       output: header, provenance: header + '.json')
      source = File.join(directory, 'spl-probe.c')
      object = File.join(directory, 'spl-probe.o')
      File.write(source, "#include <next/spl.h>\nunsigned short raise_ipl(void) { return spl7(); }\nunsigned short restore_ipl(unsigned short state) { return splx(state); }\n")
      log, status = Open3.capture2e(File.join(toolchain, 'bin/clang'), '--target=m68k-next-nextstep',
                                   '-mcpu=M68040', '-O1', '-ffreestanding', '-nostdinc',
                                   "-I#{directory}", "-I#{mach_root}", '-Wno-extra-tokens', '-c', source, '-o', object)
      assert status.success?, log
      disassembly, status = Open3.capture2e(File.join(toolchain, 'bin/llvm-objdump'), '-d', '--mcpu=M68040', object)
      assert status.success?, disassembly
      assert_equal 2, disassembly.scan(/move\.w\s+%sr,\s*%d[0-7]/).size, disassembly
      assert_match(/move\.w\s+#(?:9984|0x2700),\s*%sr/, disassembly)
      assert_match(/move\.w\s+%d[0-7],\s*%sr/, disassembly)
    end
  end

  def test_cast_increment_retains_typed_width_and_old_address
    assert_equal '*((short *)(d += sizeof(short), d - sizeof(short))) = *((int *)(s += sizeof(int), s - sizeof(int)));',
                 NextROMC.adapt_casts('*((short *)d)++ = *((int *)s)++;', [2, 0, 0])
    assert_equal '(sp += 7 * sizeof(short));', NextROMC.adapt_casts('((short*)sp) += 7;', [0, 0, 1])
    assert_equal '((int *)(vp += sizeof(int)));', NextROMC.adapt_casts('++((int*)vp);', [0, 1, 0])
    assert_raises(ArgumentError) { NextROMC.adapt_casts('((int*)sp)++;', [0, 0, 0]) }
  end

  def test_typed_cast_updates_copy_correct_bytes_and_advance_original_pointers
    source = <<~C
      int main(void) {
        int input[4] = {0x12345678, 2, 3, 4}, output[8] = {0};
        char *s = (char *)input, *d = (char *)output;
        *((int*)d)++ = *((int*)s)++;
        if (output[0] != input[0] || d != (char *)(output + 1) || s != (char *)(input + 1)) return 1;
        ((short*)d) += 7;
        if (d != (char *)(output + 1) + 14) return 2;
        ++((int*)s);
        return s != (char *)(input + 2);
      }
    C
    transformed = NextROMC.adapt_casts(source, [2, 1, 1])
    Dir.mktmpdir do |directory|
      path = File.join(directory, 'stride.c')
      binary = File.join(directory, 'stride')
      File.write(path, transformed)
      output, status = Open3.capture2e('cc', '-std=c99', '-O1', path, '-o', binary)
      assert status.success?, output
      _output, status = Open3.capture2e(binary)
      assert status.success?, 'cast-lvalue adaptation changed copy bytes or pointer stride'
    end
  end

  def test_modified_inputs_and_input_overlap_are_rejected
    Dir.mktmpdir do |directory|
      relative = 'dev/en.c'
      input = File.join(directory, relative)
      FileUtils.mkdir_p(File.dirname(input))
      File.write(input, File.read(File.join(ROOT, relative)) + '\nchanged')
      output = File.join(directory, 'out.c')
      assert_raises(ArgumentError) do
        NextROMC.prepare(rom_root: directory, source: input, output: output, provenance: output + '.json')
      end
      refute File.exist?(output)
      assert_raises(ArgumentError) do
        NextROMC.prepare(rom_root: ROOT, source: File.join(ROOT, relative),
                         output: File.join(ROOT, 'out.c'), provenance: output + '.json')
      end
    end
  end
end
