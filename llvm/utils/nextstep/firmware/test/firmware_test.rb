require 'minitest/autorun'

require_relative '../lib/firmware'

class FirmwareManifestTest < Minitest::Test
  RELEASE = <<~TEXT
    machine "next"
    cpu "MC68040"
    ident GENERIC
    options "MAJOR=2"
    options "MINOR=0"
    options "SEQ=57"
    options MEGABIT
    makeoptions "RELOC=01000000"
    options NETBOOT
    options SCSIBOOT
    options ODBOOT
    options FDBOOT
    options SUN_NFS
    #options SRECBOOT
    #options COMPBOOT
  TEXT

  FILES = <<~TEXT
    sys/locore.s standard
    sys/main.c standard
    boot/tftp.c optional netboot
    boot/srec.c optional srecboot
    dev/dma.c optional scsiboot
    dev/dma.c optional odboot
    dev/dma.c optional fdboot
    dev/fd_driver.c optional fdboot
  TEXT

  def test_release_options_are_parsed_case_insensitively
    release = NextFirmware.parse_release(RELEASE)

    assert_equal 'next', release.fetch(:machine)
    assert_equal 'MC68040', release.fetch(:cpu)
    assert_equal 'GENERIC', release.fetch(:ident)
    assert_equal %w[MAJOR=2 MINOR=0 SEQ=57 MEGABIT NETBOOT SCSIBOOT ODBOOT FDBOOT SUN_NFS],
                 release.fetch(:options)
    assert_equal({'RELOC' => '01000000'}, release.fetch(:makeoptions))
  end

  def test_release_manifest_selects_enabled_files_and_deduplicates
    release = NextFirmware.parse_release(RELEASE)
    sources = NextFirmware.parse_files(FILES, "", release: release)

    assert_equal %w[sys/locore.s sys/main.c boot/tftp.c dev/dma.c dev/fd_driver.c], sources
    refute_includes sources, 'boot/srec.c'
  end

  def test_file_manifest_rejects_paths_outside_source_root
    release = NextFirmware.parse_release(RELEASE)

    assert_raises(ArgumentError) do
      NextFirmware.parse_files("../outside.c standard\n", "", release: release)
    end
  end

  def test_release_defines_keep_config_values
    release = NextFirmware.parse_release(RELEASE)

    assert_equal %w[-DGENERIC -DMC68040 -DMAJOR=2 -DMINOR=0 -DSEQ=57
                    -DMEGABIT -DNETBOOT -DSCSIBOOT -DODBOOT -DFDBOOT -DSUN_NFS
                    -DMONITOR], NextFirmware.release_defines(release)
  end
end

class FirmwareAssymIRTest < Minitest::Test
  IR = <<~IR
    target datalayout = "E-m:o-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S32"
    target triple = "m68k-next-nextstep"
    @.str = private constant [19 x i8] c"#define R_d0 0x%x\\0A\\00"
    @.str.1 = private constant [19 x i8] c"#define R_d1 0x%x\\0A\\00"
    @.str.2 = private constant [24 x i8] c"#define SIZEOFNVRAM %d\\0A\\00"
    define i32 @main() {
      %a = call i32 @printf(ptr @.str, ptr null)
      %b = call i32 @printf(ptr @.str.1, ptr inttoptr (i32 4 to ptr))
      %c = call i32 @printf(ptr @.str.2, i32 32)
      ret i32 0
    }
  IR

  def test_ir_extractor_requires_m68k_target_layout_and_reads_constant_call_arguments
    values = NextFirmware.parse_assym_ir(IR, expected_names: %w[R_d0 R_d1 SIZEOFNVRAM])

    assert_equal({'R_d0' => [0, '0x%x'], 'R_d1' => [4, '0x%x'],
                  'SIZEOFNVRAM' => [32, '%d']}, values)
  end

  def test_ir_extractor_rejects_wrong_target_or_nonconstant_output
    assert_raises(ArgumentError) do
      NextFirmware.parse_assym_ir(IR.sub('m68k-next-nextstep', 'x86_64-unknown-linux-gnu'))
    end

    dynamic = IR.sub('ptr inttoptr (i32 4 to ptr)', 'ptr %dynamic')
    assert_raises(ArgumentError) do
      NextFirmware.parse_assym_ir(dynamic)
    end
  end

  def test_assym_header_is_stable_and_macro_complete
    header = NextFirmware.render_assym_header({'R_d0' => 0, 'R_d1' => 4})

    assert_equal "#define R_d0 0x0\n#define R_d1 0x4\n", header
  end
