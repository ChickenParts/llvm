require 'minitest/autorun'
require 'open3'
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

  def test_pot_dma_csr_header_is_pinned_and_stages_volatile_longword_pointers
    Dir.mktmpdir do |directory|
      source = File.join(ROOT, 'pot/POT.h')
      output = File.join(directory, 'generated/pot/POT.h')
      receipt = output + '.json'
      original = File.binread(source)
      expected = original.gsub(/^([ \t]*)u_int([ \t]+\*dmacsr;)/, '\\1volatile u_int\\2')

      assert_equal 2, original.scan(/^[ \t]*u_int[ \t]+\*dmacsr;/).size
      report = NextROMC.prepare(rom_root: ROOT, source: source, output: output,
                                provenance: receipt)
      adapted = File.binread(output)

      assert_equal expected, adapted
      assert_equal 2, adapted.scan(/^[ \t]*volatile u_int[ \t]+\*dmacsr;/).size
      assert_equal Digest::SHA256.hexdigest(original), report.fetch(:input_sha256)
      assert_equal Digest::SHA256.hexdigest(adapted), report.fetch(:output_sha256)
      assert_equal 2, report.fetch(:volatile_dma_csr_pointer_declarations)
      assert_equal original, File.binread(source), 'the archived POT.h must stay unchanged'
    end
  end

  def test_pot_rtc_self_test_selects_chip_specific_seconds_register
    source = File.binread(File.join(ROOT, 'pot/POT.c'))
    assert_equal '6c9f7662e77483822f2271e173ce1ecf108996f48835221d4b0ea6a8cdf7b3aa',
                 NextROMC::INPUTS.fetch('pot/POT.c').first
    adapted = NextROMC.adapt(source, 'pot/POT.c')
    original_function = source.match(/^static long RTCTest\(\)\s*\{.*?^\}/m)&.[](0)
    adapted_function = adapted.match(/^static long RTCTest\(\)\s*\{.*?^\}/m)&.[](0)
    refute_nil original_function
    refute_nil adapted_function

    assert_match(/seconds = rtc_read\(RTC_SEC\);/, original_function)
    assert_match(/while \(seconds == rtc_read\(RTC_SEC\)\)/, original_function)
    assert_match(/seconds_register = \(rtc_read\(RTC_STATUS\) & RTC_NEW_CLOCK\) \? RTC_CNTR3 : RTC_SEC;/,
                 adapted_function)
    assert_match(/seconds = rtc_read\(seconds_register\);/, adapted_function)
    assert_match(/while \(seconds == rtc_read\(seconds_register\)\)/, adapted_function)
    assert_match(/delay\(1000\)/, adapted_function)
    assert_match(/cnt > 1100/, adapted_function)

    Dir.mktmpdir do |directory|
      output_path = File.join(directory, 'generated/pot/POT.c')
      report = NextROMC.prepare(rom_root: ROOT, source: File.join(ROOT, 'pot/POT.c'),
                                output: output_path, provenance: output_path + '.json')
      receipt = JSON.parse(File.read(output_path + '.json'))
      assert_equal Digest::SHA256.hexdigest(source), report.fetch(:input_sha256)
      assert_equal Digest::SHA256.file(output_path).hexdigest, report.fetch(:output_sha256)
      assert_equal({
        'status_register' => 'RTC_STATUS', 'status_mask' => 'RTC_NEW_CLOCK',
        'old_chip_register' => 'RTC_SEC', 'old_chip_address' => 0x20,
        'new_chip_register' => 'RTC_CNTR3', 'new_chip_address' => 0x23
      }, receipt.fetch('rtc_test_tick_register_selection'))
      assert_equal source, File.binread(File.join(ROOT, 'pot/POT.c')),
                   'the archived POT.c must stay unchanged'
    end

    harness = <<~C
      #include <assert.h>
      typedef unsigned char u_char;
      enum { RTC_SEC = 0x20, RTC_CNTR3 = 0x23, RTC_STATUS = 0x30,
             RTC_NEW_CLOCK = 0x80 };
      static int new_clock;
      static unsigned int counter;
      static unsigned char old_seconds;
      static unsigned int status_reads, old_seconds_reads, new_seconds_reads;
      static unsigned int delay_calls;
      static void rtc_init(void) {}
      static int rtc_read(unsigned char address) {
        if (address == RTC_STATUS) {
          ++status_reads;
          return new_clock ? RTC_NEW_CLOCK : 0;
        }
        if (address == RTC_SEC) {
          ++old_seconds_reads;
          return new_clock ? (counter >> 24) : old_seconds;
        }
        if (address == RTC_CNTR3) {
          ++new_seconds_reads;
          return counter & 0xff;
        }
        assert(0 && "unexpected RTC register");
        return 0;
      }
      static void delay(int microseconds) {
        assert(microseconds == 1000);
        ++delay_calls;
        ++old_seconds;
        ++counter;
      }

      #{original_function.sub('RTCTest', 'OriginalRTCTest')}
      #{adapted_function.sub('RTCTest', 'AdaptedRTCTest')}

      static void reset(int use_new_clock) {
        new_clock = use_new_clock;
        counter = 0x6a123455;
        old_seconds = 40;
        status_reads = old_seconds_reads = new_seconds_reads = delay_calls = 0;
      }

      int main(void) {
        reset(1);
        assert(OriginalRTCTest() == 1);
        assert(status_reads == 0);
        assert(old_seconds_reads == 1102);
        assert(new_seconds_reads == 0);
        assert(delay_calls == 1101);

        reset(0);
        assert(AdaptedRTCTest() == 0);
        assert(status_reads == 1);
        assert(old_seconds_reads == 3);
        assert(new_seconds_reads == 0);
        assert(delay_calls == 1);

        reset(1);
        assert(AdaptedRTCTest() == 0);
        assert(status_reads == 1);
        assert(old_seconds_reads == 0);
        assert(new_seconds_reads == 3);
        assert(delay_calls == 1);
        return 0;
      }
    C
    Dir.mktmpdir do |directory|
      path = File.join(directory, 'rtc-test.c')
      binary = File.join(directory, 'rtc-test')
      File.write(path, harness)
      output, status = Open3.capture2e('cc', '-std=gnu89', '-O1', '-Wall', '-Wextra',
                                       '-Werror', path, '-o', binary)
      assert status.success?, output
      output, status = Open3.capture2e(binary)
      assert status.success?, output
    end
  end

  def test_changed_rtc_self_test_is_rejected_by_the_pinned_source_guard
    Dir.mktmpdir do |directory|
      root = File.join(directory, 'original')
      output = File.join(directory, 'generated/pot/POT.c')
      source = File.join(root, 'pot/POT.c')
      FileUtils.mkdir_p(File.dirname(source))
      original = File.binread(File.join(ROOT, 'pot/POT.c'))
      File.binwrite(source, original.sub('rtc_read(RTC_SEC)', 'rtc_read(RTC_CNTR3)'))

      error = assert_raises(ArgumentError) do
        NextROMC.prepare(rom_root: root, source: source, output: output,
                         provenance: output + '.json')
      end
      assert_match(/SHA-256 mismatch/, error.message)
      refute File.exist?(output)
      refute File.exist?(output + '.json')
    end
  end

  def test_modified_pot_dma_csr_header_is_rejected_before_staging
    Dir.mktmpdir do |directory|
      root = File.join(directory, 'original')
      output = File.join(directory, 'generated/pot/POT.h')
      source = File.join(root, 'pot/POT.h')
      FileUtils.mkdir_p(File.dirname(source))
      File.binwrite(source, File.binread(File.join(ROOT, 'pot/POT.h')) + "\n/* changed */\n")

      error = assert_raises(ArgumentError) do
        NextROMC.prepare(rom_root: root, source: source, output: output,
                         provenance: output + '.json')
      end
      assert_match(/SHA-256 mismatch/, error.message)
      refute File.exist?(output)
      refute File.exist?(output + '.json')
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

  def test_scsi_fifo_accesses_remain_distinct_at_o0_and_o1
    mach_root = ENV.fetch('NEXT_MACH_ROOT', '/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1')
    sysroot = ENV.fetch('NEXT_SYSROOT', '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31')
    clang = ENV.fetch('NEXT_CLANG', '/mnt/build/llvm/metachicken-llvm/bin/clang')
    llvm_objdump = File.join(ENV.fetch('NEXT_TOOLCHAIN_ROOT', '/mnt/build/llvm/metachicken-llvm'), 'bin/llvm-objdump')

    Dir.mktmpdir do |directory|
      adapted_source = File.join(directory, 'sc.c')
      source = File.join(ROOT, 'dev/sc.c')
      input_hash = Digest::SHA256.file(source).hexdigest
      report = NextROMC.prepare(rom_root: ROOT, source: source,
                                output: adapted_source,
                                provenance: adapted_source + '.json')
      staged = File.read(adapted_source)
      assert_equal input_hash, report.fetch(:input_sha256)
      assert_equal input_hash, Digest::SHA256.file(source).hexdigest
      assert_equal 7, staged.scan(/volatile struct scsi_5390_regs \*s5rp/).size
      refute_match(/(?<!volatile )struct scsi_5390_regs \*s5rp/, staged)
      assert_equal 7, report.fetch(:source_adaptations).fetch(0).fetch(:declarations)
      original = File.binread(source)
      assert_equal 7, original.scan('struct scsi_5390_regs *s5rp').length
      expected = original.gsub('struct scsi_5390_regs *s5rp',
                               'volatile struct scsi_5390_regs *s5rp')
      assert_equal expected, staged, 'staging may only qualify the pinned MMIO pointer declarations'

      %w[-O0 -O1].each do |optimization|
        object = File.join(directory, "sc-#{optimization.delete_prefix('-')}.o")
        compile_output, compile_status = Open3.capture2e(
          clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040',
          '-std=gnu89', optimization, '-g', '-ffreestanding', '-fcommon', '-fwritable-strings',
          '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables',
          '-fno-asynchronous-unwind-tables', '-msoft-float', '-Wno-extra-tokens',
          '-Wno-error=return-mismatch', '-Wno-error=int-conversion',
          '-Wno-error=incompatible-pointer-types',
          '-Wno-error=incompatible-function-pointer-types',
          '-DGENERIC', '-DMC68040', '-DMAJOR=2', '-DMINOR=0', '-DSEQ=57',
          '-DMEGABIT', '-DNETBOOT', '-DSCSIBOOT', '-DODBOOT', '-DFDBOOT',
          '-DSUN_NFS', '-DMONITOR', "-iquote#{File.dirname(source)}",
          "-I#{ROOT}", "-I#{mach_root}", '-c', adapted_source, '-o', object
        )
        assert compile_status.success?, "#{optimization} sc.c compile failed: #{compile_output}"

        disassembly, disassembly_status = Open3.capture2e(
          llvm_objdump, '-d', '-S', '--triple=m68k-next-nextstep', '--mcpu=M68040', object
        )
        assert disassembly_status.success?, "#{optimization} sc.c disassembly failed: #{disassembly}"
        status_offset = disassembly.index(/;\s*sdp->sd_status = s5rp->s5r_fifo;/)
        assert status_offset, "#{optimization} object lost the status source line: #{disassembly}"
        completion_end = disassembly.index(/^;\s*break;/, status_offset)
        assert completion_end, "#{optimization} object lost the completion branch boundary"
        completion = disassembly[status_offset...completion_end]
        fifo_reads = completion.scan(
          /\bmove\.b\s+(?:\$2114002|\((?:0x)?2,%a[0-7]\)),\s*(?:%d[0-7]\b|\([^\)\n]+\))/
        )
        assert_equal 2, fifo_reads.length,
                     "#{optimization} completion must read status and message separately:\n#{completion}"
      end
    end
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

  def test_original_pot_interrupt_setup_emits_handlers_and_callees_at_o1
    mach_root = ENV.fetch('NEXT_MACH_ROOT', '/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1')
    clang = ENV.fetch('NEXT_CLANG', '/mnt/build/llvm/metachicken-llvm/bin/clang')
    sysroot = ENV.fetch('NEXT_SYSROOT', '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31')
    llvm_nm = File.join(ENV.fetch('NEXT_TOOLCHAIN_ROOT', '/mnt/build/llvm/metachicken-llvm'), 'bin/llvm-nm')
    llvm_objdump = File.join(ENV.fetch('NEXT_TOOLCHAIN_ROOT', '/mnt/build/llvm/metachicken-llvm'), 'bin/llvm-objdump')

    Dir.mktmpdir do |directory|
      adapted_source = File.join(directory, 'POT.c')
      generated_header_root = File.join(directory, 'generated')
      adapted_header = File.join(generated_header_root, 'pot/POT.h')
      object = File.join(directory, 'POT.o')
      NextROMC.prepare(rom_root: ROOT, source: File.join(ROOT, 'pot/POT.c'),
                       output: adapted_source, provenance: adapted_source + '.json')
      NextROMC.prepare(rom_root: ROOT, source: File.join(ROOT, 'pot/POT.h'),
                       output: adapted_header, provenance: adapted_header + '.json')

      compile_output, compile_status = Open3.capture2e(
        clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040',
        '-std=gnu89', '-O1', '-ffreestanding',
        '-fcommon', '-fwritable-strings', '-fno-inline', '-fno-builtin', '-fno-stack-protector',
        '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
        '-msoft-float', '-Wno-extra-tokens', '-DGENERIC', '-DMC68040', '-DMAJOR=2',
        '-DMINOR=0', '-DSEQ=57', '-DMEGABIT', '-DNETBOOT', '-DSCSIBOOT', '-DODBOOT',
        '-DFDBOOT', '-DSUN_NFS', '-DMONITOR', "-I#{generated_header_root}", "-I#{ROOT}", "-I#{mach_root}",
        '-c', adapted_source, '-o', object
      )
      assert compile_status.success?, compile_output

      symbols, nm_status = Open3.capture2e(llvm_nm, object)
      assert nm_status.success?, symbols
      disassembly, disassembly_status = Open3.capture2e(
        llvm_objdump, '-d', '--triple=m68k-next-nextstep', '--mcpu=M68040', object
      )
      assert disassembly_status.success?, disassembly

      scctest = disassembly.match(
        /^[0-9a-f]+ <_SCCTest>:\n(?<body>.*?)(?=^[0-9a-f]+ <|\z)/m
      )
      assert scctest, 'missing the original SCC DMA test in the O1 object'
      instructions = scctest[:body].lines.filter_map do |line|
        line.split("\t", 2).last&.strip if line.match?(/^\s*[0-9a-f]+:/)
      end
      csr_poll = instructions.each_index.find do |index|
        load = instructions[index].match(
          /\Amove\.l\s+\([^)]*%a[0-7][^)]*\),\s*(%d[0-7])\z/
        )
        next false unless load

        instructions[index + 1]&.match?(
          /\Aand\.l\s+#(?:16777216|0x01000000),\s*#{Regexp.escape(load[1])}\z/
        )
      end
      assert csr_poll,
             'the SCC CSR poll must longword-read its address register and mask ENABLE bit 24 in that value'

      rtc_test = disassembly.match(
        /^[0-9a-f]+ <_RTCTest>:\n(?<body>.*?)(?=^[0-9a-f]+ <|\z)/m
      )
      assert rtc_test, 'missing the original RTC self-test in the O1 object'
      assert_match(/move\.l\s+#(?:48|0x30),\s*\(%sp\)/, rtc_test[:body],
                   'the ROM must read RTC_STATUS before choosing the tick register')
      assert_match(/and\.l\s+#(?:128|0x80),\s*%d[0-7]/, rtc_test[:body],
                   'the ROM must test RTC_NEW_CLOCK')
      assert_match(/moveq\s+#(?:35|0x23),\s*%d[0-7]/, rtc_test[:body],
                   'the new RTC path must pass RTC_CNTR3 to rtc_read')
      assert_match(/moveq\s+#(?:32|0x20),\s*%d[0-7]/, rtc_test[:body],
                   'the old RTC path must pass RTC_SEC to rtc_read')

      {
        '_SCSIIntrHandler' => '_SCSIIntr',
        '_SCCIntrHandler' => '_SCCIntr',
        '_SystemTimerIntrHandler' => '_SystemTimerIntr',
        '_SoundOutIntrHandler' => '_SoundOutIntr',
        '_SoundOutOverRunIntrHandler' => '_SoundOutOverRunIntr'
      }.each do |symbol, callee|
        assert_match(/\bT #{Regexp.escape(symbol)}\b/, symbols)
        assert_match(/[tT] #{Regexp.escape(callee)}\b/, symbols,
                     "missing retained original handler body #{callee}")
      end

      {
        '_SCCIntrHandler' => '_SCCIntr',
        '_SystemTimerIntrHandler' => '_SystemTimerIntr',
        '_SoundOutIntrHandler' => '_SoundOutIntr'
      }.each do |symbol, callee|
        entry = disassembly.match(
          /^[0-9a-f]+ <#{Regexp.escape(symbol)}>:\n(?<body>.*?)(?=^[0-9a-f]+ <|\z)/m
        )
        assert entry, "missing disassembly entry for #{symbol}"
        instructions = entry[:body].lines.filter_map do |line|
          line.split("\t", 2).last&.strip if line.match?(/^\s*[0-9a-f]+:/)
        end
        assert_match(/\Amovem\.l\s+%d1-%d7\/%a0-%a6,\s*-\(%sp\)\z/, instructions.fetch(0))
        assert_match(/\Ajsr\s+/, instructions.fetch(1))
        assert_match(/\Amovem\.l\s+\(%sp\)\+,\s*%d1-%d7\/%a0-%a6\z/, instructions.fetch(2))
        assert_equal 'rte', instructions.fetch(3)
        refute_match(/\A(?:link|move\.l)\s+/, instructions.fetch(0))
      end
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
