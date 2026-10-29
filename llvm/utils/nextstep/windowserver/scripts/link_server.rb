#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require "shellwords"
require "tmpdir"
require_relative "approved_repair_metadata"

module NextstepWindowServerLink
  class LinkError < StandardError; end

  class CommandError < LinkError
    attr_reader :exit_status

    def initialize(message, exit_status: nil)
      super(message)
      @exit_status = exit_status
    end
  end

  module_function

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def require_hash!(path, expected, description)
    raise LinkError, "missing #{description}: #{path}" unless File.file?(path)
    actual = sha256(path)
    unless actual == expected
      raise LinkError, "#{description} hash changed: expected #{expected}, got #{actual} (#{path})"
    end
    actual
  end

  def pinned_tool_invocation_path!(path:, tool:, name:)
    invocation_path = File.expand_path(path)
    pinned_path = File.expand_path(tool.fetch("path"))
    unless invocation_path == pinned_path
      raise LinkError, "#{name} invocation path differs from the provenance-pinned path"
    end

    resolved_path = File.realpath(invocation_path)
    pinned_resolved_path = File.realpath(pinned_path)
    unless resolved_path == pinned_resolved_path
      raise LinkError, "#{name} resolved path differs from the provenance-pinned path"
    end
    require_hash!(resolved_path, tool.fetch("sha256"), name)

    # Preserve the configured symlink basename because lld selects its driver
    # mode from argv[0] (for example, ld64.lld rather than generic lld).
    invocation_path
  end

  def validate_pinned_receipts!(manifest_path:, provenance:, expected_fingerprint:)
    manifest_sha = sha256(manifest_path)
    pinned_manifest_sha = provenance.dig("source", "manifest_sha256")
    unless pinned_manifest_sha == manifest_sha
      raise LinkError,
            "manifest hash differs from the provenance-pinned source.manifest_sha256: expected #{pinned_manifest_sha.inspect}, got #{manifest_sha}"
    end

    expected = expected_fingerprint.to_s
    unless expected.match?(/\A[0-9a-f]{64}\z/)
      raise LinkError, "configure-time provenance fingerprint is not a SHA256"
    end
    recorded_fingerprint = provenance.fetch("fingerprint_sha256")
    payload = provenance.reject { |key, _value| key == "fingerprint_sha256" }
    computed_fingerprint = Digest::SHA256.hexdigest(JSON.generate(payload))
    unless recorded_fingerprint == computed_fingerprint
      raise LinkError,
            "provenance payload fingerprint mismatch: recorded #{recorded_fingerprint.inspect}, computed #{computed_fingerprint}"
    end
    unless recorded_fingerprint == expected
      raise LinkError,
            "provenance fingerprint differs from the configure-time pin: expected #{expected}, got #{recorded_fingerprint}"
    end

    { "manifest_sha256" => manifest_sha,
      "provenance_fingerprint_sha256" => recorded_fingerprint }
  end

  def parse_product_link_plan(source_root:, manifest:, stage:)
    raise LinkError, "this target only supports the original DEVELOP link" unless stage == "DEVELOP"

    profile = manifest.fetch("configured_profile").fetch("makefile_config")
    unless profile.values_at("STAGE", "ISP", "OS", "OBJTAG", "CFLAGS_DEVELOP") ==
           ["DEVELOP", "mc68020", "mach", "mc68020", "-g -m68881"]
      raise LinkError, "pinned manifest is not the historical DEVELOP MC68020/Mach/68881 profile"
    end

    makefile_relative = "product/Makefile"
    makefile_path = File.join(source_root, makefile_relative)
    expected_makefile_sha = manifest.fetch("tracked_inputs").fetch(makefile_relative)
    require_hash!(makefile_path, expected_makefile_sha, "pinned product Makefile")
    makefile = File.read(makefile_path)

    library_match = makefile.match(/^LIBRARY\s*=\s*([A-Za-z0-9_]+)\s*$/)
    raise LinkError, "could not read the product library name from the pinned Makefile" unless library_match
    product_library = library_match[1]

    recipe_lines = makefile.lines
    recipe_start = recipe_lines.index { |line| line.include?("$(LD) -o PS $(PSFLAGS)") }
    raise LinkError, "could not locate the original PS link recipe" unless recipe_start
    recipe_end = (recipe_start...recipe_lines.length).find do |index|
      recipe_lines[index].include?("$(ORDER)")
    end
    raise LinkError, "original PS link recipe has no terminal ORDER variable" unless recipe_end
    recipe = recipe_lines[recipe_start..recipe_end].join.gsub(/\\\n/, " ")

    develop_psflags = makefile.lines.find do |line|
      line.match?(/^\s*PSFLAGS\s*=\s*-u\s+_PrintSOP\s*$/)
    end
    raise LinkError, "the pinned DEVELOP recipe no longer forces _PrintSOP" unless develop_psflags
    startup_switch_count = recipe.scan(/(?:^|\s)-lpscrt0\.o(?:\s|$)/).length
    raise LinkError, "the original recipe must name pscrt0.o exactly once" unless startup_switch_count == 1

    aliases = recipe.scan(/-i([A-Za-z_][A-Za-z0-9_]*):([A-Za-z_][A-Za-z0-9_]*)/).map do |old_name, new_name|
      { "old" => old_name, "new" => new_name }
    end
    raise LinkError, "the original PS recipe contains no symbol aliases" if aliases.empty?
    old_names = aliases.map { |item| item.fetch("old") }
    raise LinkError, "the original PS recipe contains duplicate alias sources" unless old_names.uniq == old_names

    sys_assignment = makefile.lines.find { |line| line.match?(/^\s*SYS\s*=/) }
    raise LinkError, "could not locate the original system library recipe" unless sys_assignment
    unless sys_assignment.include?("-u libsys_s") && sys_assignment.include?("-lsys_s")
      raise LinkError, "the original system library recipe changed from -u libsys_s -lsys_s"
    end

    forced_symbols = []
    [develop_psflags, recipe, sys_assignment].each do |text|
      text.scan(/(?:^|\s)-u\s+([A-Za-z_][A-Za-z0-9_]*)/).each do |match|
        forced_symbols << match.first
      end
    end
    raise LinkError, "the original recipe has duplicate forced symbols" unless forced_symbols.uniq == forced_symbols

    unless recipe.include?("-seglinkedit") &&
           recipe.match?(/-segprot\s+__LINKEDIT\s+rwx\s+r/)
      raise LinkError, "the original link-edit segment flags changed"
    end

    package_names = profile.fetch("PACKAGES")
    manifest_packages = manifest.fetch("packages").to_h do |package|
      [package.fetch("package"), package]
    end
    archive_order = [product_library] + package_names
    raise LinkError, "the original package list contains duplicate libraries" unless archive_order.uniq == archive_order
    archive_order.each do |name|
      raise LinkError, "pinned manifest has no archive entry for #{name}" unless manifest_packages.key?(name)
    end

    {
      "stage" => stage,
      "profile" => {
        "isp" => profile.fetch("ISP"),
        "os" => profile.fetch("OS"),
        "objtag" => profile.fetch("OBJTAG"),
        "optimization" => "-O0",
        "floating_point" => "-m68881"
      },
      "product_makefile" => {
        "path" => makefile_path,
        "sha256" => expected_makefile_sha
      },
      "archive_order" => archive_order,
      "forced_symbols" => forced_symbols,
      "old_to_new_aliases" => aliases,
      "startup_switch" => "-lpscrt0.o",
      "system_library_switches" => ["-u", "libsys_s", "-lsys_s"],
      "segment_flags" => ["-seglinkedit", "-segprot", "__LINKEDIT", "rwx", "r"]
    }
  end

  def run_command(command, transcript, label:, chdir: nil)
    transcript << "\n== #{label} ==\n$ #{Shellwords.join(command)}\n"
    options = chdir ? { chdir: chdir } : {}
    stdout, stderr, status = Open3.capture3(*command, **options)
    transcript << "[exit #{status.exitstatus}]\n"
    transcript << "[stdout]\n#{stdout}" unless stdout.empty?
    transcript << "[stderr]\n#{stderr}" unless stderr.empty?
    unless status.success?
      raise CommandError.new("#{label} failed with exit status #{status.exitstatus}: #{Shellwords.join(command)}",
                             exit_status: status.exitstatus)
    end
    stdout
  rescue Errno::ENOENT => error
    transcript << "[launch error] #{error.message}\n"
    raise CommandError, "#{label} could not start: #{error.message}"
  end

  def archive_members(archive_path, archiver, transcript, label:)
    output = run_command([archiver, "t", archive_path], transcript, label: "list #{label}")
    members = output.lines.map(&:strip).reject(&:empty?)
    raise LinkError, "#{label} contains no archive members" if members.empty?
    unless members.uniq == members && members.all? { |member| File.basename(member) == member }
      raise LinkError, "#{label} has duplicate or non-basename archive members"
    end
    members
  end

  def normalized_archive(archive_path:, package:, assembly_sources:, archiver:, ranlib:,
                         linker:, normalized_dir:, work_root:, transcript:)
    members = archive_members(archive_path, archiver, transcript, label: package)
    expected_assembly_members = assembly_sources.map do |source|
      File.basename(source).sub(/\.s\z/, ".s.obj")
    end
    actual_assembly_members = members.grep(/\.s\.obj\z/)
    unless actual_assembly_members.sort == expected_assembly_members.sort
      raise LinkError,
            "#{package} assembly members do not match the pinned list: expected #{expected_assembly_members.inspect}, got #{actual_assembly_members.inspect}"
    end
    return [archive_path, { "members" => members, "assembly_objects" => [] }] if expected_assembly_members.empty?

    FileUtils.mkdir_p(normalized_dir)
    package_work = Dir.mktmpdir("#{package}-", work_root)
    begin
      run_command([archiver, "x", archive_path], transcript,
                  label: "extract #{package} archive", chdir: package_work)
      assembly_receipts = []
      expected_assembly_members.each do |member|
        input = File.join(package_work, member)
        raise LinkError, "#{package} archive is missing assembly member #{member}" unless File.file?(input)
        output = File.join(package_work, "#{member}.stripped")
        command = [linker, "-arch", "m68k", "-r", "-x", input, "-o", output]
        run_command(command, transcript, label: "strip local symbols from #{package}/#{member}")
        unless File.file?(output) && File.size(output).positive?
          raise LinkError, "ld -r -x did not produce a nonempty object for #{package}/#{member}"
        end
        source_sha = sha256(input)
        result_sha = sha256(output)
        FileUtils.mv(output, input)
        assembly_receipts << {
          "member" => member,
          "source_object_sha256" => source_sha,
          "stripped_object_sha256" => result_sha,
          "operation" => "ld64.lld -arch m68k -r -x"
        }
      end

      destination = File.join(normalized_dir, File.basename(archive_path))
      temporary = "#{destination}.tmp-#{Process.pid}"
      FileUtils.rm_f(temporary)
      ordered_paths = members.map { |member| File.join(package_work, member) }
      run_command([archiver, "qcD", temporary, *ordered_paths], transcript,
                  label: "rebuild output-only #{package} archive", chdir: package_work)
      run_command([ranlib, temporary], transcript, label: "index output-only #{package} archive")
      rebuilt_members = archive_members(temporary, archiver, transcript,
                                        label: "normalized #{package}")
      unless rebuilt_members == members
        raise LinkError, "output-only #{package} archive changed the original member order"
      end
      File.rename(temporary, destination)
      [destination, {
        "members" => members,
        "normalized_archive_sha256" => sha256(destination),
        "assembly_objects" => assembly_receipts
      }]
    ensure
      FileUtils.remove_entry(package_work) if File.directory?(package_work)
    end
  end

  def build_link_command(linker:, output:, map:, plan:, startup:, archives:,
                         compiler_rt:, syslib:)
    # LLD's M68k NeXTSTEP backend requires static MH_EXECUTE mode explicitly;
    # this still preserves LC_LOADFVMLIB references from fixed-VM libraries.
    command = [linker, "-arch", "m68k", "-static", "-o", output]
    plan.fetch("forced_symbols").each { |symbol| command.concat(["-u", symbol]) }
    plan.fetch("old_to_new_aliases").each do |pair|
      # ld64.lld spells an alias as BASE ALIAS. The old NeXT -i spelling is
      # OLD:NEW, so reverse the pair when preserving that mapping.
      command.concat(["-alias", pair.fetch("new"), pair.fetch("old")])
    end
    command << startup
    command.concat(archives)
    command.concat(plan.fetch("segment_flags"))
    command.concat(["-why_load", "-map", map, compiler_rt, syslib])
    command
  end

  def verify_approved_repairs!(record, source_root:, derived_dir:, selection: [])
    unless record.is_a?(Hash) && record.keys.sort == %w[helper_sha256 metadata_sha256 profiles] && record['profiles'].is_a?(Hash)
      raise LinkError, 'invalid approved repair provenance'
    end
    profiles = record.fetch('profiles')
    unless selection.uniq == selection && selection.sort == profiles.keys.sort
      raise LinkError, 'repair selection differs from provenance'
    end
    raise LinkError, 'unsupported approved repair profile' unless (profiles.keys - %w[cacheimpl fontshow]).empty?
    return {} if profiles.empty?
    require_hash!(File.join(__dir__, 'approved_repair_metadata.rb'), record.fetch('metadata_sha256'), 'approved repair metadata')
    helper = File.join(__dir__, 'approved_repairs.rb')
    require_hash!(helper, record.fetch('helper_sha256'), 'approved repair helper')
    raise LinkError, 'missing approved repair output directory' unless derived_dir
    profiles.to_h do |name, profile|
      raise LinkError, 'approved repair mapping differs from pinned identity' unless profile == APPROVED_WINDOWSERVER_REPAIRS.fetch(name)
      patch = File.join(__dir__, '..', 'approved-repairs', "#{name}.patch")
      require_hash!(patch, profile.fetch('patch_sha256'), 'approved repair patch')
      output, status = Open3.capture2e(RbConfig.ruby, helper, '--source-root', source_root,
        '--output-dir', derived_dir, '--profile', name, '--verify')
      raise LinkError, "approved repair verification failed: #{output}" unless status.success?
      path = File.join(derived_dir, "#{name}.c")
      raise LinkError, 'derived receipt mismatch' unless sha256(path) == profile.fetch('derived_sha256')
      [name, profile]
    end
  end

  def verify_stage_status!(stage_status_path, manifest, stage, source_root:, stage_dir:)
    raise LinkError, "missing staged-source status: #{stage_status_path}" unless File.file?(stage_status_path)
    status = JSON.parse(File.read(stage_status_path))
    raise LinkError, "staging profile is not #{stage}" unless status.fetch("stage") == stage
    if status.key?("output_only_source_adapters") || status.key?("assembly_translations")
      raise LinkError, "staging status advertises removed consumer source transformations"
    end

    package_sources = manifest.fetch("packages").flat_map do |package|
      package_name = package.fetch("package")
      c_sources = package.fetch("sources").fetch(stage).map do |source|
        File.join(package_name, source)
      end
      assembly_sources = package.fetch("assembly_sources").map do |source|
        File.join(package_name, source)
      end
      headers = package.fetch("headers").select do |header|
        File.file?(File.join(source_root, package_name, header))
      end.map { |header| File.join(package_name, header) }
      generator_headers = package.fetch("operator_generators").map do |generator|
        File.join(package_name, File.basename(generator.fetch("header")))
      end.select { |relative| File.file?(File.join(source_root, relative)) }
      c_sources + assembly_sources + headers + generator_headers
    end.uniq.sort
    expected_sources = manifest.fetch("packages").flat_map do |package|
      package.fetch("assembly_sources").map { |source| File.join(package.fetch("package"), source) }
    end
    expected_staged = expected_sources.sort
    unless status.fetch("staged_assembly_sources").sort == expected_staged
      raise LinkError, "staging receipt does not list every pinned original assembly input"
    end

    expected_input_map = package_sources.to_h { |relative| [relative, relative] }
    manifest.fetch("psvm").fetch("inputs").each do |relative|
      expected_input_map[relative] = File.join("psvm", relative)
    end
    records = status.fetch("staged_original_inputs")
    record_sources = records.map { |record| record.fetch("source_relative") }
    record_map = records.to_h do |record|
      [record.fetch("source_relative"), record.fetch("staged_relative")]
    end
    unless record_sources.uniq == record_sources && record_map == expected_input_map
      raise LinkError, "staging receipt does not enumerate every pinned original compile input"
    end
    stage_root = File.realpath(stage_dir)
    records.each do |record|
      source_relative = record.fetch("source_relative")
      expected_hash = manifest.fetch("tracked_inputs").fetch(source_relative)
      unless record.fetch("sha256") == expected_hash
        raise LinkError, "staged source hash differs from manifest for #{source_relative}"
      end
      staged_path = File.realpath(File.join(stage_root, record.fetch("staged_relative")))
      unless staged_path.start_with?("#{stage_root}/") && sha256(staged_path) == expected_hash
        raise LinkError, "staged source bytes differ from manifest for #{source_relative}"
      end
    end
    [status, sha256(stage_status_path)]
  end

  def execute(options)
    transcript = []
    receipt = {
      "receipt_version" => 1,
      "purpose" => "first faithful original DEVELOP PS link attempt",
      "acceptance" => "not-accepted-until-independent-link-and-guest-review",
      "status" => "failed"
    }
    output = File.expand_path(options.fetch(:output))
    map = File.expand_path(options.fetch(:map))
    log = File.expand_path(options.fetch(:log))
    receipt_path = File.expand_path(options.fetch(:receipt))
    normalized_dir = File.expand_path(options.fetch(:normalized_dir))
    work_root = File.dirname(normalized_dir)
    FileUtils.mkdir_p(File.dirname(output))
    FileUtils.mkdir_p(File.dirname(map))
    FileUtils.mkdir_p(File.dirname(log))
    FileUtils.mkdir_p(File.dirname(receipt_path))
    FileUtils.mkdir_p(normalized_dir)
    FileUtils.mkdir_p(work_root)
    FileUtils.rm_f(output)
    FileUtils.rm_f(map)
    FileUtils.rm_f("#{output}.partial")

    begin
      manifest_path = File.realpath(options.fetch(:manifest))
      source_root = File.realpath(options.fetch(:source_root))
      startup_root = File.realpath(options.fetch(:startup_root))
      provenance_path = File.realpath(options.fetch(:provenance))
      manifest = JSON.parse(File.read(manifest_path))
      provenance = JSON.parse(File.read(provenance_path))
      unless source_root == provenance.dig("source", "root")
        raise LinkError, "source root differs from provenance"
      end
      pinned_receipts = validate_pinned_receipts!(
        manifest_path: manifest_path,
        provenance: provenance,
        expected_fingerprint: options.fetch(:expected_provenance_fingerprint)
      )
      provenance.fetch('approved_source_repairs').fetch('profiles').each_value do |profile|
        unless manifest.fetch('tracked_inputs').fetch(profile.fetch('source')) == profile.fetch('original_sha256')
          raise LinkError, 'approved repair original does not match source manifest'
        end
      end
      if (image_profile = provenance['next31_image_profile'])
        helper = File.realpath(File.join(__dir__, '..', 'image-protocol', 'stage.rb'))
        require_hash!(helper, image_profile.fetch('stage_sha256'), 'image profile staging helper')
        dir = image_profile.fetch('output_dir')
        current = JSON.parse(File.read(File.join(dir, 'profile-receipt.json')))
        raise LinkError, 'image profile differs from provenance' unless current == image_profile
        text, status = Open3.capture2e(RbConfig.ruby, helper, '--source-root', source_root,
                                      '--output-dir', dir, '--verify')
        raise LinkError, "image profile verification failed: #{text}" unless status.success?
        receipt['next31_image_profile'] = image_profile
      end
      if (color_profile = provenance['next31_color_profile'])
        helper = File.realpath(File.join(__dir__, '..', 'calibrated-color', 'stage.rb'))
        require_hash!(helper, color_profile.fetch('stage_sha256'), 'color profile staging helper')
        dir = color_profile.fetch('output_dir')
        current = JSON.parse(File.read(File.join(dir, 'profile-receipt.json')))
        raise LinkError, 'color profile differs from provenance' unless current == color_profile
        text, status = Open3.capture2e(RbConfig.ruby, helper, '--source-root', source_root,
                                      '--output-dir', dir, '--verify')
        raise LinkError, "color profile verification failed: #{text}" unless status.success?
        receipt['next31_color_profile'] = color_profile
      end
      receipt['approved_source_repairs'] = verify_approved_repairs!(
        provenance.fetch('approved_source_repairs'), source_root: source_root,
        derived_dir: options[:approved_repair_dir], selection: options.fetch(:approved_repairs, []))
      plan = parse_product_link_plan(source_root: source_root, manifest: manifest,
                                     stage: options.fetch(:stage))
      receipt.merge!(
        "stage" => options.fetch(:stage),
        "manifest_sha256" => pinned_receipts.fetch("manifest_sha256"),
        "provenance_fingerprint_sha256" => pinned_receipts.fetch("provenance_fingerprint_sha256"),
        "link_plan" => plan
      )
      link_script_path = File.realpath(__FILE__)
      link_script_receipt = provenance.dig("scripts", "product_link")
      raise LinkError, "provenance does not pin the PS link helper" unless link_script_receipt
      require_hash!(link_script_path, link_script_receipt.fetch("sha256"), "PS link helper")

      startup_record = provenance.dig("startup_source", "pscrt0_object")
      raise LinkError, "provenance does not pin the original PS startup object" unless startup_record
      unless startup_record.fetch("path") == File.join(startup_root, "pscrt0.o")
        raise LinkError, "provenance startup object is not the selected original startup-root pscrt0.o"
      end
      startup = File.realpath(options.fetch(:startup_object))
      unless startup == File.realpath(startup_record.fetch("path"))
        raise LinkError, "startup object path differs from the original manifest-pinned pscrt0.o"
      end
      require_hash!(startup, startup_record.fetch("sha256"), "original PS startup object")
      unless startup_record.fetch("sha256") == manifest.dig("startup_source_manifest", "files", "pscrt0.o")
        raise LinkError, "provenance startup object hash differs from the source manifest"
      end
      receipt["startup"] = {
        "path" => startup,
        "sha256" => startup_record.fetch("sha256"),
        "kind" => "original manifest-pinned pscrt0.o; no startup source rewrite or injected initializer"
      }

      syslib = File.realpath(options.fetch(:syslib))
      syslib_record = provenance.dig("sdk", "link_inputs", "usr/lib/libsys_s.a")
      raise LinkError, "provenance does not pin SDK libsys_s.a" unless syslib_record
      require_hash!(syslib, syslib_record.fetch("sha256"), "SDK libsys_s.a")
      receipt["sdk_libsys_s"] = { "path" => syslib, "sha256" => syslib_record.fetch("sha256") }

      compiler_rt = File.realpath(options.fetch(:compiler_rt))
      compiler_rt_record = provenance.dig("compiler", "compiler_rt")
      raise LinkError, "provenance does not pin compiler-rt" unless compiler_rt_record
      unless compiler_rt == File.realpath(compiler_rt_record.fetch("path"))
        raise LinkError, "compiler-rt path differs from the provenance-pinned path"
      end
      require_hash!(compiler_rt, compiler_rt_record.fetch("sha256"), "compiler-rt archive")
      receipt["compiler_rt"] = {
        "path" => compiler_rt,
        "sha256" => compiler_rt_record.fetch("sha256")
      }

      tool_receipts = provenance.dig("compiler", "tools")
      linker = pinned_tool_invocation_path!(
        path: options.fetch(:linker), tool: tool_receipts.fetch("ld64.lld"), name: "ld64.lld"
      )
      archiver = pinned_tool_invocation_path!(
        path: options.fetch(:archiver), tool: tool_receipts.fetch("llvm-ar"), name: "llvm-ar"
      )
      ranlib = pinned_tool_invocation_path!(
        path: options.fetch(:ranlib), tool: tool_receipts.fetch("llvm-ranlib"), name: "llvm-ranlib"
      )

      stage_status, stage_status_sha = verify_stage_status!(
        options.fetch(:stage_status), manifest, options.fetch(:stage),
        source_root: source_root, stage_dir: options.fetch(:stage_dir)
      )
      receipt["stage_status"] = {
        "path" => File.expand_path(options.fetch(:stage_status)),
        "sha256" => stage_status_sha,
        "original_source_input_count" => stage_status.fetch("staged_original_inputs").length
      }
      archive_dir = File.realpath(options.fetch(:archive_dir))
      manifest_packages = manifest.fetch("packages").to_h do |package|
        [package.fetch("package"), package]
      end
      archive_receipts = []
      link_archives = []
      plan.fetch("archive_order").each do |package_name|
        package = manifest_packages.fetch(package_name)
        archive_path = File.join(archive_dir, "libnextstep-windowserver-#{package_name}.a")
        raise LinkError, "missing package archive #{package_name}: #{archive_path}" unless File.file?(archive_path)
        original_archive_sha = sha256(archive_path)
        normalized_path, normalized_info = normalized_archive(
          archive_path: archive_path,
          package: package_name,
          assembly_sources: package.fetch("assembly_sources"),
          archiver: archiver,
          ranlib: ranlib,
          linker: linker,
          normalized_dir: normalized_dir,
          work_root: work_root,
          transcript: transcript
        )
        unless sha256(archive_path) == original_archive_sha
          raise LinkError, "output-only assembly normalization modified original #{package_name} archive"
        end
        archive_receipts << {
          "package" => package_name,
          "original_path" => archive_path,
          "original_sha256" => original_archive_sha,
          "link_path" => normalized_path,
          "link_sha256" => sha256(normalized_path),
          "assembly_normalization" => normalized_info.fetch("assembly_objects"),
          "member_order" => normalized_info.fetch("members")
        }
        receipt["archives"] = archive_receipts.dup
        link_archives << normalized_path
      end

      partial_output = "#{output}.partial"
      command = build_link_command(linker: linker, output: partial_output, map: map,
                                   plan: plan, startup: startup, archives: link_archives,
                                   compiler_rt: compiler_rt, syslib: syslib)
      receipt["link_command"] = command
      run_command(command, transcript, label: "DEVELOP PS link")
      unless File.file?(partial_output) && File.size(partial_output).positive?
        raise LinkError, "linker reported success without producing a nonempty PS executable"
      end
      unless File.file?(map) && File.size(map).positive?
        raise LinkError, "linker reported success without producing the requested link map"
      end
      File.rename(partial_output, output)

      receipt.merge!(
        "status" => "linked-pending-independent-review",
        "stage" => options.fetch(:stage),
        "provenance_fingerprint_sha256" => provenance.fetch("fingerprint_sha256"),
        "manifest_sha256" => sha256(manifest_path),
        "stage_status" => { "path" => File.expand_path(options.fetch(:stage_status)),
                             "sha256" => stage_status_sha,
                             "original_source_input_count" => stage_status.fetch("staged_original_inputs").length },
        "link_plan" => plan,
        "startup" => receipt.fetch("startup"),
        "compiler_rt" => { "path" => compiler_rt, "sha256" => compiler_rt_record.fetch("sha256") },
        "sdk_libsys_s" => { "path" => syslib, "sha256" => syslib_record.fetch("sha256") },
        "archives" => archive_receipts,
        "link_command" => command,
        "output" => { "path" => output, "sha256" => sha256(output) },
        "map" => { "path" => map, "sha256" => sha256(map) }
      )
    rescue StandardError => error
      FileUtils.rm_f(output)
      FileUtils.rm_f("#{output}.partial")
      transcript << "\n== link attempt stopped ==\n#{error.class}: #{error.message}\n"
      receipt.merge!(
        "status" => "failed",
        "failure" => error.message,
        "exit_status" => error.respond_to?(:exit_status) ? error.exit_status : nil,
        "map" => File.file?(map) ? { "path" => map, "sha256" => sha256(map) } : nil
      )
    ensure
      File.write(log, transcript.join)
      receipt["log"] = { "path" => log, "sha256" => sha256(log) }
      File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    end

    if receipt.fetch("status") == "linked-pending-independent-review"
      puts "linked DEVELOP PS; pending independent linker and guest review"
      0
    else
      warn "DEVELOP PS link failed; see #{log} and #{receipt_path}"
      1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on("--manifest PATH") { |value| options[:manifest] = value }
    parser.on("--source-root PATH") { |value| options[:source_root] = value }
    parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
    parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
    parser.on("--stage NAME") { |value| options[:stage] = value }
    parser.on("--provenance PATH") { |value| options[:provenance] = value }
    parser.on("--expected-provenance-fingerprint SHA256") do |value|
      options[:expected_provenance_fingerprint] = value
    end
    parser.on("--stage-status PATH") { |value| options[:stage_status] = value }
    parser.on("--approved-repair NAME") { |value| (options[:approved_repairs] ||= []) << value }
    parser.on("--approved-repair-dir PATH") { |value| options[:approved_repair_dir] = value }
    parser.on("--stage-dir PATH") { |value| options[:stage_dir] = value }
    parser.on("--startup-object PATH") { |value| options[:startup_object] = value }
    parser.on("--archive-dir PATH") { |value| options[:archive_dir] = value }
    parser.on("--linker PATH") { |value| options[:linker] = value }
    parser.on("--archiver PATH") { |value| options[:archiver] = value }
    parser.on("--ranlib PATH") { |value| options[:ranlib] = value }
    parser.on("--compiler-rt PATH") { |value| options[:compiler_rt] = value }
    parser.on("--syslib PATH") { |value| options[:syslib] = value }
    parser.on("--normalized-dir PATH") { |value| options[:normalized_dir] = value }
    parser.on("--output PATH") { |value| options[:output] = value }
    parser.on("--map PATH") { |value| options[:map] = value }
    parser.on("--log PATH") { |value| options[:log] = value }
    parser.on("--receipt PATH") { |value| options[:receipt] = value }
  end.parse!

  begin
    exit NextstepWindowServerLink.execute(options)
  rescue KeyError => error
    abort "missing link option or required manifest/provenance field: #{error.message}"
  end
end
