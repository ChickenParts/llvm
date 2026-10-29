#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require_relative "approved_repair_metadata"

options = { approved_repairs: [] }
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
  parser.on("--psvm-bundle-script PATH") { |value| options[:psvm_bundle_script] = value }
  parser.on("--stage-script PATH") { |value| options[:stage_script] = value }
  parser.on("--link-script PATH") { |value| options[:link_script] = value }
  parser.on("--approved-repair NAME") { |value| options[:approved_repairs] << value }
  parser.on("--next31-image-profile DIR") { |value| options[:next31_image_profile] = value }
  parser.on("--next31-calibrated-color-profile DIR") { |value| options[:next31_color_profile] = value }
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

include_roots = {
  "original_public_headers" => public_include_root,
  "original_compiler_headers" => compiler_include_root,
  "kernel_headers" => kernel_root
}.to_h do |name, root|
  [name, { "root" => root, "tree_sha256" => tree_sha256(root) }]
end

startup_files = manifest.dig("startup_source_manifest", "files")
startup_object_sha = startup_files&.fetch("pscrt0.o", nil)
raise "manifest does not pin original pscrt0.o" unless startup_object_sha
startup_object = File.join(startup_root, "pscrt0.o")
raise "missing original PS startup object: #{startup_object}" unless File.file?(startup_object)
raise "original PS startup object differs from manifest" unless sha256(startup_object) == startup_object_sha

indirection = manifest.fetch("startup_indirection_manifest")
indirection_root = File.realpath(indirection.fetch("root"))
indirection_file = File.join(indirection_root, "IND_LIST")
raise "manifest does not pin original IND_LIST" unless
  indirection.dig("files", "IND_LIST") == sha256(indirection_file)

script_paths = {
  "stage" => File.realpath(options.fetch(:stage_script)),
  "product_link" => File.realpath(options.fetch(:link_script)),
  "psvm_bundle" => File.realpath(options.fetch(:psvm_bundle_script))
}
scripts = script_paths.to_h do |name, path|
  [name, { "path" => path, "sha256" => sha256(path) }]
end

repairs = options.fetch(:approved_repairs)
raise 'invalid approved repair selection' unless repairs.uniq == repairs && (repairs - %w[cacheimpl fontshow]).empty?
repair_inputs = repairs.to_h do |name|
  expected = APPROVED_WINDOWSERVER_REPAIRS.fetch(name)
  source = File.join(source_root, expected.fetch('source'))
  patch = File.join(__dir__, '..', 'approved-repairs', expected.fetch('patch'))
  raise "approved original source changed: #{name}" unless sha256(source) == expected.fetch('original_sha256')
  raise "approved patch changed: #{name}" unless sha256(patch) == expected.fetch('patch_sha256')
  [name, expected]
end
repair_helper = File.realpath(File.join(__dir__, 'approved_repairs.rb'))

payload = {

  "receipt_version" => 2,
  "approved_source_repairs" => { "profiles" => repair_inputs, "helper_sha256" => sha256(repair_helper), "metadata_sha256" => sha256(File.join(__dir__, "approved_repair_metadata.rb")) },
  "consumer_source_policy" => {
    "c_headers_assembly" => repairs.empty? ? "original bytes staged unchanged; no source adapters, diagnostics, or assembly translator" : "original bytes staged unchanged; selected approved C repairs compiled separately",
    "startup_object" => "original manifest-pinned pscrt0.o"
  },
  "source" => {
    "release" => manifest.fetch("source_release"),
    "root" => source_root,
    "tree_sha256" => manifest.fetch("source_tree_sha256"),
    "manifest_sha256" => sha256(manifest_path),
    "tracked_input_count" => manifest.fetch("tracked_inputs").size
  },
  "startup_source" => {
    "root" => startup_root,
    "pscrt0_object" => { "path" => startup_object, "sha256" => startup_object_sha },
    "makefile_sha256" => startup_files.fetch("Makefile"),
    "crt0_source_sha256" => startup_files.fetch("crt0.s"),
    "init_shlibs_source_sha256" => startup_files.fetch("init_shlibs.c"),
    "indirection_list" => {
      "path" => indirection_file,
      "sha256" => indirection.fetch("files").fetch("IND_LIST"),
      "recipe" => "original Makefile indr -n input; no generated startup source"
    }
  },
  "include_roots" => include_roots,
  "sdk" => {
    "root" => sdk_root,
    "tree_sha256" => tree_sha256(sdk_root),
    "link_inputs" => sdk_files
  },
  "scripts" => scripts,
  "compiler" => {
    "target" => target,
    "version" => command_output(clang, "--version").lines.first.strip,
    "tools" => tools,
    "compiler_rt" => { "path" => compiler_runtime_path,
                        "sha256" => sha256(compiler_runtime_path) }
  },
  "profile" => manifest.fetch("configured_profile")
}
if options[:next31_image_profile]
  dir = File.realpath(options[:next31_image_profile])
  helper = File.realpath(File.join(__dir__, '..', 'image-protocol', 'stage.rb'))
  command_output(RbConfig.ruby, helper, '--source-root', source_root, '--output-dir', dir, '--verify')
  payload['next31_image_profile'] = JSON.parse(File.read(File.join(dir, 'profile-receipt.json')))
  payload['consumer_source_policy']['c_headers_assembly'] = 'original bytes staged unchanged; explicit packed NeXT3.1 image protocol profile and selected approved C repairs compiled separately'
end
if options[:next31_color_profile]
  dir = File.realpath(options[:next31_color_profile])
  helper = File.realpath(File.join(__dir__, '..', 'calibrated-color', 'stage.rb'))
  command_output(RbConfig.ruby, helper, '--source-root', source_root, '--output-dir', dir, '--verify')
  payload['next31_color_profile'] = JSON.parse(File.read(File.join(dir, 'profile-receipt.json')))
  payload['consumer_source_policy']['c_headers_assembly'] = 'original bytes staged unchanged; explicit fixed calibrated-color profile and selected image/approved source profiles compiled separately'
end
fingerprint = Digest::SHA256.hexdigest(JSON.generate(payload))


receipt = payload.merge("fingerprint_sha256" => fingerprint)

output = File.expand_path(options.fetch(:output))
FileUtils.mkdir_p(File.dirname(output))
File.write(output, JSON.pretty_generate(receipt) + "\n")
puts fingerprint
