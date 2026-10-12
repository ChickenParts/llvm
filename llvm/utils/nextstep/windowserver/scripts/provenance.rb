#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"

options = {}
OptionParser.new do |parser|
  parser.on("--manifest PATH") { |value| options[:manifest] = value }
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--libc-source-root PATH") { |value| options[:libc_source_root] = value }
  parser.on("--kernel-root PATH") { |value| options[:kernel_root] = value }
  parser.on("--public-include-root PATH") { |value| options[:public_include_root] = value }
  parser.on("--compiler-include-root PATH") { |value| options[:compiler_include_root] = value }
  parser.on("--sdk-root PATH") { |value| options[:sdk_root] = value }
  parser.on("--toolchain PATH") { |value| options[:toolchain] = value }
  parser.on("--source-adapters PATH") { |value| options[:source_adapters] = value }
  parser.on("--source-adapter-script PATH") { |value| options[:source_adapter_script] = value }
  parser.on("--assembly-translator-script PATH") { |value| options[:assembly_translator_script] = value }
  parser.on("--psvm-bundle-script PATH") { |value| options[:psvm_bundle_script] = value }
  parser.on("--stage-script PATH") { |value| options[:stage_script] = value }
  parser.on("--link-script PATH") { |value| options[:link_script] = value }
  parser.on("--startup-adapter-script PATH") { |value| options[:startup_adapter_script] = value }
  parser.on("--compat-pin PATH") { |value| options[:compat_pin] = value }
  parser.on("--compat-state PATH") { |value| options[:compat_state] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
end.parse!

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def tree_sha256(root)
  digest = Digest::SHA256.new
  Dir.glob(File.join(root, "**", "*"), File::FNM_DOTMATCH).sort.each do |path|
    next unless File.file?(path)
    digest << path.delete_prefix("#{root}/") << "\0" << sha256(path) << "\n"
  end
  digest.hexdigest
end

def command_output(*command)
  output, status = Open3.capture2e(*command)
  raise "command failed (#{status.exitstatus}): #{command.join(" ")}\n#{output}" unless status.success?
  output.strip
end

manifest_path = File.realpath(options.fetch(:manifest))
manifest = JSON.parse(File.read(manifest_path))
source_root = File.realpath(options.fetch(:source_root))
startup_root = File.realpath(options.fetch(:startup_root))
libc_source_root = File.realpath(options.fetch(:libc_source_root))
kernel_root = File.realpath(options.fetch(:kernel_root))
public_include_root = File.realpath(options.fetch(:public_include_root))
compiler_include_root = File.realpath(options.fetch(:compiler_include_root))
sdk_root = File.realpath(options.fetch(:sdk_root))
toolchain = File.realpath(options.fetch(:toolchain))

tool_names = %w[clang ld64.lld llvm-ar llvm-ranlib llvm-objdump]
tools = tool_names.to_h do |name|
  path = File.join(toolchain, "bin", name)
  raise "missing required toolchain input: #{path}" unless File.file?(path)
  [name, { "path" => path, "sha256" => sha256(path) }]
end

clang = tools.fetch("clang").fetch("path")
target = "m68k-next-nextstep"
compiler_runtime_path = command_output(clang, "--target=#{target}", "--rtlib=compiler-rt",
                                      "-print-libgcc-file-name")
raise "missing compiler-rt input: #{compiler_runtime_path}" unless File.file?(compiler_runtime_path)

sdk_files = %w[usr/lib/libsys_s.a].to_h do |relative|
  path = File.join(sdk_root, relative)
  raise "missing required SDK input: #{path}" unless File.file?(path)
  [relative, { "path" => path, "sha256" => sha256(path) }]
end
original_headers = {
  "mach.h" => File.join(public_include_root, "mach.h"),
  "mach_extra.h" => File.join(public_include_root, "mach_extra.h"),
  "cthreads.h" => File.join(public_include_root, "cthreads.h"),
  "rld.h" => File.join(compiler_include_root, "rld.h")
}.to_h do |name, path|
  raise "missing required original compatibility header: #{path}" unless File.file?(path)
  [name, { "path" => path, "sha256" => sha256(path) }]
end
mach_aggregate_path = File.join(sdk_root, "usr/include/mach/mach.h")
raise "missing SDK public Mach aggregate header: #{mach_aggregate_path}" unless File.file?(mach_aggregate_path)
mach_adapter_path = File.expand_path("../adapters/mach.h", __dir__)
raise "missing WindowServer Mach compatibility adapter: #{mach_adapter_path}" unless File.file?(mach_adapter_path)
source_adapters_path = File.realpath(options.fetch(:source_adapters))
source_adapter_script_path = File.realpath(options.fetch(:source_adapter_script))
assembly_translator_script_path = File.realpath(options.fetch(:assembly_translator_script))
psvm_bundle_script_path = File.realpath(options.fetch(:psvm_bundle_script))
stage_script_path = File.realpath(options.fetch(:stage_script))
link_script_path = File.realpath(options.fetch(:link_script))
startup_adapter_script_path = File.realpath(options.fetch(:startup_adapter_script))
compat_pin_path = File.realpath(options.fetch(:compat_pin))
compat_pin = JSON.parse(File.read(compat_pin_path))
compat_source_path = File.realpath(File.join(libc_source_root, "libc", compat_pin.fetch("relative_path")))
compat_state_path = File.realpath(options.fetch(:compat_state))
unless sha256(compat_source_path) == compat_pin.fetch("sha256")
  raise "pinned libc compatibility source hash changed: #{compat_source_path}"
end
loader_path = File.join(sdk_root, "usr/include/mach-o/loader.h")
raise "missing relocated SDK loader header: #{loader_path}" unless File.file?(loader_path)

payload = {
  "receipt_version" => 1,
  "source" => {
    "release" => manifest.fetch("source_release"),
    "root" => source_root,
    "tree_sha256" => manifest.fetch("source_tree_sha256"),
    "manifest_sha256" => sha256(manifest_path),
    "tracked_input_count" => manifest.fetch("tracked_inputs").size
  },
  "startup_source" => {
    "root" => startup_root,
    "link_startup_object" => {
      "path" => File.join(startup_root, "pscrt0.o"),
      "sha256" => manifest.dig("startup_source_manifest", "files", "pscrt0.o")
    },
    "makefile_sha256" => manifest.dig("startup_source_manifest", "files", "Makefile"),
    "indr_n_install" => {
      "list_path" => File.join(
        manifest.dig("startup_indirection_manifest", "root"), "IND_LIST"
      ),
      "list_sha256" => manifest.dig("startup_indirection_manifest", "files", "IND_LIST"),
      "semantics" => "rename only matching external symbol names by prepending one underscore; -n suppresses alias-object creation"
    }
  },
  "legacy_mach_compatibility" => {
    "source_release" => compat_pin.fetch("release"),
    "source" => {
      "path" => compat_source_path,
      "sha256" => sha256(compat_source_path),
      "pinned_sha256" => compat_pin.fetch("sha256")
    },
    "pin" => { "path" => compat_pin_path, "sha256" => sha256(compat_pin_path) },
    "private_state_adapter" => {
      "path" => compat_state_path,
      "sha256" => sha256(compat_state_path),
      "symbol" => compat_pin.fetch("state_symbol"),
      "initial_value" => compat_pin.fetch("state_initial_value")
    },
    "startup_adapter" => {
      "path" => startup_adapter_script_path,
      "sha256" => sha256(startup_adapter_script_path),
      "startup_source_sha256" => manifest.dig("startup_source_manifest", "files", "crt0.s"),
      "init_shlibs_source_sha256" => manifest.dig("startup_source_manifest", "files", "init_shlibs.c"),
      "startup_object_source_sha256" => manifest.dig("startup_source_manifest", "files", "pscrt0.o"),
      "makefile_sha256" => manifest.dig("startup_source_manifest", "files", "Makefile")
    }
  },
  "kernel_headers" => {
    "root" => kernel_root,
    "release" => File.basename(kernel_root),
    "tree_sha256" => tree_sha256(kernel_root)
  },
  "original_compatibility_headers" => original_headers,
  "sdk" => {
    "root" => sdk_root,
    "tree_sha256" => tree_sha256(sdk_root),
    "link_inputs" => sdk_files,
    "relocated_loader_header" => {
      "path" => loader_path,
      "sha256" => sha256(loader_path)
    },
    "public_mach_aggregate_header" => {
      "path" => mach_aggregate_path,
      "sha256" => sha256(mach_aggregate_path)
    }
  },
  "output_only_adapters" => {
    "mach.h" => {
      "path" => mach_adapter_path,
      "sha256" => sha256(mach_adapter_path)
    },
    "source_patches" => {
      "path" => source_adapters_path,
      "sha256" => sha256(source_adapters_path)
    },
    "source_adapter_runner" => {
      "path" => source_adapter_script_path,
      "sha256" => sha256(source_adapter_script_path)
    },
    "assembly_translator" => {
      "path" => assembly_translator_script_path,
      "sha256" => sha256(assembly_translator_script_path)
    }
  },
  "staging" => {
    "stage_script" => {
      "path" => stage_script_path,
      "sha256" => sha256(stage_script_path)
    }
  },
  "product_link" => {
    "script" => {
      "path" => link_script_path,
      "sha256" => sha256(link_script_path)
    },
    "recipe" => "pinned original product/Makefile DEVELOP PS link"
  },
  "psvm_bundle" => {
    "script" => {
      "path" => psvm_bundle_script_path,
      "sha256" => sha256(psvm_bundle_script_path)
    }
  },
  "compiler" => {
    "target" => target,
    "version" => command_output(clang, "--version").lines.first.strip,
    "tools" => tools,
    "compiler_rt" => { "path" => compiler_runtime_path,
                        "sha256" => sha256(compiler_runtime_path) }
  },
  "profile" => manifest.fetch("configured_profile")
}
fingerprint = Digest::SHA256.hexdigest(JSON.generate(payload))
receipt = payload.merge("fingerprint_sha256" => fingerprint)

output = File.expand_path(options.fetch(:output))
FileUtils.mkdir_p(File.dirname(output))
File.write(output, JSON.pretty_generate(receipt) + "\n")
puts fingerprint
