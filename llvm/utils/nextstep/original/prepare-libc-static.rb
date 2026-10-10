#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage narrowly guarded source and include compatibility for libc-34.1.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'

PINNED_SOURCES = {
  'compat-sys5/strtok.c' => '8b64850fe79b081f156610873b8b8c8da09e15c02dca99bad40d86e4d1b4fbb6',
  'net/getnetent.c' => '8dfed7439a54fc57f966337cf16aec148f3379f476572db70ec3186d5ea4d3ac',
  'net/ruserpass.c' => 'ab6d5abc6af9ff409ccd763f18638a95cb84b0944fdcbe07fa25e6f0c6ff1d8a',
  'rpc/get_myaddress.c' => 'caa565bb916ee03829b42fad9a4b1ce21cd15cd49a3324a088531d4104ae7167',
  'rpc/mcast_args.c' => 'c1fbec1896ac0213092413b66a7126b08ffc7aa80bf28619cd718bf174ce9b31',
  'rpc/svc_simple.c' => 'c10bedad0724d417ac177f8f72a6bfcca8f28e889842991a14ae065538a4f85f',
  'yp/yp_bind.c' => 'e2265bdf3b3d2b902f1481aad2298e47ff3a8914f0d8f4699ba82ddfca650a99',
  'yp/yp_master.c' => '120af396c30f913bbf7edc2198904192e62de517793b0c31a573a017f802be87',
  'gnu/fixdfsi.c' => 'a57ed58e5abf91ca1b2999f55dc1f488fdf19d64c2a95c42c0563398b87cf495',
  'gnu/fixunsdfsi.c' => 'f36e2f44ff1c57eeda153f016390e23bba8612086136c89f8460be56065f3901'
}.freeze

SDK_HEADER_ALIASES = {
  'sys/time_stamp.h' => 'mach/time_stamp.h',
  'machine/vm_types.h' => 'mach/machine/vm_types.h',
  'machine/boolean.h' => 'mach/machine/boolean.h',
  'machine/kern_return.h' => 'mach/machine/kern_return.h'
}.freeze

def replace_once(text, old, new, label)
  count = text.scan(old).length
  raise "#{label}: expected one guarded source fragment, found #{count}" unless count == 1

  text.sub(old, new)
end

