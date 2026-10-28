#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'shellwords'
require_relative '../rld-runtime/macho'

def sha(path) = Digest::SHA256.file(path).hexdigest

def validate_plan(path, sdk, linker)
  sdk = File.realpath(sdk)
  plan = JSON.parse(File.read(path))
  required = %w[archives format inputs linker_sha256 receipts startup]
  optional = %w[scope experimental_standard_jump_sources no_aliases]
  raise 'unexpected plan fields' unless (required - plan.keys).empty? && (plan.keys - required - optional).empty?
  raise 'invalid plan scope' if plan.key?("scope") && !plan["scope"].is_a?(String)
  raise 'invalid experimental source list' if plan.key?("experimental_standard_jump_sources") && (!plan["experimental_standard_jump_sources"].is_a?(Array) || !plan["experimental_standard_jump_sources"].all? { |s| s.is_a?(String) })
  raise 'aliases are forbidden' if plan.key?("no_aliases") && plan["no_aliases"] != true
  raise 'invalid plan format' unless plan.fetch('format') == 'next-original-rld-native-runtime-v1'
  startup = plan.fetch('startup'); archives = plan.fetch('archives'); inputs = plan.fetch('inputs'); receipts = plan.fetch('receipts')
  raise 'invalid membership' unless startup.is_a?(String) && archives.is_a?(Array) && !archives.empty? && archives.all? { |p| p.is_a?(String) } && inputs.is_a?(Hash) && receipts.is_a?(Hash)
  members = [startup, *archives]
  raise 'duplicate or unlisted inputs' unless members.uniq == members && inputs.keys.sort == members.sort
  raise 'linker mismatch' unless plan.fetch('linker_sha256') == sha(linker)
  (inputs.merge(receipts)).each do |p, expected|
    raise "invalid input path: #{p}" unless p.is_a?(String) && p.start_with?('/') && File.file?(p) && File.realpath(p) == p
    raise "invalid input hash: #{p}" unless expected.is_a?(String) && expected.match?(/\A[0-9a-f]{64}\z/) && sha(p) == expected
  end
  raise 'receipt overlaps input' unless (inputs.keys & receipts.keys).empty?
  members.each do |p|
    raise "SDK input forbidden: #{p}" if p == sdk || p.start_with?(sdk + '/')
  end
  # Reject copied SDK startup and fixed-VM import archives as well as their paths.
  %w[usr/lib/crt0.o usr/lib/libsys_s.a].each do |rel|
    sdk_file = File.join(sdk, rel)
    next unless File.file?(sdk_file)
    raise "SDK input forbidden: #{rel}" if inputs.values.include?(sha(sdk_file))
  end
  plan
end

def safe_output(path, build)
  root = File.realpath(build)
  parent = File.dirname(path)
  raise "unsafe output: #{path}" unless File.directory?(parent) && !File.symlink?(parent) && File.realpath(parent) == parent && parent.start_with?(root + '/') && !File.symlink?(path) && (!File.exist?(path) || File.file?(path))
end

def dependencies(text)
  Shellwords.split(text.gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |p| File.expand_path(p) }.uniq.sort
end

def symbols(tool, *args)
  out, err, status = Open3.capture3(tool, *args)
  raise "inspection failed: #{err}" unless status.success?
  out
end

def inspect_module(path, nm, readobj)
  image = NextstepRldRuntime.parse(path)
  raise 'module must be MH_OBJECT with symbol table' unless image.file_type == NextstepRldRuntime::MH_OBJECT && image.has_symtab
  text = NextstepRldRuntime.text_section(image)
  raise 'module text is not legacy RLD-compatible' unless text.flags.zero? && text.alignment_exponent >= 1
  raise 'module contains debug sections' if image.sections.any? { |s| s.name.start_with?('__debug') || (s.flags & NextstepRldRuntime::S_ATTR_DEBUG) != 0 }
  raise 'module uses unsupported RLD load commands' unless (image.load_commands - NextstepRldRuntime::LEGACY_RLD_LOAD_COMMANDS).empty?
  defs = symbols(nm, '--defined-only', '--extern-only', path)
  raise 'module lacks code definition' unless defs.lines.any? { |l| l.split.last(2) == ['T', '_rld_fixture_value'] }
  undefs = symbols(nm, '--undefined-only', path)
  raise 'module lacks undefined helper' unless undefs.lines.any? { |l| l.split.last == '_rld_fixture_helper' }
  relocs = symbols(readobj, '--relocations', '--expand-relocs', path)
  raise 'module lacks helper relocation' unless relocs.lines.any? { |l| l.include?('_rld_fixture_helper') }
  {'path'=>path, 'sha256'=>sha(path), 'text_flags'=>text.flags, 'text_alignment_exponent'=>text.alignment_exponent, 'helper_relocation'=>true}
