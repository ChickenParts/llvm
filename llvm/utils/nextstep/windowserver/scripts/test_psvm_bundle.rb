#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "stage_psvm_bundle"

bundle_script = File.expand_path("stage_psvm_bundle.rb", __dir__)
abort "PS.VM bundle staging helper is missing: #{bundle_script}" unless File.file?(bundle_script)

def write(path, contents)
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, contents)
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def fail_with(output, message)
  abort "#{message}:\n#{output}"
end

def fixture(root, name, bundle_script)
  base = File.join(root, name)
  allowed_root = File.join(base, "build")
  source_root = File.join(base, "source")
  stage_root = File.join(allowed_root, "staged-source")
  FileUtils.mkdir_p([allowed_root, source_root, stage_root,
                     File.join(allowed_root, "sdk"),
                     File.join(allowed_root, "shared-toolchain")])

  inputs = {
    "product/Makefile" => <<~MAKE,
      ROOT = ..
      LIBRARY = product
      STREAMKEY = 121201
      VERSION = 2000.6
      ifeq "$(STAGE)" "DEVELOP"
      VMFLAGS = -i - -S 600 -U 200 -N 60 -C 300 -T 50 -o 100000 -g 640 -G 640
      else
      VMFLAGS = EXPORT -i - -S 500 -U 300 -N 60 -C 300 -T 50 -o 175000 -g 640 -G 640
      endif
    MAKE
    "product/makevm.ps" => <<~PS,
      (registernames.ps) run
      (/SOURCES/errs.ps)run
      (/INIT/print.ps)run
      /dictname /CUSTOMDICTNAME/ def
      % VAX ONLY remove from the derived template
      % PRODUCT ONLY remove from the derived template
      (PS.VM build recipe fixture) pop
    PS
    "product/registernames.ps" => "(../postscript/postscriptnames.ps) run\n",
    "product/exec_copyright.ps" => "execdict /copyright (fixture) readonly put\n",
    "product/errs.ps" => "% pinned error definitions\n",
    "init/print.ps" => "% pinned print definitions\n",
    "postscript/postscriptnames.ps" => "% pinned package names\n"
  }
  inputs.each { |relative, contents| write(File.join(source_root, relative), contents) }

  tracked_inputs = inputs.to_h do |relative, _contents|
    [relative, sha256(File.join(source_root, relative))]
  end
  manifest = {
    "source_release" => "ps-45.8",
    "source_tree_sha256" => "a" * 64,
    "tracked_inputs" => tracked_inputs,
    "configured_profile" => {
      "makefile_config" => {
        "STAGE" => "DEVELOP", "OBJTAG" => "mc68020",
        "ISP" => "mc68020", "OS" => "mach"
      }
    },
    "psvm" => {
      "template" => "product/makevm.ps",
      "inputs" => inputs.keys
    }
  }
  manifest_path = File.join(base, "source-manifest.json")
  pinned_manifest_path = File.join(base, "pinned-manifest.json")
  manifest_bytes = JSON.pretty_generate(manifest) + "\n"
  write(manifest_path, manifest_bytes)
  write(pinned_manifest_path, manifest_bytes)

  inputs.each do |relative, _contents|
    write(File.join(stage_root, "psvm", relative), File.binread(File.join(source_root, relative)))
  end

  executable = File.join(allowed_root, "DEVELOP-mc68020", "PS")
  write(executable, "\x7fMach-O-fake-PS\x00fixture".b)
  File.chmod(0o755, executable)

  provenance_payload = {
    "receipt_version" => 1,
    "source" => {
      "root" => source_root,
      "manifest_sha256" => sha256(manifest_path)
    },
    "psvm_bundle" => {
      "script" => {
        "path" => bundle_script,
        "sha256" => sha256(bundle_script)
      }
    }
  }
  fingerprint = Digest::SHA256.hexdigest(JSON.generate(provenance_payload))
  provenance = provenance_payload.merge("fingerprint_sha256" => fingerprint)
  provenance_path = File.join(base, "provenance.json")
  write(provenance_path, JSON.pretty_generate(provenance) + "\n")

  link_receipt = {
    "stage" => "DEVELOP",
    "manifest_sha256" => sha256(manifest_path),
    "provenance_fingerprint_sha256" => fingerprint,
    "output" => { "path" => executable, "sha256" => sha256(executable) }
  }
  link_receipt_path = File.join(base, "PS.link.json")
  write(link_receipt_path, JSON.pretty_generate(link_receipt) + "\n")

  {
    allowed_root: allowed_root,
    source_root: source_root,
    stage_root: stage_root,
    manifest_path: manifest_path,
    pinned_manifest_path: pinned_manifest_path,
    provenance_path: provenance_path,
    fingerprint: fingerprint,
    executable: executable,
    link_receipt_path: link_receipt_path,
    inputs: inputs
  }
