#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Record original inputs and produced artifacts; guest execution is separate.
require 'digest'
require 'json'
require 'optparse'

options = {}
OptionParser.new do |p|
  %w[source-root sysroot work-dir toolchain].each do |name|
    p.on("--#{name} DIR") { |value| options[name] = File.realpath(value) }
  end
  p.on('--system-archive FILE', 'Record the explicit SDK libsys_s.a import archive') do |value|
    options['system-archive'] = File.realpath(value)
  end
  p.on('--clang FILE', 'Record the selected Clang executable') do |value|
    options['clang'] = File.expand_path(value)
  end
  p.on('--linker FILE', 'Record the selected ld64.lld executable') do |value|
    options['linker'] = File.expand_path(value)
  end
  p.on('--builtins FILE', 'Record the selected compiler-rt archive') do |value|
    options['builtins'] = File.realpath(value)
  end
end.parse!
abort 'source-root, sysroot, work-dir and toolchain are required' unless
  %w[source-root sysroot work-dir toolchain].all? { |name| options.key?(name) }
abort 'unexpected arguments' unless ARGV.empty?

work = options.fetch('work-dir')
allowed = File.realpath('/mnt/build/llvm')
within = lambda { |path, root| path == root || path.start_with?(root + '/') }
abort 'work-dir must be below /mnt/build/llvm' unless
  work != allowed && within.call(work, allowed)
%w[source-root sysroot toolchain].each do |name|
  input = options.fetch(name)
  abort "work-dir overlaps #{name}" if
    within.call(work, input) || within.call(input, work)
end
if options['system-archive']
  system_archive = options.fetch('system-archive')
  abort "system-archive is not a file: #{system_archive}" unless File.file?(system_archive)
  abort 'work-dir overlaps system-archive' if
    within.call(work, system_archive) || within.call(system_archive, work)
end
shared_source = '/mnt/build/llvm/metachicken-source'
if File.directory?(shared_source)
  shared_source = File.realpath(shared_source)
  abort 'work-dir overlaps shared LLVM source' if
    within.call(work, shared_source) || within.call(shared_source, work)
end

hashes = lambda do |paths|
  paths.select { |p| File.file?(p) }.sort.to_h do |path|
    [path, Digest::SHA256.file(path).hexdigest]
  end
end
source = hashes.call(Dir.glob(options.fetch('source-root') + '/**/*', File::FNM_DOTMATCH)
  .reject { |path| path.match?(%r{(?:\A|/)\.git(?:/|\z)}) })
sdk = options.fetch('sysroot')
inputs = { 'sources' => source,
           'sdk' => hashes.call(Dir.glob(sdk + '/usr/include/**/*') +
                               [sdk + '/usr/lib/crt0.o', sdk + '/usr/lib/libsys_s.a']) }
if options['system-archive']
  system_archive = options.fetch('system-archive')
  inputs['system_archive'] = {
    system_archive => Digest::SHA256.file(system_archive).hexdigest
  }
end
path = work + '/original-inputs.json'
abort 'refusing symlinked receipt' if File.symlink?(path)
if File.file?(path)
  previous = JSON.parse(File.read(path))
  previous_inputs = previous.fetch('inputs')
  # Schema 1 included Git bookkeeping. Remove only that known metadata when
  # comparing old receipts; archival source and SDK content still must match.
  previous_inputs['sources'] = previous_inputs.fetch('sources')
    .reject { |p, _hash| p.match?(%r{(?:\A|/)\.git(?:/|\z)}) }
  # The previous checkpoint recorded a direct MH_FVMLIB. The maintained
  # guest path now uses the SDK's host import archive instead; ignore only
  # that retired key while still checking source and SDK inputs below.
  previous_inputs.delete('system_library')
  previous_system_archive = previous_inputs.delete('system_archive')
  current_system_archive = inputs.delete('system_archive')
  abort 'original source or SDK inputs changed since the previous receipt' unless
    previous_inputs == inputs
  if previous_system_archive && previous_system_archive != current_system_archive
    abort 'the selected SDK system archive changed since the previous receipt'
  end
  inputs['system_archive'] = current_system_archive if current_system_archive
end
toolchain = options.fetch('toolchain')
tool_paths = [options.fetch('clang', toolchain + '/bin/clang'),
              toolchain + '/bin/clang',
              options.fetch('linker', toolchain + '/bin/ld64.lld'),
              toolchain + '/bin/llvm-ar', toolchain + '/bin/llvm-ranlib']
tool_paths << options.fetch('builtins') if options['builtins']
tool_paths.uniq!
(tool_paths + [sdk + '/usr/lib/crt0.o', sdk + '/usr/lib/libsys_s.a']).each do |input|
  abort "required input missing: #{input}" unless File.file?(input)
end
receipt = {
  schema: 3, inputs: inputs,
  toolchain: hashes.call(tool_paths),
  build_layer: hashes.call(Dir.glob(__dir__ + '/*') +
    [work + '/CMakeCache.txt', File.expand_path('../check-static.rb', __dir__)]),
  executables: hashes.call(Dir.glob(work + '/bin/*')),
  archives: hashes.call(Dir.glob(work + '/lib/*.a')),
  guest_execution: 'not checked by this target; see the separate guest acceptance receipt'
}
temporary = "#{path}.#{Process.pid}.tmp"
abort 'refusing symlinked temporary receipt' if File.symlink?(temporary)
File.write(temporary, JSON.pretty_generate(receipt) + "\n")
File.rename(temporary, path)
puts "Recorded #{source.size} source inputs, #{inputs.fetch('sdk').size} SDK inputs"
