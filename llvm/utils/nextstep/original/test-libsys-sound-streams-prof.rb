#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
require 'fileutils'
require 'tmpdir'

manifest_path = File.join(__dir__, 'libsys-sound-streams-prof-manifest.json')
raise "missing sound/streams PROF manifest: #{manifest_path}" unless File.file?(manifest_path)

manifest = JSON.parse(File.read(manifest_path))
raise 'unexpected sound/streams PROF manifest format' unless
  manifest.fetch('format') == 'NeXT libsys sound/streams PROF pool manifest v1'

expected = {
  'sound' => {
    'source_subdir' => 'NeXTDSP/sound-33',
    'members' => %w[
      sounderror.c utilsound.c filesound.c editsound.c sounddriver.c
      accesssound.c convertsound.c performsound.c
    ],
    'profile_flags' => %w[-O -pg -Wall],
    'version_command' => 'vers_string -l sound',
    'version_member' => 'sound_vers.o',
    'source_compatibility_flags' => {
      'editsound.c' => ['-Wno-incompatible-pointer-types']
    },
    'source_adapters' => [
      { 'source' => 'snddriver_client.c', 'staged_path' => 'snddriver_client.c',
        'replacements' => [
          { 'match' => '((char *)data_ptr) += data_size*nread;',
            'replacement' => 'data_ptr = (char *)data_ptr + data_size*nread;',
            'expected_count' => 1 },
          { 'match' => '(pointer_t *) s_dmaout.data = data;',
            'replacement' => 's_dmaout.data = data;', 'expected_count' => 1 }
        ] }
    ],
    'staged_headers' => [],
    'sdk_inputs' => [
      { 'path' => 'usr/include/mach/mach_types.h',
        'sha256' => '91cad6e41e165191644b21b803d3fcae57f7097e7a3268e17e62655604532a60' },
      { 'path' => 'usr/include/mach/time_stamp.h',
        'sha256' => '52df361c4ef7dda02685b09bd6c1a685485687bc617426f40d0ec6c39cf10a53' }
    ],
    'compatibility_adapters' => [
      { 'source_sdk_path' => 'usr/include/mach/mach_types.h',
        'staged_path' => 'compat-include/kern/mach_types.h',
        'contents' => "#include <mach/mach_types.h>\n" },
      { 'source_sdk_path' => 'usr/include/mach/time_stamp.h',
        'staged_path' => 'compat-include/sys/time_stamp.h',
        'contents' => "#include <mach/time_stamp.h>\n" }
    ],
    'included_c_sources' => %w[
      snddriver_client.c upsamplecodec.c squelch.c compress.c resample.c
      downby2.c
    ],
    'not_members' => %w[
      snddriver_client.c upsamplecodec.c squelch.c compress.c resample.c
      downby2.c convertlod.c
    ]
  },
  'streams' => {
    'source_subdir' => 'NeXTMach/streams-21',
    'members' => %w[
      streams.c streams_internal.c indir_ops.c file_funcs.c ipc_funcs.c
      memory_funcs.c streams_doscan.c streams_doprnt.c globals.c
    ],
    'profile_flags' => %w[-O -pg -I. -Wall],
    'version_command' => 'vers_string -l libstreams_p.a',
    'version_member' => 'streams_vers.o',
    'source_compatibility_flags' => {},
    'source_adapters' => [],
    'staged_headers' => [
      { 'source_archive_path' => 'NeXTSrc/libc-34.1/usr.include/zone.h',
        'staged_path' => 'compat-include/zone.h' }
    ],
    'sdk_inputs' => [
      { 'path' => 'usr/include/mach/port.h',
        'sha256' => 'bc0233bdaf11f5b84497f58e46190a4ed46fbb9d8abf0df5fbe333e49159b226' }
    ],
    'compatibility_adapters' => [
      { 'source_sdk_path' => 'usr/include/mach/port.h',
        'staged_path' => 'compat-include/sys/port.h',
        'contents' => "#include <mach/port.h>\n" }
    ],
    'not_members' => []
  }
}

projects = manifest.fetch('projects')
raise 'manifest project set changed' unless projects.keys.sort == expected.keys.sort
archive_root = File.realpath(manifest.fetch('archive_root'))
raise 'manifest archive root is not the pinned NeXT source archive' unless
  archive_root == '/home/blanham/projects/NeXT/references/original-source'
