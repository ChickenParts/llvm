require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'tmpdir'

require_relative '../lib/prepare-standalone-c'

class StandaloneCAdapterTest < Minitest::Test
  SOURCE_ROOT = ENV.fetch(
    'NEXT_MACH_ROOT',
    '/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1'
  )
  TEST_ROOT = ENV.fetch('NEXT_STANDALONE_C_TEST_TMPDIR', Dir.tmpdir)

  def with_adapter_outputs(relative)
    FileUtils.mkdir_p(TEST_ROOT)
    Dir.mktmpdir('standalone-c-adapter-', TEST_ROOT) do |directory|
      output = File.join(directory, 'adapted.c')
      provenance = File.join(directory, 'adapted.provenance.json')
      report = NextStandaloneC.prepare(
        mach_root: SOURCE_ROOT,
        source: File.join(SOURCE_ROOT, relative),
        output: output,
        provenance: provenance
      )
      yield directory, output, provenance, report
    end
  end

  def test_en_declaration_matches_the_u_char_array_definition
    relative = 'stand/en.c'
    original = File.binread(File.join(SOURCE_ROOT, relative))
    expected = original.sub('extern struct u_char etherbcastaddr[];',
                            'extern u_char etherbcastaddr[];')
                    .sub('asm ("movw #0x2500,sr");',
                         'asm ("move.w #0x2500, %sr");')
                    .gsub('asm ("moveml #0xc0c0,sp@-");',
                          'asm ("movem.l %d0-%d1/%a0-%a1, -(%sp)");')
                    .gsub('asm ("moveml sp@+,#0x0303");',
                          'asm ("movem.l (%sp)+, %d0-%d1/%a0-%a1");')

    with_adapter_outputs(relative) do |_directory, output, provenance, report|
      assert_equal expected, File.binread(output)
      assert_includes File.read(File.join(SOURCE_ROOT, 'stand/tftp.c')),
                      'u_char etherbcastaddr[6] ='
      assert_includes File.binread(output), 'move.w #0x2500, %sr'
      assert_includes File.binread(output), 'movem.l %d0-%d1/%a0-%a1, -(%sp)'
      assert_includes File.binread(output), 'movem.l (%sp)+, %d0-%d1/%a0-%a1'
      assert_equal Digest::SHA256.hexdigest(original), report.fetch('input_sha256')
      assert_equal Digest::SHA256.file(output).hexdigest, report.fetch('output_sha256')
      assert_equal report, JSON.parse(File.read(provenance))
    end
  end

  def test_sys_forward_declaration_matches_the_static_ino_t_definition
    relative = 'stand/sys.c'
    original = File.binread(File.join(SOURCE_ROOT, relative))
    expected = original.sub("ino_t\tdlook();", "static ino_t\tdlook();")

    with_adapter_outputs(relative) do |_directory, output, _provenance, report|
      adapted = File.binread(output)
      assert_equal expected, adapted
      assert_includes adapted, "static ino_t\tdlook();"
      assert_includes adapted, "static ino_t\ndlook(s, io)"
      assert_equal 1, report.fetch('changes').length
    end
  end

  def test_diagnostics_uses_explicit_m68k_register_syntax_and_keeps_rom_trap_contract
    relative = 'stand/diagnostics.c'
    original = File.binread(File.join(SOURCE_ROOT, relative))
    expected = original.sub('asm ("movl _boot_act, d0");',
                            'asm ("move.l _boot_act, %d0");')

    with_adapter_outputs(relative) do |_directory, output, _provenance, report|
      adapted = File.binread(output)
      assert_equal expected, adapted
      assert_match(/asm \("move\.l _boot_act, %d0"\);\s*asm \("trap #13"\);/, adapted)
      refute_match(/__asm__\s+volatile/, adapted)
      assert_includes report.fetch('changes').first.fetch('description'), 'basic asm'
    end
  end

  def test_rejects_changed_archived_source_without_emitting_outputs
    FileUtils.mkdir_p(TEST_ROOT)
    Dir.mktmpdir('standalone-c-mutated-', TEST_ROOT) do |directory|
      fake_root = File.join(directory, 'mach')
      source = File.join(fake_root, 'stand/en.c')
      FileUtils.mkdir_p(File.dirname(source))
      File.binwrite(source, File.binread(File.join(SOURCE_ROOT, 'stand/en.c')) + "\n/* changed */\n")
      output = File.join(directory, 'out/en.c')
      provenance = File.join(directory, 'out/en.provenance.json')

      error = assert_raises(ArgumentError) do
        NextStandaloneC.prepare(mach_root: fake_root, source: source,
                                output: output, provenance: provenance)
      end

      assert_match(/SHA-256 mismatch/, error.message)
      refute File.exist?(output)
      refute File.exist?(provenance)
    end
  end

  def test_rejects_unlisted_files_and_output_inside_archived_tree
    assert_raises(ArgumentError) do
      NextStandaloneC.prepare(mach_root: SOURCE_ROOT,
                              source: File.join(SOURCE_ROOT, 'stand/tftp.c'),
                              output: File.join(TEST_ROOT, 'unused.c'),
                              provenance: File.join(TEST_ROOT, 'unused.json'))
    end

    assert_raises(ArgumentError) do
      NextStandaloneC.prepare(mach_root: SOURCE_ROOT,
                              source: File.join(SOURCE_ROOT, 'stand/en.c'),
                              output: File.join(SOURCE_ROOT, 'stand/en-adapted.c'),
                              provenance: File.join(TEST_ROOT, 'unused.json'))
    end
  end
end