def transform(relative, text)
  case relative
  when 'compat-sys5/strtok.c'
    replace_once(text, 'char *strtok(register char *s, register char *delim)',
                 'char *strtok(register char *s, register const char *delim)',
                 relative)
  when 'net/getnetent.c'
    replace_once(text, "char\t*any();\n", "static char *any();\n", relative)
  when 'net/ruserpass.c'
    text = replace_once(text, "extern void exit(int);\n", '', relative)
    text = replace_once(text,
                        "char\t*renvlook(), *getenv(), *getpass(), *getlogin(), *ttyname();\n",
                        "static char *renvlook();\nchar *getenv(), *getpass(), *getlogin(), *ttyname();\n",
                        relative)
    text = replace_once(text, "struct\tutmp *getutmp();\n",
                        "static struct utmp *getutmp();\n", relative)
    text = replace_once(text, "char *deblknot(), *deblkclr();\n",
                        "static char *deblknot(), *deblkclr();\n", relative)
    replace_once(text, "char *nbs8decrypt(), *nbs8encrypt();\n",
                 "static char *nbs8decrypt(), *nbs8encrypt();\n", relative)
  when 'rpc/get_myaddress.c', 'rpc/svc_simple.c'
    replace_once(text, "extern void exit(int);\n", '', relative)
  when 'rpc/mcast_args.c'
    replace_once(text, "#include \"clib.h\"\n", '', relative)
  when 'yp/yp_bind.c'
    names = %w[check_pmap_up check_binder_up talk2_pmap talk2_binder talk2_server
               get_binder_port check_binding newborn]
    names.each do |name|
      pattern = /^(bool|enum bind_status|void|struct dom_binding \*) (#{Regexp.escape(name)}\(\);)$/
      matches = text.scan(pattern).length
      raise "#{relative}: expected one prototype for #{name}, found #{matches}" unless matches == 1
      text = text.sub(pattern) { "static #{$1} #{$2}" }
    end
    replace_once(text, 'struct dom_binding *load_dom_binding();',
                 'static struct dom_binding *load_dom_binding();', relative)
  when 'yp/yp_master.c'
    %w[v1domaster v2domaster].each do |name|
      text = replace_once(text, "int #{name}();\n", "static int #{name}();\n", relative)
    end
    text
  when 'gnu/fixdfsi.c', 'gnu/fixunsdfsi.c'
    text = replace_once(text, 'fmove%.l fpcr,%0', 'fmovel fpc,%0', relative)
    fpcr_writes = relative == 'gnu/fixdfsi.c' ? 2 : 3
    old_write = 'fmove%.l %0,fpcr'
    count = text.scan(old_write).length
    raise "#{relative}: expected #{fpcr_writes} FPCR writes, found #{count}" unless count == fpcr_writes
    text = text.gsub(old_write, 'fmovel %0,fpc')
    text = replace_once(text,
                        'asm volatile  ("fmove%.l %1,%0" : "=d" (x) : "f" (a));',
                        'asm volatile  ("fmove.d %1,%%fp0\\n\\tfmove%.l %%fp0,%0" : "=d" (x) : "m" (a));',
                        relative)
    if relative == 'gnu/fixunsdfsi.c'
      text = replace_once(text,
                          'asm volatile  ("fmove%.l %1,%0" : "=d" (x) : "f" (b));',
                          'asm volatile  ("fmove.d %1,%%fp0\\n\\tfmove%.l %%fp0,%0" : "=d" (x) : "m" (b));',
                          relative)
    end
    text
  else
    raise "no guarded libc static adapter for #{relative}"
  end
end

def self_test!
  cases = {
    'compat-sys5/strtok.c' => [
      'char *strtok(register char *s, register char *delim)',
      'char *strtok(register char *s, register const char *delim)'
    ],
    'net/getnetent.c' => ["char\t*any();\n", "static char *any();\n"],
    'rpc/get_myaddress.c' => ["extern void exit(int);\n", ''],
    'yp/yp_master.c' => ["int v1domaster();\nint v2domaster();\n",
                         "static int v1domaster();\nstatic int v2domaster();\n"],
    'gnu/fixdfsi.c' => [
      "fmove%.l fpcr,%0\nfmove%.l %0,fpcr\nfmove%.l %0,fpcr\n" \
      'asm volatile  ("fmove%.l %1,%0" : "=d" (x) : "f" (a));',
      "fmovel fpc,%0\nfmovel %0,fpc\nfmovel %0,fpc\n" \
      'asm volatile  ("fmove.d %1,%%fp0\\n\\tfmove%.l %%fp0,%0" : "=d" (x) : "m" (a));'
    ],
    'gnu/fixunsdfsi.c' => [
      "fmove%.l fpcr,%0\nfmove%.l %0,fpcr\nfmove%.l %0,fpcr\nfmove%.l %0,fpcr\n" \
      "asm volatile  (\"fmove%.l %1,%0\" : \"=d\" (x) : \"f\" (a));\n" \
      "asm volatile  (\"fmove%.l %1,%0\" : \"=d\" (x) : \"f\" (b));",
      "fmovel fpc,%0\nfmovel %0,fpc\nfmovel %0,fpc\nfmovel %0,fpc\n" \
      "asm volatile  (\"fmove.d %1,%%fp0\\n\\tfmove%.l %%fp0,%0\" : \"=d\" (x) : \"m\" (a));\n" \
      "asm volatile  (\"fmove.d %1,%%fp0\\n\\tfmove%.l %%fp0,%0\" : \"=d\" (x) : \"m\" (b));"
    ]
  }
  cases.each do |name, (before, after)|
    actual = transform(name, before)
    raise "#{name}: adapter self-test mismatch" unless actual == after
  end
  begin
    transform('net/getnetent.c', "char *any();\nchar *any();\n")
  rescue RuntimeError
    return true
  end
  raise 'adapter accepted ambiguous duplicate input'
end

def stage(libc_root, output_dir)
  libc_root = File.realpath(libc_root)
  FileUtils.mkdir_p(output_dir)
  records = {}
  PINNED_SOURCES.each do |relative, expected_sha|
    source = File.join(libc_root, relative)
    raise "missing archived source #{source}" unless File.file?(source)
    input = File.binread(source)
    actual_sha = Digest::SHA256.hexdigest(input)
    raise "archived source changed: #{relative}: #{actual_sha}" unless actual_sha == expected_sha

    output = transform(relative, input)
    staged = File.join(output_dir, relative)
    FileUtils.mkdir_p(File.dirname(staged))
    File.binwrite(staged, output)
    records[relative] = { 'input_sha256' => actual_sha,
                         'output_sha256' => Digest::SHA256.hexdigest(output) }
  end

  shims = SDK_HEADER_ALIASES.to_h do |relative, sdk_include|
    content = "#include <#{sdk_include}>\n"
    shim = File.join(output_dir, relative)
    FileUtils.mkdir_p(File.dirname(shim))
    File.binwrite(shim, content)
    [relative, { 'content_sha256' => Digest::SHA256.hexdigest(content),
                 'maps_to' => sdk_include }]
  end
  File.binwrite(File.join(output_dir, 'inputs.json'),
                JSON.pretty_generate({ 'sources' => records,
                                       'shims' => shims }) + "\n")
  File.binwrite(File.join(output_dir, '.prepare-libc-static-fingerprint'),
                Digest::SHA256.hexdigest(records.to_json + shims.to_json) + "\n")
  puts "Staged guarded libc-34.1 C compatibility inputs in #{output_dir} (#{records.length} source units)"
end

options = {}
OptionParser.new do |parser|
  parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--self-test') { options[:self_test] = true }
end.parse!

if options[:self_test]
  self_test!
  puts 'libc static source adapter self-test passed'
else
  abort 'usage: prepare-libc-static.rb --libc-root PATH --output-dir PATH' unless
    options[:libc_root] && options[:output_dir]
  stage(options[:libc_root], options[:output_dir])
end
