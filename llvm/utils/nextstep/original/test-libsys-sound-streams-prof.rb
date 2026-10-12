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
    'source_adapters' => [
      { 'source' => 'file_funcs.c', 'staged_path' => 'file_funcs.c',
        'replacements' => [
          { 'match' => 'extern int write( int fd, void *buf, int size );',
            'replacement' => '#include <errno.h>', 'expected_count' => 1 }
        ] }
    ],
    'staged_headers' => [
      { 'source_archive_path' => 'NeXTSrc/libc-34.1/usr.include/zone.h',
        'staged_path' => 'compat-include/zone.h' }
    ],
    'sdk_inputs' => [
      { 'path' => 'usr/include/mach/port.h',
        'sha256' => 'bc0233bdaf11f5b84497f58e46190a4ed46fbb9d8abf0df5fbe333e49159b226' },
      { 'path' => 'usr/include/ansi/errno.h',
        'sha256' => 'f69fa4092529096f568c3c1b2fdf57c8baee0c29df049e20ba594fa7562d4211' },
      { 'path' => 'usr/include/ansi/standards.h',
        'sha256' => '8c1cfca9687b50a27553601f65646f2a9d04163d3eb6c9a288a05f363a015b67' },
      { 'path' => 'usr/include/bsd/sys/errno.h',
        'sha256' => '304f5328df39894649f6b9413d48aac97a4d0b10a4dc85a3eac60ab70a935037' }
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

project_options = {
  project: 'streams',
  stage_dir: { 'sound' => '/build/sound', 'streams' => '/build/streams' }
}
raise 'streams collector did not select its project-specific stage directory' unless
  LibsysSoundStreamsProf.project_option_path(project_options, :stage_dir) == '/build/streams'
{
  '/build/streams.c.obj' => 'streams.o',
  '/build/streams.c.o' => 'streams.o',
  '/build/streams_vers.c.obj' => 'streams_vers.o',
  '/build/handwritten.s.o' => 'handwritten.s.o'
}.each do |input, expected_member|
  actual_member = LibsysSoundStreamsProf.object_member_name(input)
  raise "CMake object member name mismatch: #{input} => #{actual_member}" unless
    actual_member == expected_member
end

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

streams_source = File.join(archive_root, 'NeXTMach/streams-21/file_funcs.c')
streams_original = File.binread(streams_source)
streams_adapted = LibsysSoundStreamsProf.apply_source_adapters(streams_original,
  projects.fetch('streams').fetch('source_adapters').first.fetch('replacements'),
  description: 'streams/file_funcs.c test')
raise 'streams adapter retained the conflicting write prototype' if
  streams_adapted.include?('extern int write( int fd, void *buf, int size );')
raise 'streams adapter did not include the original errno interface' unless
  streams_adapted.include?('#include <errno.h>')
raise 'streams adapter changed the original write call' unless
  streams_adapted.include?('return write(fi->fd, s->buf_base, s->buf_size - s->buf_left);')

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

  streams_stage = File.join(build_root, 'streams-stage')
  LibsysSoundStreamsProf.stage_project(
    manifest_path: manifest_path,
    project_name: 'streams',
    build_root: build_root,
    output_dir: streams_stage,
    overlay_root: File.expand_path('../../../../', __dir__))
  raise 'streams nested compatibility include was not staged' unless
    File.file?(File.join(streams_stage, 'compat-include/sys/port.h')) &&
    File.file?(File.join(streams_stage, 'compat-include/zone.h'))
  staged_file_funcs = File.binread(File.join(streams_stage, 'file_funcs.c'))
  raise 'streams member source adapter did not stage the errno interface' unless
    staged_file_funcs.include?('#include <errno.h>') &&
    !staged_file_funcs.include?('extern int write( int fd, void *buf, int size );')
  staged_receipt = JSON.parse(File.read(File.join(streams_stage,
    'source-stage-receipt.json')))
  LibsysSoundStreamsProf.validate_stage_receipt!(staged_receipt,
    manifest_path: manifest_path, project_name: 'streams',
    project: projects.fetch('streams'), archive_root: archive_root,
    source_root: File.join(archive_root,
      projects.fetch('streams').fetch('source_subdir')), stage_dir: streams_stage)
  raise 'streams member source adapter is missing from the receipt' unless
    staged_receipt.fetch('staged_source_adapters').map { |adapter| adapter.fetch('source') } ==
      ['file_funcs.c']
  staged_member = staged_receipt.fetch('staged_members').find do |member|
    member.fetch('source') == 'file_funcs.c'
  end
  raise 'streams adapted member receipt has a stale staged hash or missing adapter' unless
    staged_member &&
      staged_member.fetch('staged_sha256') == Digest::SHA256.file(
        File.join(streams_stage, 'file_funcs.c')).hexdigest &&
      staged_member.fetch('adapter') == projects.fetch('streams').fetch('source_adapters').first

  stale_member_receipt = JSON.parse(JSON.generate(staged_receipt))
  stale_member_receipt.fetch('staged_members').first['staged_sha256'] = '0' * 64
  stale_receipt_rejected = false
  begin
    LibsysSoundStreamsProf.validate_stage_receipt!(stale_member_receipt,
      manifest_path: manifest_path, project_name: 'streams',
      project: projects.fetch('streams'), archive_root: archive_root,
      source_root: File.join(archive_root,
        projects.fetch('streams').fetch('source_subdir')), stage_dir: streams_stage)
  rescue LibsysSoundStreamsProf::Failure => error
    stale_receipt_rejected = error.message.include?('staged member receipt')
  end
  raise 'collector stage receipt accepted a stale member hash' unless stale_receipt_rejected

  stale_version_receipt = JSON.parse(JSON.generate(staged_receipt))
  stale_version_receipt.fetch('version')['source_sha256'] = '0' * 64
  stale_version_rejected = false
  begin
    LibsysSoundStreamsProf.validate_stage_receipt!(stale_version_receipt,
      manifest_path: manifest_path, project_name: 'streams',
      project: projects.fetch('streams'), archive_root: archive_root,
      source_root: File.join(archive_root,
        projects.fetch('streams').fetch('source_subdir')), stage_dir: streams_stage)
  rescue LibsysSoundStreamsProf::Failure => error
    stale_version_rejected = error.message.include?('version source receipt')
  end
  raise 'collector stage receipt accepted a stale version hash' unless stale_version_rejected

  pool_output = File.join(build_root, 'streams/profile_obj')
  File.write(File.join(streams_stage, 'source-stage-receipt.json'),
    JSON.pretty_generate(stale_member_receipt) + "\n")
  collection_rejected = false
  begin
    LibsysSoundStreamsProf.collect_project(
      manifest_path: manifest_path, project_name: 'streams',
      build_root: build_root, stage_dir: streams_stage, output_dir: pool_output,
      object_list: File.join(build_root, 'missing-objects.txt'),
      overlay_root: File.expand_path('../../../../', __dir__),
      compiler: '/missing/clang', compiler_target: 'm68k-unknown-nextstep',
      sysroot: '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31',
      optimization_level: '1', llvm_nm: '/missing/llvm-nm',
      llvm_objdump: '/missing/llvm-objdump')
  rescue LibsysSoundStreamsProf::Failure => error
    collection_rejected = error.message.include?('staged member receipt')
  end
  raise 'stale receipt was not rejected before pool collection' unless collection_rejected
  raise 'pool output directory was mutated before stage receipt validation' if
    File.exist?(pool_output)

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
