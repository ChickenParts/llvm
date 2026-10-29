#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require 'rubygems/package'
require_relative '../scripts/stage_psvm_bundle'

module NativeVM
  module_function
  def sha(path) = Digest::SHA256.file(path).hexdigest
  def inside(root, path) = path==root || path.start_with?(root+'/')
  def overlap(a,b) = inside(a,b) || inside(b,a)
  def safe(build, rel, directory=false)
    raise 'invalid output name' if rel.start_with?('/') || rel.split('/').any? { |p| %w[. ..].include?(p) }
    path=build
    parts=rel.split('/')
    parts.each_with_index do |p,i|
      path=File.join(path,p)
      next unless File.exist?(path) || File.symlink?(path)
      st=File.lstat(path)
      raise "output alias: #{path}" if st.symlink? || (st.file? && st.nlink>1)
      if i<parts.size-1 || directory
        raise "output parent is not a directory: #{path}" unless st.directory?
      else
        raise "output is not a regular file: #{path}" unless st.file?
      end
    end
    path
  end
  def write(c,rel,data)
    path=safe(c['build'],rel)
    FileUtils.mkdir_p(File.dirname(path)); File.binwrite(path,data)
    path
  end
  def owned_build?(build)
    path=safe(build,'bundle-receipt.json')
    return false unless File.file?(path)
    old=JSON.parse(File.read(path))
    old['format']=='next-native-psvm-bundle-v1' &&
      old.dig('archive','path')==build+'/nextvm.tar' &&
      old.fetch('inputs').is_a?(Hash) && !old['inputs'].empty? &&
      old['inputs'].all? { |p,h| p.is_a?(String) && p.start_with?('/') && !inside(build,p) && h.match?(/\A[0-9a-f]{64}\z/) }
  rescue StandardError
    false
  end
  def context(path)
    o=JSON.parse($native_vm_mode=='configure' ? path : File.read(path))
    raise 'unexpected configuration' unless o.keys.sort==%w[build clang sed server server_sha256 source_root tar].sort
    build=File.expand_path(o.fetch('build'))
    raise 'build must be a canonical private directory under /mnt/build/llvm' unless build.start_with?('/mnt/build/llvm/') && File.directory?(build) && File.realpath(build)==build
    # A genuine previous bundle establishes ownership of its safe receipt
    # paths even when the new configuration introduces an input overlap.
    # An arbitrary source directory without that record is never invalidated.
    validated_build=build if owned_build?(build)
    # Resolve prospective inputs before invalidating outputs: an overlap must
    # never unlink an original input, even if its current path is missing.
    prospective=%w[source_root server clang sed tar].to_h do |k|
      [k,NextstepWindowServerPSVMBundle.resolved_prospective_path(o.fetch(k))]
    end
    protected_inputs=prospective.values.flatten
    protected_source_roots=prospective.fetch('source_root')
    prospective.each do |k,(lexical,resolved)|
      raise "input/output overlap: #{k}" if overlap(build,resolved) || inside(build,lexical)
    end
    raise 'output overlaps helper source' if overlap(build,File.realpath(__dir__))
    validated_build=build
    if %w[bundle validate configure].include?($native_vm_mode)
      %w[bundle-receipt.json nextvm.tar acceptance.json].each { |rel| p=safe(build,rel); File.unlink(p) if File.file?(p) }
    end
    source=File.realpath(o.fetch('source_root'))
    raise 'source root must be canonical' unless File.directory?(source) && source==o['source_root']
    %w[server clang sed tar].each { |k| raise "missing #{k}" unless File.file?(o.fetch(k)) }
    raise 'invalid server pin' unless o.fetch('server_sha256').match?(/\A[0-9a-f]{64}\z/) && sha(o.fetch('server'))==o.fetch('server_sha256')
    manifest=File.join(__dir__,'inputs.json')
    m=JSON.parse(File.read(manifest))
    raise 'invalid manifest' unless m.fetch('format')=='next-native-psvm-inputs-v1' && m.fetch('inputs').size==70 && m.fetch('scripts').size==64 && m.fetch('scripts')==m.fetch('inputs').keys.grep(/\.ps$/).sort
    inputs=m.fetch('inputs').to_h do |rel,h|
      p=NextstepWindowServerPSVMBundle.checked_source_file(source,rel,'original VM input')
      raise "original input changed: #{rel}" unless sha(p)==h
      [p,h]
    end
    inputs[File.realpath(o['server'])]=o['server_sha256']
    recipe=NextstepWindowServerPSVMBundle.parse_develop_recipe!(source+'/product/Makefile')
    config=File.read(source+'/make-config').gsub("\\\n",' ')
    packages=config.match(/^PACKAGES\s*=\s*(.*)$/)[1].split
    names=packages.filter_map { |p| rel="#{p}/#{p}names.ps"; m['scripts'].include?(rel) ? '../'+rel : nil }
    raise 'original package recipe changed' unless packages==m.fetch('packages') && names==m.fetch('names')
    tools=%w[clang sed tar].to_h { |k| [File.realpath(o[k]),sha(o[k])] }
    helpers=[__FILE__,manifest,File.join(__dir__,'../scripts/stage_psvm_bundle.rb'),RbConfig.ruby].to_h { |p| [File.realpath(p),sha(p)] }
    o.merge('build'=>build,'inputs'=>inputs,'tools'=>tools,'helpers'=>helpers,'manifest'=>m,'recipe'=>recipe,'names'=>names)
  rescue StandardError
    if validated_build && protected_inputs
      %w[bundle-receipt.json acceptance.json].each do |rel|
        begin
          p=safe(validated_build,rel)
          next if protected_inputs.include?(p)
          next if protected_source_roots.any? { |root| inside(root,p) }
          File.unlink(p) if File.file?(p)
        rescue StandardError
          # Unsafe aliases are never followed or removed.
        end
      end
    end
    raise
  end
  def stable!(c)
    %w[inputs tools helpers].each { |k| raise "#{k} changed during operation" unless c[k].all? { |p,h| File.file?(p) && sha(p)==h } }
  end
  def capture(argv, input=nil)
    out,err,status=Open3.capture3(*argv,**(input ? {stdin_data:input} : {}))
    raise "generator failed: #{argv.first}: #{err}" unless status.success?
    [out,err]
  end
  def launchers(c)
    flags=Shellwords.join(c['recipe']['vmflags']+['-K',c['recipe']['stream_key'],'-V',c['recipe']['version'],'-e','{(makevm.ps) run} stopped {handleerror abort} if (PS.VM) makevm'])
    common="#!/bin/sh\nPATH=/bin:/usr/bin:/usr/ucb:/etc\nexport PATH\nrm -f /private/tmp/native-vm-results.tar || exit 92\ncd /private/tmp/nextvm/source/DEVELOP-mc68020 || exit 90\n"
    generate=common+<<~SH
      echo VM_GENERATOR_RESULT=NOT_RUN > results.txt
      : > makevm.log
      echo VM_RESTORE_RESULT=NOT_RUN > restore-results.txt
      : > restore.log
      if [ -f PS.VM ] || [ -d PS.VM ]; then
        echo 'Refusing preexisting PS.VM'
        exit 91
      fi
      chmod 555 PS
      ./PS #{flags} > makevm.log 2>&1
      status=$?
      echo VM_GENERATOR_RESULT=$status > results.txt
      ls -l PS.VM >> results.txt 2>&1
      cat results.txt makevm.log
      sync
      exit "$status"
    SH
    restore=common+<<~'SH'
      echo VM_RESTORE_RESULT=NOT_RUN > restore-results.txt
      : > restore.log
      if [ ! -f PS.VM ] || [ ! -f results.txt ]; then
        echo 'Missing generated PS.VM or generation status'
        exit 91
      fi
      read generation_status < results.txt
      if [ "$generation_status" != VM_GENERATOR_RESULT=0 ]; then
        echo 'Refusing restore without successful generation'
        exit 91
      fi
      ./PS -e '1 2 add == (NEXT_NATIVE_VM_RESTORE_PASS) print flush quit' > restore.log 2>&1
      status=$?
      echo VM_RESTORE_RESULT=$status > restore-results.txt
      cat restore-results.txt restore.log
      sync
      cd /private/tmp || exit 92
      tar cf native-vm-results.tar nextvm
      export_status=$?
      if [ "$export_status" -ne 0 ]; then
        rm -f native-vm-results.tar
        exit "$export_status"
      fi
      sync
      echo NEXT_NATIVE_VM_COMPLETE
      exit "$status"
    SH
    {'generate.sh'=>generate,'restore.sh'=>restore}
  end
  def payload_paths(c)
    c['manifest']['scripts'].map { |p| 'source/'+p }+
      %w[registernames.ps makevm.ps exec_copyright.ps PS].map { |n| 'source/DEVELOP-mc68020/'+n }+
      %w[generate.sh restore.sh]
  end
  def commands(c)
    root=c['source_root']
    {'makevm'=>[c['sed'],'-e','s#/INIT/#../init/#g','-e','s#/CUSTOMDICTNAME/#nextdict#','-e','s#/SOURCES/#../product/#g','-e','/VAX ONLY/d','-e','/PRODUCT ONLY/d',root+'/product/makevm.ps'],
     'cpp'=>[c['clang'],'--target=m68k-next-nextstep','-E','-x','c',root+'/include/copyright.h','-DLINOTYPE=0','-DSTUTTER=1','-DBRIEF','-DSTAGE=DEVELOP','-DISP=isp_mc68020','-DOS=os_mach','-DPACKAGE_SPECS="package_specs.h"',"-I#{root}/device","-I#{root}/include",'-MD','-MF',c['build']+'/copyright.d'],
     'copyright_select'=>[c['sed'],'-n','-e','/^".*";/{','-e','p','-e','d','-e','}','-e','/^"/,/";/p'],
     'copyright_clean'=>[c['sed'],'-e','s/^"//','-e','s/";//'],
     'tar'=>[c['tar'],'--format=ustar','-cf',c['build']+'/nextvm.tar','-C',c['build']+'/payload','nextvm']}
  end
  def bundle(c)
    prefix='payload/nextvm/'
    c['manifest']['scripts'].each do |rel|
      p=safe(c['build'],prefix+'source/'+rel)
      FileUtils.mkdir_p(File.dirname(p)); FileUtils.cp(c['source_root']+'/'+rel,p,preserve:true)
    end
    base=prefix+'source/DEVELOP-mc68020/'
    registered="% registernames.ps\n% this is a derived file -- do not edit it\n"+c['names'].map { |n| "(#{n}) run\n" }.join(' ')+"\n"
    write(c,base+'registernames.ps',registered)
    sed=commands(c).fetch('makevm')
    write(c,base+'makevm.ps',capture(sed).first)
    dep=safe(c['build'],'copyright.d')
    cpp=commands(c).fetch('cpp')
    pp,err=capture(cpp); write(c,'copyright.pp',pp); write(c,'copyright.stderr',err)
    deps=Shellwords.split(File.read(dep).gsub("\\\n",' ').sub(/\A.*?:/,''))
    raise 'unpinned compiler dependency' unless !deps.empty? && deps.all? { |p| c['inputs'].key?(p) }
    select=commands(c).fetch('copyright_select')
    clean=commands(c).fetch('copyright_clean')
    copyright="% This is a derived file -- do not edit it\nexecdict /copyright ("+capture(clean,capture(select,pp).first).first+") readonly put\n"
    write(c,base+'exec_copyright.ps',copyright)
    %w[registernames.ps exec_copyright.ps].each { |n| raise "generated recipe output changed: #{n}" unless sha(c['build']+'/'+base+n)==c['manifest']['inputs'].fetch('product/'+n) }
    p=safe(c['build'],base+'PS'); FileUtils.cp(c['server'],p)
    launchers(c).each { |n,data| write(c,prefix+n,data) }
    paths=payload_paths(c)
    payload=paths.to_h { |rel| [rel,sha(c['build']+'/'+prefix+rel)] }
    actual=Dir.glob(c['build']+'/'+prefix+'**/*',File::FNM_DOTMATCH).reject { |p| File.directory?(p) }.map { |p| p.delete_prefix(c['build']+'/'+prefix) }.sort
    raise 'unexpected payload files' unless actual==paths.sort
    # Directory aliases must also be rejected before tar recursively traverses.
    Dir.glob(c['build']+'/'+prefix+'**/*',File::FNM_DOTMATCH).each { |p| next if %w[. ..].include?(File.basename(p)); safe(c['build'],p.delete_prefix(c['build']+'/'),File.directory?(p)) }
    archive=safe(c['build'],'nextvm.tar')
    tar=commands(c).fetch('tar')
    capture(tar); stable!(c)
    record={'format'=>'next-native-psvm-bundle-v1','runtime_status'=>'NOT_EXECUTED','configuration'=>c.slice('source_root','server','server_sha256','clang','sed','tar'),'inputs'=>c['inputs'],'tools'=>c['tools'],'helpers'=>c['helpers'],'commands'=>{'cpp'=>cpp,'makevm'=>sed,'copyright_select'=>select,'copyright_clean'=>clean,'tar'=>tar},'generator_outputs'=>%w[copyright.pp copyright.d copyright.stderr].to_h { |rel| [rel,sha(c['build']+'/'+rel)] },'compiler_dependencies'=>deps.to_h { |p| [p,c['inputs'].fetch(p)] },'payload'=>payload,'archive'=>{'path'=>archive,'sha256'=>sha(archive)},'guest_root'=>'/private/tmp/nextvm'}
    write(c,'bundle-receipt.json',JSON.pretty_generate(record)+"\n")
    puts 'Original native PS.VM bundle generated; target runtime not executed'
  end
  def check(c)
    path=safe(c['build'],'bundle-receipt.json')
    r=JSON.parse(File.read(path))
    raise 'invalid bundle receipt' unless r['format']=='next-native-psvm-bundle-v1' && r['runtime_status']=='NOT_EXECUTED' && r['configuration']==c.slice('source_root','server','server_sha256','clang','sed','tar')
    %w[inputs tools helpers].each { |k| raise "bundle #{k} identity changed" unless r.fetch(k)==c.fetch(k) }
    raise 'producing argv changed' unless r.fetch('commands')==commands(c)
    raise 'compiler dependency record changed' unless r.fetch('compiler_dependencies')==c['inputs'].select { |p,h| p.end_with?('.h') }
    outputs=r.fetch('generator_outputs')
    raise 'missing generator output identity' unless outputs.keys.sort==%w[copyright.d copyright.pp copyright.stderr]
    outputs.each { |rel,h| raise "generator output changed: #{rel}" unless sha(safe(c['build'],rel))==h }
    raise 'payload membership changed' unless r.fetch('payload').keys.sort==payload_paths(c).sort
    expected=c['manifest']['scripts'].to_h { |p| ['source/'+p,c['manifest']['inputs'].fetch(p)] }
    base='source/DEVELOP-mc68020/'
    expected[base+'PS']=c['server_sha256']
    %w[registernames.ps exec_copyright.ps].each { |n| expected[base+n]=c['manifest']['inputs'].fetch('product/'+n) }
    generated=NextstepWindowServerPSVMBundle.transform_makevm_template(File.binread(c['source_root']+'/product/makevm.ps')).first
    expected[base+'makevm.ps']=Digest::SHA256.hexdigest(generated)
    launchers(c).each { |p,data| expected[p]=Digest::SHA256.hexdigest(data) }
    raise 'payload differs from original recipe' unless r.fetch('payload')==expected
    r.fetch('payload').each { |rel,h| p=safe(c['build'],'payload/nextvm/'+rel); raise "payload changed: #{rel}" unless sha(p)==h }
    archive=safe(c['build'],'nextvm.tar')
    raise 'bundle archive changed' unless r.fetch('archive')=={'path'=>archive,'sha256'=>sha(archive)}
    stable!(c)
    r
  rescue StandardError
    %w[bundle-receipt.json acceptance.json].each { |rel| p=safe(c['build'],rel); File.unlink(p) if File.file?(p) }
    raise
  end
  def import(c,archive)
    receipt=safe(c['build'],'acceptance.json'); File.unlink(receipt) if File.file?(receipt)
    r=check(c)
    archive=File.realpath(archive)
    raise 'result archive overlaps output' if inside(c['build'],archive)
    before=sha(archive)
    extras=%w[makevm.log PS.VM results.txt restore.log restore-results.txt].map { |p| 'source/DEVELOP-mc68020/'+p }
    allowed=r.fetch('payload').keys+extras
    entries={}
    File.open(archive,'rb') do |f|
      Gem::Package::TarReader.new(f) do |tar|
        tar.each do |e|
          n=e.full_name
          next if n.end_with?('/') && e.header.size==0 && allowed.any? { |p| ('nextvm/'+p).start_with?(n) }
          raise "invalid tar member #{n}" unless e.file? && n.start_with?('nextvm/')
          n=n.delete_prefix('nextvm/')
          raise "unexpected/duplicate result member #{n}" unless allowed.include?(n) && !entries.key?(n)
          entries[n]=e.read
        end
      end
    end
    r.fetch('payload').each { |p,h| raise "guest payload changed: #{p}" unless Digest::SHA256.hexdigest(entries.fetch(p))==h }
    base='source/DEVELOP-mc68020/'
    raise 'guest generation failed' unless entries.fetch(base+'results.txt').lines.first=="VM_GENERATOR_RESULT=0\n"
    log=entries.fetch(base+'makevm.log')
    raise 'missing generation success markers' unless log.include?('Saving VM to file PS.VM') && log.include?('Done.') && log.include?('Exiting PS')
    raise 'guest restore failed' unless entries.fetch(base+'restore-results.txt')=="VM_RESTORE_RESULT=0\n"
    restore=entries.fetch(base+'restore.log')
    raise 'missing arithmetic/restore markers' unless restore.lines.include?("3\n") && restore.end_with?('NEXT_NATIVE_VM_RESTORE_PASS')
    vm=entries.fetch(base+'PS.VM'); raise 'empty generated VM' if vm.empty?
    check(c); raise 'result archive changed during import' unless before==sha(archive)
    extras.each { |p| write(c,'imported/'+File.basename(p),entries.fetch(p)) }
    result={'format'=>'next-native-psvm-acceptance-v1','status'=>'PASS','bundle_sha256'=>sha(c['build']+'/bundle-receipt.json'),'result_archive'=>{'path'=>archive,'sha256'=>before},'vm'=>{'bytes'=>vm.bytesize,'sha256'=>Digest::SHA256.hexdigest(vm)},'scope'=>'Guest generation and arithmetic restore only; optional driver warnings retained; no rendering/server/client acceptance'}
    write(c,'acceptance.json',JSON.pretty_generate(result)+"\n")
    puts JSON.pretty_generate(result)
  end
end

if $PROGRAM_NAME==__FILE__
  begin
    mode,path,*args=ARGV
    raise 'usage: bundle.rb bundle|check|validate|import CONFIG [GUEST_TAR], or configure CONFIG_JSON' unless %w[bundle check validate import configure].include?(mode) && path && args.size==(mode=='import' ? 1 : 0)
    $native_vm_mode=mode
    c=NativeVM.context(path)
    case mode
    when 'bundle' then NativeVM.bundle(c)
    when 'check' then NativeVM.check(c); puts 'Native PS.VM bundle live identity verified'
    when 'validate' then puts 'Native PS.VM configuration and original inputs verified'
    when 'configure'
      NativeVM.write(c,'native-vm-config.json',JSON.pretty_generate(c.slice('build','source_root','server','server_sha256','clang','sed','tar'))+"\n")
      puts 'Native PS.VM configuration and original inputs verified'
    when 'import' then NativeVM.import(c,args[0])
    end
  rescue StandardError => e
    warn "native PS.VM: #{e.message}"
    exit 1
  end
end