end

def inspect_executable(path, nm)
  image = NextstepRldRuntime.parse(path)
  raise 'executable must be MH_EXECUTE with symbol table' unless image.file_type == NextstepRldRuntime::MH_EXECUTE && image.has_symtab
  raise 'fixed-VM load command forbidden' if image.has_fvmlib || !image.fvmlibs.empty?
  defs = symbols(nm, '--defined-only', '--extern-only', path).lines.map { |l| l.split.last(2) }
  %w[_rld_load_basefile _rld_load _rld_lookup _rld_unload_all _rld_fixture_helper].each do |name|
    raise "missing native code definition #{name}" unless defs.include?(['T', name])
  end
  {'path'=>path, 'sha256'=>sha(path), 'rld_symbols'=>'code', 'fixed_vm_commands'=>0}
end

begin
  mode = ARGV.shift
  case mode
  when '--check-plan'
    path, sdk, linker = ARGV; raise 'missing plan args' unless linker && ARGV.size == 3
    validate_plan(path, sdk, linker)
    puts 'native RLD link plan verified'
  when '--compile'
    build, object, compiler, *args = ARGV
    safe_output(object, build); safe_output(object+'.d', build); safe_output(object+'.json', build)
    File.unlink(object+'.json') if File.exist?(object+'.json')
    compiler_path = File.realpath(compiler); compiler_hash = sha(compiler_path)
    scan = args.dup; scan.delete_at(scan.index('-MD')); i=scan.index('-MF'); scan.slice!(i,2); i=scan.index('-o'); scan.slice!(i,2); scan[scan.index('-c')]='-M'
    out, err, status = Open3.capture3(compiler, *scan); raise "dependency scan failed: #{err}" unless status.success?
    deps = dependencies(out); raise 'empty dependencies' if deps.empty?
    inputs = deps.to_h { |p| [p, sha(p)] }
    raise 'compile failed' unless system(compiler, *args)
    raise 'compile dependencies changed' unless dependencies(File.read(object+'.d')) == deps && inputs.all? { |p,h| sha(p)==h } && sha(compiler_path)==compiler_hash
    record = {'compiler'=>{'path'=>compiler_path,'sha256'=>compiler_hash}, 'argv'=>[compiler,*args], 'inputs'=>inputs, 'object_sha256'=>sha(object), 'helper_sha256'=>sha(__FILE__)}
    File.write(object+'.json', JSON.pretty_generate(record)+"\n")
  when '--inspect-module'
    path, nm, readobj = ARGV; raise 'missing module args' unless readobj && ARGV.size == 3
    puts JSON.pretty_generate(inspect_module(path, nm, readobj))
  when '--inspect-executable'
    path, nm = ARGV; raise 'missing executable args' unless nm && ARGV.size == 2
    puts JSON.pretty_generate(inspect_executable(path, nm))
  when '--link'
    build, output, plan_path, sdk, linker, nm, readobj, caller, mod = ARGV
    raise 'missing link arguments' unless mod && ARGV.size == 9
    safe_output(output, build); safe_output(output+'.json', build)
    unlink_safe = true
    File.unlink(output+'.json') if File.exist?(output+'.json')
    File.unlink(output) if File.exist?(output)
    plan = validate_plan(plan_path, sdk, linker)
    root = File.realpath(build)
    raise "plan input overlaps output" if (plan.fetch("inputs").keys + plan.fetch("receipts").keys).any? { |p| p == root || p.start_with?(root + "/") }
    plan_hash = sha(plan_path); linker_hash = sha(linker)
    expected_sources = {File.join(root, "rld-native-runtime/rld-native.o")=>File.realpath(File.join(__dir__, "rld-native.c")), File.join(root, "rld-native-runtime/rld-module-reloc.o")=>File.realpath(File.join(__dir__, "../rld-runtime/rld-module-reloc.c"))}
    raise "unexpected object paths" unless [caller, mod] == expected_sources.keys
    inspector_tools = [nm, readobj].to_h { |tool| [File.realpath(tool), sha(tool)] }
    parser_path = File.realpath(File.join(__dir__, "../rld-runtime/macho.rb")); parser_hash = sha(parser_path)
    records = [caller, mod].to_h do |object|
      record = JSON.parse(File.read(object+'.json'))
      compiler = record.fetch("argv").first
      flags = ["--target=m68k-next-nextstep", "--sysroot=#{File.realpath(sdk)}", "-mcpu=M68040", "-msoft-float", "-std=gnu89", "-O0", "-fno-builtin", "-fno-pic", "-fno-stack-protector", "-fno-unwind-tables", "-fno-asynchronous-unwind-tables"]
      expected = [compiler, *flags, "-MD", "-MF", object+".d", "-c", expected_sources.fetch(object), "-o", object]
      raise "compile argv mismatch: #{object}" unless record.fetch("argv") == expected && File.realpath(compiler) == record.fetch("compiler").fetch("path")
      deps = dependencies(File.read(object+".d"))
      raise "compile dependency mismatch: #{object}" unless deps == record.fetch("inputs").keys.sort && deps.include?(expected_sources.fetch(object))
      raise "object changed: #{object}" unless record.fetch('object_sha256') == sha(object) && record.fetch('helper_sha256') == sha(__FILE__)
      raise "compiler changed: #{object}" unless sha(record.fetch('compiler').fetch('path')) == record.fetch('compiler').fetch('sha256')
      raise "compile input changed: #{object}" unless record.fetch('inputs').all? { |p,h| sha(p)==h }
      [object, record]
    end
    module_report = inspect_module(mod, nm, readobj)
    argv = [linker, '-arch', 'm68k', '-static', '-e', 'start', '-seglinkedit', '-segprot', '__LINKEDIT', 'rwx', 'r', '-o', output, plan.fetch('startup'), caller, *plan.fetch('archives')]
    raise 'native link failed' unless system(*argv)
    raise 'plan or linker changed during link' unless sha(plan_path)==plan_hash && sha(linker)==linker_hash && validate_plan(plan_path, sdk, linker)==plan
    records.each do |object, record|
      raise "object or compile inputs changed during link: #{object}" unless sha(object) == record.fetch("object_sha256") && sha(record.fetch("compiler").fetch("path")) == record.fetch("compiler").fetch("sha256") && record.fetch("inputs").all? { |p,h| sha(p)==h } && record.fetch("helper_sha256") == sha(__FILE__)
    end
    raise "inspector changed during link" unless inspector_tools.all? { |p,h| sha(p)==h } && sha(parser_path)==parser_hash
    executable_report = inspect_executable(output, nm)
    record = {'format'=>'next-original-rld-native-result-v1', 'plan'=>{'path'=>File.realpath(plan_path),'sha256'=>plan_hash}, 'linker'=>{'path'=>File.realpath(linker),'sha256'=>linker_hash}, 'argv'=>argv, 'inspectors'=>inspector_tools, 'parser'=>{'path'=>parser_path, 'sha256'=>parser_hash}, 'objects'=>records, 'module'=>module_report, 'executable'=>executable_report, 'plan_inputs'=>plan.fetch('inputs'), 'receipts'=>plan.fetch('receipts'), 'plan_metadata'=>plan.slice('scope', 'experimental_standard_jump_sources', 'no_aliases')}
    File.write(output+'.json', JSON.pretty_generate(record)+"\n")
  else
    raise 'invalid mode'
  end
rescue StandardError => e
  if defined?(unlink_safe) && unlink_safe
    [output, output+".json"].each { |p| File.unlink(p) if File.file?(p) && !File.symlink?(p) }
  end
  warn "native RLD: #{e.message}"
  exit 1
end