end

class FirmwareVersionTest < Minitest::Test
  def test_version_source_must_match_requested_program_and_is_copied_verbatim
    input = "const char SGS_VERS[160] = \"@(#)PROGRAM:boot  PROJECT:mk-108  DEVELOPER:root  BUILT:Thu Nov 15 12:30:18 PST 1990\\n\";\nconst char VERS_NUM[10] = \"108\";\n"

    assert_equal input, NextFirmware.version_source(input, 'boot')
    assert_raises(ArgumentError) { NextFirmware.version_source(input, 'diag') }
  end

  def test_release_image_size_gate_rejects_missing_or_oversized_images
    require 'tmpdir'
    require 'fileutils'

    Dir.mktmpdir do |directory|
      image = File.join(directory, 'mon')
      File.binwrite(image, '1234')
      assert_equal 4, NextFirmware.check_rom_size(image, 4)
      assert_raises(ArgumentError) { NextFirmware.check_rom_size(image, 3) }
      assert_raises(ArgumentError) { NextFirmware.check_rom_size("#{image}.missing", 4) }
      assert_equal({'kind' => 'raw Mach-O file size', 'outcome' => 'passed',
                    'size_bytes' => 4, 'maximum_bytes' => 4},
                   NextFirmware.rom_size_gate(image, 4))
      assert_equal 'not_run', NextFirmware.rom_size_gate("#{image}.missing", 4).fetch('outcome')
      assert_equal 'failed', NextFirmware.rom_size_gate(image, 3).fetch('outcome')
    end
  end
end

class FirmwareReceiptTest < Minitest::Test
  def test_standalone_manifest_hashes_version_sources_that_are_compiled
    require 'tmpdir'
    require 'fileutils'

    Dir.mktmpdir do |directory|
      root = File.join(directory, 'mach')
      (NextFirmware::STAND_REQUIRED_SOURCES + %w[stand/Makefile stand/bootvers.c stand/diagvers.c]).each do |relative|
        path = File.join(root, relative)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "fixture: #{relative}\n")
      end

      manifest = NextFirmware.standalone_manifest(root)
      %w[stand/bootvers.c stand/diagvers.c].each do |source|
        assert_equal Digest::SHA256.file(File.join(root, source)).hexdigest,
                     manifest.fetch('version_source_sha256').fetch(source)
      end
    end
  end

  def test_archive_rebuild_removes_members_removed_from_the_manifest
    require 'tmpdir'
    require 'fileutils'

    Dir.mktmpdir do |directory|
      archiver = File.join(directory, 'fake-ar')
      File.write(archiver, <<~RUBY)
        #!/usr/bin/env ruby
        _mode, archive, *objects = ARGV
        members = File.file?(archive) ? File.readlines(archive, chomp: true) : []
        members.concat(objects.map { |object| File.basename(object) })
        File.write(archive, members.uniq.join("\\n") + "\\n")
      RUBY
      FileUtils.chmod(0o755, archiver)
      first = File.join(directory, 'sys.o')
      second = File.join(directory, 'conf.o')
      File.write(first, 'sys')
      File.write(second, 'conf')
      archive = File.join(directory, 'libsa.a')

      NextFirmware.rebuild_archive(archiver: archiver, archive: archive,
                                   objects: [first, second])
      assert_equal %w[sys.o conf.o], File.readlines(archive, chomp: true)
      NextFirmware.rebuild_archive(archiver: archiver, archive: archive,
                                   objects: [second])
      assert_equal ['conf.o'], File.readlines(archive, chomp: true)
    end
  end

  def test_ninja_log_summary_records_failed_objects_and_compiler_diagnostics
    require 'tmpdir'
    require 'fileutils'

    Dir.mktmpdir do |directory|
      log = File.join(directory, 'ninja.log')
      File.write(log, <<~LOG)
        [1/3] Compiling one.c
        FAILED: [code=1] obj/one.o
        /source/one.c:12:4: error: unsupported source construct
        ninja: build stopped: subcommand failed.
      LOG

      summary = NextFirmware.summarize_ninja_log(log, 1)
      assert_equal 1, summary.fetch('actions_attempted')
      assert_equal 3, summary.fetch('action_plan_count')
      assert_equal [{'code' => 1, 'output' => 'obj/one.o'}], summary.fetch('failed_outputs')
      assert_equal 1, summary.fetch('compiler_errors').fetch('/source/one.c').fetch('count')
      assert_equal true, summary.fetch('build_stopped')
      assert_equal 'failed', summary.fetch('outcome')
    end
  end
end
