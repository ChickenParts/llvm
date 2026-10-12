#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "optparse"
require "pathname"
require "shellwords"
require "tempfile"

module NextstepWindowServerPSVMBundle
  class BundleError < StandardError; end

  EXPECTED_DEVELOP_VMFLAGS = %w[
    -i - -S 600 -U 200 -N 60 -C 300 -T 50 -o 100000 -g 640 -G 640
  ].freeze

  module_function

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def sha256_bytes(bytes)
    Digest::SHA256.hexdigest(bytes)
  end

  def inside?(root, path)
    path == root || path.start_with?("#{root}#{File::SEPARATOR}")
  end

  def paths_overlap?(first, second)
    inside?(first, second) || inside?(second, first)
  end

  def resolved_prospective_path(path)
    lexical = File.expand_path(path)
    existing = lexical
    suffix = []
    until File.exist?(existing) || File.symlink?(existing)
      parent = File.dirname(existing)
      raise BundleError, "cannot resolve output path #{lexical}" if parent == existing

      suffix.unshift(File.basename(existing))
      existing = parent
    end
    resolved = File.realpath(existing)
    suffix.each { |component| resolved = File.join(resolved, component) }
    [lexical, resolved]
  end

  def checked_relative_path(relative, description)
    path = Pathname.new(relative)
    raise BundleError, "absolute #{description} path is forbidden: #{relative}" if path.absolute?
    if path.each_filename.any? { |part| part == ".." || part == "." }
      raise BundleError, "#{description} path traversal is forbidden: #{relative}"
    end
    path
  end

  def checked_source_file(root, relative, description)
    path = checked_relative_path(relative, description)
    candidate = File.join(root, path.to_s)
    resolved = File.realpath(candidate)
    unless inside?(root, resolved)
      raise BundleError, "#{description} escapes its pinned tree: #{relative} -> #{resolved}"
    end
    raise BundleError, "missing #{description}: #{candidate}" unless File.file?(resolved)

    resolved
  rescue Errno::ENOENT
    raise BundleError, "missing #{description}: #{candidate}"
  end

  def checked_output_file(root, relative)
    path = checked_relative_path(relative, "bundle output")
    output = File.join(root, path.to_s)
    cursor = root
    path.each_filename do |component|
      cursor = File.join(cursor, component)
      raise BundleError, "symlink in bundle output path: #{cursor}" if File.symlink?(cursor)
    end
    output
  end

  def checked_directory(path, description)
    resolved = File.realpath(path)
    raise BundleError, "#{description} is not a directory: #{path}" unless File.directory?(resolved)
    raise BundleError, "#{description} traverses a symlink: #{path}" unless File.expand_path(path) == resolved

    resolved
  rescue Errno::ENOENT
    raise BundleError, "#{description} is missing: #{path}"
  end

  def require_digest!(value, description)
    unless value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)
      raise BundleError, "#{description} is not a SHA256"
    end
    value
  end

  def require_hash!(path, expected, description)
    raise BundleError, "missing #{description}: #{path}" unless File.file?(path)
    actual = sha256(path)
    unless actual == expected
      raise BundleError, "#{description} hash mismatch: expected #{expected.inspect}, got #{actual} (#{path})"
    end
    actual
  end

  def parse_develop_recipe!(makefile_path)
    makefile = File.binread(makefile_path)
    lines = makefile.lines
    block_start = lines.index { |line| line.strip == 'ifeq "$(STAGE)" "DEVELOP"' }
    raise BundleError, "could not locate the original DEVELOP VMFLAGS block" unless block_start

    block_end = ((block_start + 1)...lines.length).find { |index| lines[index].strip == "else" }
    raise BundleError, "original DEVELOP VMFLAGS block has no else branch" unless block_end

    flag_line = lines[block_start...block_end].find { |line| line.match?(/^\s*VMFLAGS\s*=/) }
    raise BundleError, "could not read original DEVELOP VMFLAGS" unless flag_line
    flags_match = flag_line.match(/^\s*VMFLAGS\s*=\s*(.*?)\s*$/)
    raise BundleError, "could not parse original DEVELOP VMFLAGS" unless flags_match
    vmflags = Shellwords.split(flags_match[1])
    unless vmflags == EXPECTED_DEVELOP_VMFLAGS
      raise BundleError,
            "original DEVELOP VMFLAGS changed: expected #{EXPECTED_DEVELOP_VMFLAGS.inspect}, got #{vmflags.inspect}"
    end

    stream_key_line = lines.find { |line| line.match?(/^\s*STREAMKEY\s*=/) }
    version_line = lines.find { |line| line.match?(/^\s*VERSION\s*=/) }
    stream_key = stream_key_line&.match(/^\s*STREAMKEY\s*=\s*([0-9]+)\s*$/)&.[](1)
    version = version_line&.match(/^\s*VERSION\s*=\s*([0-9]+\.[0-9]+)\s*$/)&.[](1)
    raise BundleError, "could not read original STREAMKEY and VERSION" unless stream_key && version
    unless stream_key == "121201" && version == "2000.6"
      raise BundleError, "original STREAMKEY/VERSION changed: expected 121201/2000.6, got #{stream_key}/#{version}"
    end

    { "vmflags" => vmflags, "stream_key" => stream_key, "version" => version }
  end

  def transform_makevm_template(bytes)
    text = bytes.dup.force_encoding(Encoding::UTF_8)
    raise BundleError, "pinned makevm.ps is not valid UTF-8 text" unless text.valid_encoding?

    substitution_counts = {
      "/INIT/" => text.scan("/INIT/").length,
      "/SOURCES/" => text.scan("/SOURCES/").length,
      "/CUSTOMDICTNAME/" => text.scan("/CUSTOMDICTNAME/").length
    }
    substituted = text.gsub("/INIT/", "../init/")
                      .gsub("/SOURCES/", "../product/")
                      .gsub("/CUSTOMDICTNAME/", "nextdict")
    removed_lines = []
    output = substituted.lines.reject do |line|
      if line.include?("VAX ONLY") || line.include?("PRODUCT ONLY")
        removed_lines << line.chomp
        true
      else
        false
      end
    end.join
    [output.b, substitution_counts, removed_lines]
  end

  def render_guest_launcher(argv)
    unless argv.is_a?(Array) && argv.all? { |argument| argument.is_a?(String) } &&
           argv.first == "./PS" && argv.any? { |argument| argument.include?("PS.VM.partial") }
      raise BundleError, "cannot generate guest launcher from an invalid recipe argv"
    end

    command = argv.map { |argument| Shellwords.escape(argument) }.join(" ")
    <<~SH
      #!/bin/sh
      # Generated from the validated guest_recipe.argv in bundle-receipt.json.
      set -u

      case "$0" in
        */*) launcher_dir=${0%/*} ;;
        *) launcher_dir=. ;;
      esac
      if [ -z "$launcher_dir" ]; then
        launcher_dir=/
      fi
      CDPATH= cd "$launcher_dir" || {
        printf '%s\\n' 'LLVM-NEXT-PSVM-STATUS: FAILED_CANNOT_ENTER_BUNDLE'
        exit 125
      }

      if ! rm -f PS.VM.partial; then
        printf '%s\\n' 'LLVM-NEXT-PSVM-STATUS: FAILED_CANNOT_CLEAR_OUTPUT'
        exit 1
      fi

      printf '%s\\n' 'LLVM-NEXT-PSVM-STATUS: STARTED'
      #{command}
      ps_status=$?
      if [ "$ps_status" -ne 0 ]; then
        printf 'LLVM-NEXT-PSVM-STATUS: FAILED_EXIT_%s\\n' "$ps_status"
        exit "$ps_status"
      fi

      if [ ! -f PS.VM.partial ]; then
        printf '%s\\n' 'LLVM-NEXT-PSVM-STATUS: FAILED_MISSING_OUTPUT'
        exit 1
      fi

      printf '%s\\n' 'LLVM-NEXT-PSVM-STATUS: CANDIDATE_NOT_ACCEPTED'
      exit 0
    SH
  end

  def validate_inputs!(options)
    source_root = checked_directory(options.fetch(:source_root), "original source root")
    stage_root = checked_directory(options.fetch(:stage_dir), "staged source root")
    allowed_root = checked_directory(options.fetch(:allowed_output_root), "allowed output root")
    destination_lexical, destination_resolved = resolved_prospective_path(options.fetch(:destination))
    if destination_lexical != destination_resolved
      raise BundleError, "destination traverses a symlink: #{destination_lexical}"
    end
    unless inside?(allowed_root, destination_resolved) && destination_resolved != allowed_root
      raise BundleError, "destination must be below #{allowed_root}: #{destination_resolved}"
    end

    forbidden_roots = [source_root, stage_root, *options.fetch(:forbidden_roots)].map do |root|
      File.realpath(root)
    rescue Errno::ENOENT
      raise BundleError, "forbidden input root is missing: #{root}"
    end
    forbidden_roots.each do |root|
      if paths_overlap?(root, destination_resolved)
        raise BundleError, "destination overlaps forbidden input: #{root}"
      end
    end

    manifest_path = File.realpath(options.fetch(:manifest))
    pinned_manifest_path = File.realpath(options.fetch(:pinned_manifest))
    provenance_path = File.realpath(options.fetch(:provenance))
    link_receipt_path = File.realpath(options.fetch(:link_receipt))
    manifest_bytes = File.binread(manifest_path)
    manifest = JSON.parse(manifest_bytes)
    pinned_manifest = JSON.parse(File.binread(pinned_manifest_path))
    manifest_sha = sha256_bytes(manifest_bytes)
    pinned_manifest_sha = sha256(pinned_manifest_path)
    unless manifest_sha == pinned_manifest_sha
      raise BundleError,
            "generated source manifest differs from the pinned manifest: #{manifest_sha} != #{pinned_manifest_sha}"
    end
    provenance = JSON.parse(File.binread(provenance_path))
    expected_fingerprint = require_digest!(options.fetch(:expected_fingerprint),
                                           "configure-time provenance fingerprint")
    recorded_fingerprint = provenance.fetch("fingerprint_sha256")
    provenance_payload = provenance.reject { |key, _value| key == "fingerprint_sha256" }
    computed_fingerprint = sha256_bytes(JSON.generate(provenance_payload))
    unless recorded_fingerprint == computed_fingerprint
      raise BundleError,
            "provenance payload fingerprint mismatch: recorded #{recorded_fingerprint.inspect}, computed #{computed_fingerprint}"
    end
    unless recorded_fingerprint == expected_fingerprint
      raise BundleError,
            "provenance fingerprint differs from configure-time pin: expected #{expected_fingerprint}, got #{recorded_fingerprint}"
    end
    unless provenance.dig("source", "manifest_sha256") == manifest_sha
      raise BundleError,
            "manifest hash differs from provenance: expected #{provenance.dig("source", "manifest_sha256").inspect}, got #{manifest_sha}"
    end
    unless provenance.dig("source", "root") == source_root
      raise BundleError, "provenance source root differs from configured source root"
    end

    script_record = provenance.dig("psvm_bundle", "script")
    raise BundleError, "provenance omits the PS.VM bundle staging script" unless script_record
    script_path = File.realpath(__FILE__)
    unless File.realpath(script_record.fetch("path")) == script_path
      raise BundleError, "provenance PS.VM bundle script path changed"
    end
    require_hash!(script_path, script_record.fetch("sha256"), "PS.VM bundle staging script")

    profile = manifest.fetch("configured_profile").fetch("makefile_config")
    unless profile.values_at("STAGE", "OBJTAG") == ["DEVELOP", "mc68020"]
      raise BundleError, "pinned manifest is not the original DEVELOP MC68020 profile"
    end
    psvm = manifest.fetch("psvm")
    inputs = psvm.fetch("inputs")
    raise BundleError, "PS.VM input list is empty" if inputs.empty?
    raise BundleError, "PS.VM input list contains duplicate paths" unless inputs.uniq == inputs
    template_relative = psvm.fetch("template")
    unless template_relative == "product/makevm.ps" && inputs.include?(template_relative)
      raise BundleError, "manifest does not pin product/makevm.ps as a PS.VM input"
    end
    %w[product/registernames.ps product/exec_copyright.ps].each do |required|
      raise BundleError, "manifest omits required run-directory input #{required}" unless inputs.include?(required)
    end

    tracked = manifest.fetch("tracked_inputs")
    input_records = inputs.map do |relative|
      expected_sha = require_digest!(tracked[relative], "tracked input hash for #{relative}")
      original_path = checked_source_file(source_root, relative, "pinned PS.VM input")
      original_sha = sha256(original_path)
      unless original_sha == expected_sha
        raise BundleError, "tracked psvm source hash changed: #{relative} expected #{expected_sha}, got #{original_sha}"
      end
      staged_relative = File.join("psvm", relative)
      staged_path = checked_source_file(stage_root, staged_relative, "staged PS.VM input")
      staged_sha = sha256(staged_path)
      unless staged_sha == expected_sha
        raise BundleError, "staged PS.VM input hash mismatch: #{relative} expected #{expected_sha}, got #{staged_sha}"
      end
      {
        "relative_path" => relative,
        "source_path" => original_path,
        "source_sha256" => original_sha,
        "staged_path" => staged_path,
        "staged_sha256" => staged_sha
      }
    end

    makefile_relative = "product/Makefile"
    raise BundleError, "manifest omits the product Makefile" unless inputs.include?(makefile_relative)
    makefile_record = input_records.find { |item| item.fetch("relative_path") == makefile_relative }
    recipe = parse_develop_recipe!(makefile_record.fetch("staged_path"))

    ps_path = File.expand_path(options.fetch(:ps))
    raise BundleError, "linked PS image is a symlink: #{ps_path}" if File.symlink?(ps_path)
    ps_real_path = File.realpath(ps_path)
    raise BundleError, "linked PS image is missing: #{ps_path}" unless File.file?(ps_real_path)
    raise BundleError, "linked PS image is not executable: #{ps_real_path}" unless File.executable?(ps_real_path)
    link_receipt = JSON.parse(File.binread(link_receipt_path))
    unless link_receipt.fetch("stage") == "DEVELOP"
      raise BundleError, "link receipt is not for the original DEVELOP image"
    end
    unless link_receipt.fetch("manifest_sha256") == manifest_sha
      raise BundleError, "PS link receipt manifest hash differs from the pinned manifest"
    end
    unless link_receipt.fetch("provenance_fingerprint_sha256") == expected_fingerprint
      raise BundleError, "PS link receipt provenance fingerprint differs from configure-time pin"
    end
    linked_output = link_receipt.fetch("output")
    unless File.expand_path(linked_output.fetch("path")) == ps_path
      raise BundleError, "linked PS path differs from the PS link receipt"
    end
    ps_sha = sha256(ps_real_path)
    unless ps_sha == linked_output.fetch("sha256")
      raise BundleError,
            "linked PS hash differs from the link receipt: expected #{linked_output.fetch("sha256")}, got #{ps_sha}"
    end

    output_root = destination_resolved
    protected_paths = [*forbidden_roots, manifest_path, pinned_manifest_path,
                       provenance_path, link_receipt_path, ps_real_path]
    protected_paths.each do |path|
      if paths_overlap?(path, output_root)
        raise BundleError, "destination overlaps protected input: #{path}"
      end
    end

    run_directory = "DEVELOP-#{profile.fetch("OBJTAG")}"
    expected_argv = [
      "./PS", *recipe.fetch("vmflags"), "-K", recipe.fetch("stream_key"),
      "-V", recipe.fetch("version"), "-e",
      "{(makevm.ps) run} stopped {handleerror abort} if (PS.VM.partial) makevm"
    ]
    {
      "source_root" => source_root,
      "stage_root" => stage_root,
      "destination" => destination_resolved,
      "manifest_path" => manifest_path,
      "manifest_sha256" => manifest_sha,
      "pinned_manifest_path" => pinned_manifest_path,
      "pinned_manifest_sha256" => pinned_manifest_sha,
      "provenance_path" => provenance_path,
      "provenance_sha256" => sha256(provenance_path),
      "provenance_fingerprint" => expected_fingerprint,
      "link_receipt_path" => link_receipt_path,
      "link_receipt_sha256" => sha256(link_receipt_path),
      "ps_path" => ps_real_path,
      "ps_sha256" => ps_sha,
      "inputs" => input_records,
      "template_relative" => template_relative,
      "template_path" => input_records.find do |item|
        item.fetch("relative_path") == template_relative
      end.fetch("staged_path"),
      "product_makefile_path" => makefile_record.fetch("staged_path"),
      "recipe" => recipe,
      "run_directory" => run_directory,
      "guest_argv" => expected_argv
    }
  rescue JSON::ParserError, KeyError => error
    raise BundleError, "invalid PS.VM staging input: #{error.message}"
  end

  def stage!(validated)
    destination = validated.fetch("destination")
    FileUtils.mkdir_p(destination)
    resolved_destination = File.realpath(destination)
    raise BundleError, "bundle destination resolved unexpectedly" unless resolved_destination == destination

    inputs = validated.fetch("inputs")
    input_records = []
    inputs.each do |item|
      relative = item.fetch("relative_path")
      output = checked_output_file(destination, relative)
      FileUtils.mkdir_p(File.dirname(output))
      bytes = File.binread(item.fetch("staged_path"))
      raise BundleError, "staged PS.VM input changed during copy: #{relative}" unless
        sha256_bytes(bytes) == item.fetch("staged_sha256")
      File.binwrite(output, bytes)
      output_sha = sha256(output)
      raise BundleError, "copied PS.VM input hash mismatch: #{relative}" unless
        output_sha == item.fetch("source_sha256")
      input_records << item.merge("bundle_path" => output, "bundle_sha256" => output_sha)
    end

    run_directory = validated.fetch("run_directory")
    run_files = {}
    {
      "PS" => validated.fetch("ps_path"),
      "registernames.ps" => File.join(destination, "product", "registernames.ps"),
      "exec_copyright.ps" => File.join(destination, "product", "exec_copyright.ps")
    }.each do |name, source|
      relative = File.join(run_directory, name)
      output = checked_output_file(destination, relative)
      FileUtils.mkdir_p(File.dirname(output))
      bytes = File.binread(source)
      File.binwrite(output, bytes)
      File.chmod(File.stat(source).mode & 0o777, output) if name == "PS"
      output_sha = sha256(output)
      expected_sha = name == "PS" ? validated.fetch("ps_sha256") : sha256(source)
      raise BundleError, "run-directory copy hash mismatch: #{name}" unless output_sha == expected_sha
      run_files[name] = {
        "path" => output,
        "sha256" => output_sha,
        "source_path" => source,
        "mode" => format("%04o", File.stat(output).mode & 0o777)
      }
    end

    template_bytes = File.binread(validated.fetch("template_path"))
    transformed, substitutions, removed_lines = transform_makevm_template(template_bytes)
    template_relative = File.join(run_directory, "makevm.ps")
    template_output = checked_output_file(destination, template_relative)
    FileUtils.mkdir_p(File.dirname(template_output))
    File.binwrite(template_output, transformed)
    template_sha = sha256(template_output)

    launcher_relative = File.join(run_directory, "generate-vm.sh")
    launcher_output = checked_output_file(destination, launcher_relative)
    launcher_bytes = render_guest_launcher(validated.fetch("guest_argv"))
    File.binwrite(launcher_output, launcher_bytes)
    File.chmod(0o755, launcher_output)
    launcher_sha = sha256(launcher_output)

    receipt = {
      "receipt_version" => 1,
      "status" => "staged-not-generated",
      "accepted" => false,
      "host_execution" => "not-run",
      "bundle_root" => destination,
      "source" => {
        "root" => validated.fetch("source_root"),
        "manifest" => {
          "path" => validated.fetch("manifest_path"),
          "sha256" => validated.fetch("manifest_sha256")
        },
        "pinned_manifest" => {
          "path" => validated.fetch("pinned_manifest_path"),
          "sha256" => validated.fetch("pinned_manifest_sha256")
        }
      },
      "provenance" => {
        "path" => validated.fetch("provenance_path"),
        "sha256" => validated.fetch("provenance_sha256"),
        "fingerprint_sha256" => validated.fetch("provenance_fingerprint")
      },
      "linked_executable" => {
        "source_path" => validated.fetch("ps_path"),
        "source_sha256" => validated.fetch("ps_sha256"),
        "bundle_path" => run_files.fetch("PS").fetch("path"),
        "bundle_sha256" => run_files.fetch("PS").fetch("sha256"),
        "link_receipt" => {
          "path" => validated.fetch("link_receipt_path"),
          "sha256" => validated.fetch("link_receipt_sha256")
        }
      },
      "psvm_inputs" => input_records,
      "makevm_template" => {
        "source_relative" => validated.fetch("template_relative"),
        "source_path" => validated.fetch("template_path"),
        "source_sha256" => sha256(validated.fetch("template_path")),
        "output_path" => template_output,
        "output_sha256" => template_sha,
        "substitutions" => {
          "original_sed_equivalent" => {
            "/INIT/" => "../init/",
            "/SOURCES/" => "../product/",
            "/CUSTOMDICTNAME/" => "nextdict"
          },
          "occurrence_counts" => substitutions,
          "deleted_line_patterns" => ["VAX ONLY", "PRODUCT ONLY"],
          "deleted_lines" => removed_lines
        }
      },
      "run_directory" => {
        "relative_path" => validated.fetch("run_directory"),
        "cwd" => validated.fetch("run_directory"),
        "files" => run_files
      },
      "guest_launcher" => {
        "path" => launcher_output,
        "sha256" => launcher_sha,
        "mode" => format("%04o", File.stat(launcher_output).mode & 0o777),
        "status_marker" => "LLVM-NEXT-PSVM-STATUS",
        "generated_from" => "guest_recipe.argv",
        "success_status" => "candidate-not-accepted; independent guest validation remains required"
      },
      "guest_recipe" => {
        "stage" => "DEVELOP",
        "vmflags" => validated.dig("recipe", "vmflags"),
        "stream_key" => validated.dig("recipe", "stream_key"),
        "version" => validated.dig("recipe", "version"),
        "cwd" => validated.fetch("run_directory"),
        "argv" => validated.fetch("guest_argv"),
        "output_relative_path" => "PS.VM.partial",
        "output_absolute_path" => File.join(destination, validated.fetch("run_directory"), "PS.VM.partial"),
        "execution_host" => "NeXTSTEP guest only; host staging does not execute the M68k PS image"
      }
    }
  end

  def write_receipt!(destination, receipt)
    receipt_path = checked_output_file(destination, "bundle-receipt.json")
    bytes = JSON.pretty_generate(receipt) + "\n"
    Tempfile.create([".bundle-receipt-", ".tmp"], destination) do |temporary_file|
      temporary_file.binmode
      temporary_file.write(bytes)
      temporary_file.flush
      temporary_file.fsync
      File.chmod(0o644, temporary_file.path)
      temporary_path = temporary_file.path
      temporary_file.close
      File.rename(temporary_path, receipt_path)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { forbidden_roots: [] }
  OptionParser.new do |parser|
    parser.on("--source-root PATH") { |value| options[:source_root] = value }
    parser.on("--stage-dir PATH") { |value| options[:stage_dir] = value }
    parser.on("--manifest PATH") { |value| options[:manifest] = value }
    parser.on("--pinned-manifest PATH") { |value| options[:pinned_manifest] = value }
    parser.on("--provenance PATH") { |value| options[:provenance] = value }
    parser.on("--expected-provenance-fingerprint SHA256") { |value| options[:expected_fingerprint] = value }
    parser.on("--ps PATH") { |value| options[:ps] = value }
    parser.on("--link-receipt PATH") { |value| options[:link_receipt] = value }
    parser.on("--destination PATH") { |value| options[:destination] = value }
    parser.on("--allowed-output-root PATH") { |value| options[:allowed_output_root] = value }
    parser.on("--forbidden-root PATH") { |value| options[:forbidden_roots] << value }
  end.parse!

  begin
    validated = NextstepWindowServerPSVMBundle.validate_inputs!(options)
    receipt = NextstepWindowServerPSVMBundle.stage!(validated)
    NextstepWindowServerPSVMBundle.write_receipt!(validated.fetch("destination"), receipt)
    puts "staged pinned DEVELOP PS.VM guest bundle at #{validated.fetch("destination")}; no target execution or acceptance"
  rescue NextstepWindowServerPSVMBundle::BundleError, Errno::EACCES, Errno::EISDIR => error
    warn "stage_psvm_bundle.rb: #{error.message}"
    exit 1
  end
end