expected.each do |name, contract|
  project = projects.fetch(name)
  contract.each do |key, value|
    actual = project.fetch(key)
    raise "#{name} #{key} mismatch: #{actual.inspect}" unless actual == value
  end
  raise "#{name} lacks recipe file fingerprints" if project.fetch('recipe_files').empty?
  raise "#{name} lacks input fingerprints" if project.fetch('inputs').empty?
  expected_external = case name
    when 'sound' then ['NeXTMach/mk-108.1/nextdev/snd_msgs.h',
                       'NeXTMach/mk-108.1/sys/time_stamp.h']
    when 'streams' then ['NeXTMach/mk-108.1/sys/port.h',
                         'NeXTSrc/libc-34.1/usr.include/zone.h']
                      end
  raise "#{name} external Mach header provenance changed" unless
    project.fetch('external_inputs').map { |input| input.fetch('path') } == expected_external
  raise "#{name} SDK input manifest changed" unless
    project.fetch('sdk_inputs') == contract.fetch('sdk_inputs')
  member_set = project.fetch('members')
  raise "#{name} member count changed" unless member_set.length == contract.fetch('members').length
  raise "#{name} includes a declared non-member" unless
    (member_set & project.fetch('not_members')).empty?
  root = File.realpath(File.join(archive_root, project.fetch('source_subdir')))
  project.fetch('inputs').each do |input|
    path = File.join(root, input.fetch('path'))
    raise "#{name} input hash mismatch: #{input.fetch('path')}" unless
      File.file?(path) && Digest::SHA256.file(path).hexdigest == input.fetch('sha256')
  end
  project.fetch('recipe_files').each do |recipe|
    path = File.join(archive_root, recipe.fetch('path'))
    raise "#{name} recipe hash mismatch: #{recipe.fetch('path')}" unless
      File.file?(path) && Digest::SHA256.file(path).hexdigest == recipe.fetch('sha256')
  end
  project.fetch('external_inputs').each do |input|
    path = File.join(archive_root, input.fetch('path'))
    raise "#{name} external input hash mismatch: #{input.fetch('path')}" unless
      File.file?(path) && Digest::SHA256.file(path).hexdigest == input.fetch('sha256')
  end
  sdk_root = '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31'
  project.fetch('sdk_inputs').each do |input|
    path = File.join(sdk_root, input.fetch('path'))
    raise "#{name} SDK input hash mismatch: #{input.fetch('path')}" unless
      File.file?(path) && Digest::SHA256.file(path).hexdigest == input.fetch('sha256')
  end
  if name == 'streams'
    zone_header = File.join(archive_root, 'NeXTSrc/libc-34.1/usr.include/zone.h')
    zone_input = project.fetch('external_inputs').find do |input|
      input.fetch('path') == 'NeXTSrc/libc-34.1/usr.include/zone.h'
    end
    raise 'streams private zone.h input hash mismatch' unless zone_input &&
      Digest::SHA256.file(zone_header).hexdigest == zone_input.fetch('sha256')
  end
  raise "#{name} SDK compatibility adapter mismatch" unless
    project.fetch('compatibility_adapters') == contract.fetch('compatibility_adapters')
  raise "#{name} added a text-included C file as an object member" unless
    (project.fetch('included_c_sources') & member_set).empty?
  raise "#{name} unexpectedly includes a DSP asset or test source" if
    project.fetch('inputs').any? { |input| input.fetch('path').match?(/\.(?:asm|snd)\z|test\.c\z/) }
end

helper_path = File.join(__dir__, 'build-libsys-sound-streams-prof.rb')
raise "missing sound/streams PROF helper: #{helper_path}" unless File.file?(helper_path)
require helper_path

sound_source = File.join(archive_root, 'NeXTDSP/sound-33/snddriver_client.c')
sound_original = File.binread(sound_source)
sound_adapted = LibsysSoundStreamsProf.apply_source_adapters(sound_original,
  projects.fetch('sound').fetch('source_adapters').first.fetch('replacements'),
  description: 'sound/snddriver_client.c test')
raise 'sound adapter left the unsupported pointer cast assignment' if
  sound_adapted.include?('((char *)data_ptr) += data_size*nread;')
raise 'sound adapter left the unsupported lvalue cast assignment' if
  sound_adapted.include?('(pointer_t *) s_dmaout.data = data;')
raise 'sound adapter lost pointer_t field assignment semantics' unless
  sound_adapted.include?('s_dmaout.data = data;')

sound_version = LibsysSoundStreamsProf.render_version_source(
  program: 'sound', project: 'sound-33', user: 'builder', date: 'Tue Oct 11 12:00:00 UTC 2026')
raise 'sound vers_string output does not preserve the archived -l sound invocation' unless
  sound_version == "static const char SGS_VERS[160] = \"@(#)LIBRARY:sound  PROJECT:sound-33  " \
                   "DEVELOPER:builder  BUILT:Tue Oct 11 12:00:00 UTC 2026\\n\";\n"
streams_version = LibsysSoundStreamsProf.render_version_source(
  program: 'libstreams_p.a', project: 'streams-21', user: 'builder',
  date: 'Tue Oct 11 12:00:00 UTC 2026')
raise 'streams vers_string output does not preserve the archived PROF product name' unless
  streams_version.include?('LIBRARY:libstreams_p.a  PROJECT:streams-21')

Dir.mktmpdir('next-libsys-prof-paths-', '/mnt/build/llvm') do |scratch|
  build_root = File.join(scratch, 'build')
  source_root = File.join(scratch, 'source')
  FileUtils.mkdir_p([build_root, source_root])
  accepted = File.join(build_root, 'sound/profile_obj')
  LibsysSoundStreamsProf.validate_output_path!(accepted, build_root: build_root,
                                                source_roots: [source_root])

  overlap_rejected = false
  begin
    LibsysSoundStreamsProf.validate_output_path!(File.join(source_root, 'profile_obj'),
      build_root: build_root, source_roots: [source_root])
  rescue LibsysSoundStreamsProf::Failure
    overlap_rejected = true
  end
  raise 'output path overlapping original source was accepted' unless overlap_rejected

  link = File.join(build_root, 'redirected')
  File.symlink(source_root, link)
  symlink_rejected = false
  begin
    LibsysSoundStreamsProf.validate_output_path!(File.join(link, 'profile_obj'),
      build_root: build_root, source_roots: [source_root])
  rescue LibsysSoundStreamsProf::Failure
    symlink_rejected = true
  end
  raise 'symlinked output path was accepted' unless symlink_rejected
end

puts 'original sound/streams PROF manifest membership tests passed'