end

def invoke_bundle(bundle_script, fixture, destination)
  command = [
    RbConfig.ruby, bundle_script,
    "--source-root", fixture.fetch(:source_root),
    "--stage-dir", fixture.fetch(:stage_root),
    "--manifest", fixture.fetch(:manifest_path),
    "--pinned-manifest", fixture.fetch(:pinned_manifest_path),
    "--provenance", fixture.fetch(:provenance_path),
    "--expected-provenance-fingerprint", fixture.fetch(:fingerprint),
    "--ps", fixture.fetch(:executable),
    "--link-receipt", fixture.fetch(:link_receipt_path),
    "--destination", destination,
    "--allowed-output-root", fixture.fetch(:allowed_root),
    "--forbidden-root", fixture.fetch(:source_root),
    "--forbidden-root", File.join(fixture.fetch(:allowed_root), "sdk"),
    "--forbidden-root", File.join(fixture.fetch(:allowed_root), "shared-toolchain")
  ]
  output, status = Open3.capture2e(*command)
  [output, status]
end

Dir.mktmpdir("nextstep-windowserver-psvm-bundle-tests-") do |temporary_root|
  valid = fixture(temporary_root, "valid", bundle_script)
  destination = File.join(valid.fetch(:allowed_root), "psvm-bundle")
  output, status = invoke_bundle(bundle_script, valid, destination)
  fail_with(output, "valid PS.VM bundle fixture was rejected") unless status.success?

  transformed = File.read(File.join(destination, "DEVELOP-mc68020", "makevm.ps"))
  expected_template = <<~PS
    (registernames.ps) run
    (../product/errs.ps)run
    (../init/print.ps)run
    /dictname nextdict def
    (PS.VM build recipe fixture) pop
  PS
  abort "template transform differs from the original sed recipe" unless transformed == expected_template

  valid.fetch(:inputs).each do |relative, _contents|
    original = File.join(valid.fetch(:source_root), relative)
    staged = File.join(destination, relative)
    abort "bundle lost original relative input #{relative}" unless File.file?(staged)
    abort "bundle changed original input bytes #{relative}" unless sha256(original) == sha256(staged)
  end
  run_root = File.join(destination, "DEVELOP-mc68020")
  %w[PS registernames.ps exec_copyright.ps].each do |name|
    original = name == "PS" ? valid.fetch(:executable) :
      File.join(destination, "product", name)
    staged = File.join(run_root, name)
    abort "run directory omitted #{name}" unless File.file?(staged)
    abort "run directory changed #{name}" unless sha256(original) == sha256(staged)
  end
  abort "bundle PS lost its executable permission" unless
    File.stat(File.join(run_root, "PS")).mode & 0o111 == 0o111
  receipt = JSON.parse(File.read(File.join(destination, "bundle-receipt.json")))
  abort "bundle receipt claims guest acceptance" unless
    receipt.fetch("accepted") == false && receipt.fetch("status") == "staged-not-generated"
  abort "receipt records wrong run cwd" unless
    receipt.dig("guest_recipe", "cwd") == "DEVELOP-mc68020"
  abort "receipt records wrong DEVELOP VMFLAGS" unless
    receipt.dig("guest_recipe", "vmflags") ==
      %w[-i - -S 600 -U 200 -N 60 -C 300 -T 50 -o 100000 -g 640 -G 640]
  abort "receipt records wrong stream key/version" unless
    receipt.dig("guest_recipe", "stream_key") == "121201" &&
    receipt.dig("guest_recipe", "version") == "2000.6"
  expected_argv = [
    "./PS", "-i", "-", "-S", "600", "-U", "200", "-N", "60", "-C", "300",
    "-T", "50", "-o", "100000", "-g", "640", "-G", "640", "-K", "121201",
    "-V", "2000.6", "-e",
    "{(makevm.ps) run} stopped {handleerror abort} if (PS.VM.partial) makevm"
  ]
  abort "receipt does not record exact DEVELOP guest argv" unless
    receipt.dig("guest_recipe", "argv") == expected_argv
  abort "host staging created a PS.VM output" if File.exist?(File.join(run_root, "PS.VM.partial"))

  launcher_path = File.join(run_root, "generate-vm.sh")
  launcher = receipt.fetch("guest_launcher")
  abort "bundle omitted the exact-argv guest launcher" unless File.file?(launcher_path)
  abort "receipt records the wrong guest launcher path" unless
    launcher.fetch("path") == launcher_path
  abort "guest launcher hash differs from its receipt" unless
    launcher.fetch("sha256") == sha256(launcher_path)
  abort "guest launcher lost executable permission" unless
    File.stat(launcher_path).mode & 0o111 == 0o111
  abort "guest launcher status marker is not documented" unless
    launcher.fetch("status_marker") == "LLVM-NEXT-PSVM-STATUS"
  launcher_bytes = File.binread(launcher_path)
  abort "guest launcher uses dirname unavailable in the original guest shell" if
    launcher_bytes.include?("dirname")
  abort "guest launcher uses printf unavailable in the original guest shell" if
    launcher_bytes.include?("printf")
  abort "guest launcher changes cwd instead of using the recorded recipe directory" if
    launcher_bytes.include?("cd ")

  # Replace the staged M68k executable with a host-only fake. This exercises
  # shell quoting and launcher status handling without running target code.
  fake_ps = <<~RUBY
    #!/usr/bin/env ruby
    require "json"
    File.binwrite(ENV.fetch("PSVM_ARGV_LOG"), JSON.generate(ARGV))
    case ENV.fetch("PSVM_FAKE_MODE")
    when "success"
      File.binwrite("PS.VM.partial", "host fixture only\\n")
    when "missing-output"
      # Exit successfully without creating the requested VM.
    when "failure"
      exit 7
    else
      abort "unknown fake PS mode"
    end
  RUBY
  File.binwrite(File.join(run_root, "PS"), fake_ps)
  File.chmod(0o755, File.join(run_root, "PS"))

  argv_log = File.join(valid.fetch(:allowed_root), "captured-guest-argv.json")
  launcher_output, launcher_status = Open3.capture2e(
    { "PSVM_ARGV_LOG" => argv_log, "PSVM_FAKE_MODE" => "success" },
    "./generate-vm.sh", chdir: run_root
  )
  fail_with(launcher_output, "guest launcher failed with a host fake PS") unless launcher_status.success?
  abort "shell launcher changed guest argv bytes" unless
    JSON.parse(File.read(argv_log)) == expected_argv.drop(1)
  abort "successful launcher did not create its candidate output" unless
    File.file?(File.join(run_root, "PS.VM.partial"))
  abort "successful launcher claimed acceptance" unless
    launcher_output.include?("LLVM-NEXT-PSVM-STATUS: CANDIDATE_NOT_ACCEPTED")

  candidate_path = File.join(run_root, "PS.VM.partial")
  candidate_bytes = File.binread(candidate_path)
  blocked_argv_log = File.join(valid.fetch(:allowed_root), "blocked-guest-argv.json")
  launcher_output, launcher_status = Open3.capture2e(
    { "PSVM_ARGV_LOG" => blocked_argv_log, "PSVM_FAKE_MODE" => "failure" },
    "./generate-vm.sh", chdir: run_root
  )
  abort "guest launcher did not refuse to overwrite an existing candidate" if launcher_status.success?
  abort "existing candidate refusal did not emit its status marker" unless
    launcher_output.include?("LLVM-NEXT-PSVM-STATUS: FAILED_OUTPUT_EXISTS")
  abort "existing PS.VM.partial was modified" unless File.binread(candidate_path) == candidate_bytes
  abort "guest launcher invoked PS while an output candidate already existed" if
    File.exist?(blocked_argv_log)

  File.unlink(candidate_path)
  launcher_output, launcher_status = Open3.capture2e(
    { "PSVM_ARGV_LOG" => argv_log, "PSVM_FAKE_MODE" => "failure" },
    "./generate-vm.sh", chdir: run_root
  )
  abort "guest launcher did not preserve a nonzero PS status" unless launcher_status.exitstatus == 7
  abort "failed launcher did not emit its status marker" unless
    launcher_output.include?("LLVM-NEXT-PSVM-STATUS: FAILED_EXIT_7")
  abort "failed launcher created candidate output" if File.exist?(candidate_path)

  launcher_output, launcher_status = Open3.capture2e(
    { "PSVM_ARGV_LOG" => argv_log, "PSVM_FAKE_MODE" => "missing-output" },
    "./generate-vm.sh", chdir: run_root
  )
  abort "success without PS.VM.partial was accepted" if launcher_status.success?
  abort "missing-output launcher did not emit its status marker" unless
    launcher_output.include?("LLVM-NEXT-PSVM-STATUS: FAILED_MISSING_OUTPUT")
  abort "missing-output launcher claimed a candidate" if
    launcher_output.include?("CANDIDATE_NOT_ACCEPTED")
  abort "missing-output launcher left stale candidate output" if File.exist?(File.join(run_root, "PS.VM.partial"))

  receipt_directory = File.join(valid.fetch(:allowed_root), "receipt-collision")
  FileUtils.mkdir_p(receipt_directory)
  receipt_path = File.join(receipt_directory, "bundle-receipt.json")
  legacy_temporary_path = "#{receipt_path}.tmp-#{Process.pid}"
  outside_sentinel = File.join(temporary_root, "receipt-temp-target")
  sentinel_bytes = "preserve this pre-existing external file\n"
  File.binwrite(outside_sentinel, sentinel_bytes)
  File.symlink(outside_sentinel, legacy_temporary_path)
  NextstepWindowServerPSVMBundle.write_receipt!(receipt_directory, { "test" => "safe receipt" })
  abort "receipt temp collision modified the external target" unless
    File.binread(outside_sentinel) == sentinel_bytes
  abort "receipt temp collision removed its pre-existing symlink" unless
    File.symlink?(legacy_temporary_path) && File.readlink(legacy_temporary_path) == outside_sentinel
  abort "receipt temp collision left the receipt as a symlink" if File.symlink?(receipt_path)
  abort "receipt temp collision did not write the receipt" unless
    JSON.parse(File.read(receipt_path)) == { "test" => "safe receipt" }

  changed_source = fixture(temporary_root, "changed-source", bundle_script)
  source_to_change = File.join(changed_source.fetch(:source_root), "product/errs.ps")
  File.binwrite(source_to_change, File.binread(source_to_change) + "changed at the same path\n")
  changed_output = File.join(changed_source.fetch(:allowed_root), "bundle")
  output, status = invoke_bundle(bundle_script, changed_source, changed_output)
  abort "same-path source mutation was accepted" if status.success?
  abort "same-path source mutation failed for an unexpected reason: #{output}" unless
    output.include?("tracked psvm source hash changed")
  abort "rejected source mutation created a bundle" if File.exist?(changed_output)

  changed_manifest = fixture(temporary_root, "changed-manifest", bundle_script)
  manifest = JSON.parse(File.read(changed_manifest.fetch(:manifest_path)))
  manifest["source_release"] = "edited-at-the-same-path"
  write(changed_manifest.fetch(:manifest_path), JSON.pretty_generate(manifest) + "\n")
  changed_output = File.join(changed_manifest.fetch(:allowed_root), "bundle")
  output, status = invoke_bundle(bundle_script, changed_manifest, changed_output)
  abort "same-path manifest mutation was accepted" if status.success?
  abort "same-path manifest mutation failed for an unexpected reason: #{output}" unless
    output.include?("manifest differs from the pinned manifest")
  abort "rejected manifest mutation created a bundle" if File.exist?(changed_output)

  changed_provenance = fixture(temporary_root, "changed-provenance", bundle_script)
  provenance = JSON.parse(File.read(changed_provenance.fetch(:provenance_path)))
  provenance["source"]["root"] = "edited-at-the-same-path"
  write(changed_provenance.fetch(:provenance_path), JSON.pretty_generate(provenance) + "\n")
  changed_output = File.join(changed_provenance.fetch(:allowed_root), "bundle")
  output, status = invoke_bundle(bundle_script, changed_provenance, changed_output)
  abort "stale provenance payload was accepted" if status.success?
  abort "stale provenance failed for an unexpected reason: #{output}" unless
    output.include?("provenance payload fingerprint mismatch")
  abort "rejected provenance mutation created a bundle" if File.exist?(changed_output)

  changed_ps = fixture(temporary_root, "changed-ps", bundle_script)
  File.binwrite(changed_ps.fetch(:executable), "changed PS image at the same path\n")
  changed_output = File.join(changed_ps.fetch(:allowed_root), "bundle")
  output, status = invoke_bundle(bundle_script, changed_ps, changed_output)
  abort "linked PS mutation was accepted" if status.success?
  abort "linked PS mutation failed for an unexpected reason: #{output}" unless
    output.include?("linked PS hash differs from the link receipt")
  abort "rejected PS mutation created a bundle" if File.exist?(changed_output)

  symlinked = fixture(temporary_root, "symlink-output", bundle_script)
  symlink_destination = File.join(symlinked.fetch(:allowed_root), "source-link")
  File.symlink(symlinked.fetch(:source_root), symlink_destination)
  output, status = invoke_bundle(bundle_script, symlinked, File.join(symlink_destination, "bundle"))
  abort "symlinked output path was accepted" if status.success?
  abort "symlinked output path failed for an unexpected reason: #{output}" unless
    output.include?("destination traverses a symlink")
  abort "symlinked output was created" if File.exist?(File.join(symlinked.fetch(:source_root), "bundle"))

  escaped = fixture(temporary_root, "escaped-output", bundle_script)
  outside_destination = File.join(temporary_root, "outside-bundle")
  output, status = invoke_bundle(bundle_script, escaped, outside_destination)
  abort "output outside allowed root was accepted" if status.success?
  abort "escaped output failed for an unexpected reason: #{output}" unless
    output.include?("destination must be below")
  abort "escaped output directory was created" if File.exist?(outside_destination)
end

puts "PS.VM bundle tests pass: exact recipe/tree, launcher argv/status, and hashes; stale source, manifest, provenance, PS, symlink, and escaped output rejected"
