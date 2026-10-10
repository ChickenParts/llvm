#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build output-only original RPCGEN/MIG host tools and libc generated sources.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

OUTPUT_ROOT = '/mnt/build/llvm'
INPUT_MANIFEST = File.join(__dir__, 'libc-static-generated-inputs.txt')
RPC_C = %w[rpc_clntout.c rpc_cout.c rpc_hout.c rpc_main.c rpc_parse.c rpc_scan.c rpc_svcout.c rpc_util.c].freeze
RPC_H = %w[rpc_parse.h rpc_scan.h rpc_util.h].freeze
MIG_C = %w[parser.c lexxer.c mig.c error.c string.c type.c routine.c statement.c global.c header.c user.c server.c utils.c].freeze
MIG_H = %w[alloc.h error.h global.h lexxer.h mig_errors.h parser.h routine.h statement.h string.h type.h utils.h write.h].freeze
MACHINE_HEADERS = %w[features.h kern_return.h boolean.h simple_lock.h cthreads.h exception.h thread_status.h vm_param.h time_stamp.h syscall_sw.h junta.h vm_types.h].freeze

HOST_ERROR_C = <<~'C'.freeze
  #include <stdio.h>
  #include <stdarg.h>
  #include <string.h>
  #include "global.h"
  #include "error.h"
  extern int yylineno;
  extern char *yyinname;
  static char *program;
  int errors = 0;
  void fatal(char *format, ...)
  {
      va_list args;
      va_start(args, format);
      fprintf(stderr, "%s: fatal: ", program ? program : "mig");
      vfprintf(stderr, format, args);
      fputc('\n', stderr);
      va_end(args);
      exit(1);
  }
  void warn(char *format, ...)
  {
      va_list args;
      va_start(args, format);
      if (!BeQuiet && errors == 0) {
          fprintf(stderr, "\"%s\", line %d: warning: ", yyinname, yylineno - 1);
          vfprintf(stderr, format, args);
          fputc('\n', stderr);
      }
      va_end(args);
  }
  void error(char *format, ...)
  {
      va_list args;
      va_start(args, format);
      fprintf(stderr, "\"%s\", line %d: ", yyinname, yylineno - 1);
      vfprintf(stderr, format, args);
      fputc('\n', stderr);
      va_end(args);
      errors++;
  }
  char *unix_error_string(int error_number)
  {
      static char buffer[256];
      const char *message = error_number < 0 ? "strange errno" : strerror(error_number);
      (void)snprintf(buffer, sizeof(buffer), "%s (%d)", message, error_number);
      return buffer;
  }
  void set_program_name(char *name)
  {
      program = name;
  }
C

def check(condition, message)
  raise message unless condition
end

def replace_once(text, before, after, label)
  count = text.scan(Regexp.new(Regexp.escape(before))).length
  check(count == 1, "#{label}: expected one exact match, found #{count}")
  text.sub(before, after)
end

def replace_pattern_once(text, pattern, replacement, label)
  count = text.scan(pattern).length
  check(count == 1, "#{label}: expected one match, found #{count}")
  text.sub(pattern, replacement)
end

def manifest(source_root, mach_root, sysroot)
  roots = {
    'source' => File.realpath(source_root),
    'mach' => File.realpath(mach_root),
    'sdk' => File.realpath(sysroot)
  }
  File.readlines(INPUT_MANIFEST, chomp: true).filter_map do |line|
    next if line.empty? || line.start_with?('#')
    kind, relative, expected = line.split('|', 3)
    check(roots.key?(kind) && relative && expected&.match?(/\A[0-9a-f]{64}\z/),
          "invalid generated-source manifest entry: #{line.inspect}")
    path = File.expand_path(relative, roots.fetch(kind))
    check(path.start_with?(roots.fetch(kind) + File::SEPARATOR),
          "manifest path escapes its input root: #{relative}")
    check(File.file?(path), "missing original generated-source input: #{path}")
    actual = Digest::SHA256.file(path).hexdigest
    check(actual == expected, "pinned generated-source input changed: #{relative}: #{actual}")
    { 'root' => kind, 'path' => relative, 'sha256' => actual, '_path' => path }
  end
end

def run(argv, chdir: nil, stdin_data: nil)
  options = {}
  options[:chdir] = chdir if chdir
  stdout, stderr, status = Open3.capture3(*argv, **options, stdin_data: stdin_data)
  raise "command failed (#{status.exitstatus}): #{argv.join(' ')}\n#{stderr}\n#{stdout}" unless status.success?
  [stdout, stderr]
end

def identity(command)
  path = if command.include?(File::SEPARATOR)
           File.realpath(command)
         else
           stdout, = run(['which', command])
           stdout.strip
         end
  check(!path.empty? && File.file?(path), "cannot resolve host tool: #{command}")
  version, error = run([path, '--version'])
  { 'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest,
    'version' => (version.lines.first || error.lines.first || '').strip }
end

def write(path, data)
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, data)
end

def copy_sources(records, root, subdir, names, destination)
  names.each do |name|
    relative = "#{subdir}/#{name}"
    input = records.find { |record| record['root'] == 'source' && record['path'] == relative }
    check(input, "host tool source is not pinned: #{relative}")
    write(File.join(destination, name), File.binread(File.join(root, relative)))
  end
end

def adapt_mig(directory)
  path = File.join(directory, 'error.c')
  original = File.binread(path)
  check(Digest::SHA256.hexdigest(original) == '0c982acbe0ed0857b7edbfa194b21ce29f4d9685ed1e9aa6686cbd8664660b77',
        'MIG diagnostic adapter received unexpected error.c')
  write(path, HOST_ERROR_C)

  path = File.join(directory, 'lexxer.c')
  text = File.binread(path)
  write(path, replace_once(text, 'FILE *yyin ={stdin}, *yyout ={stdout};',
                           'FILE *yyin, *yyout;', 'MIG host stream globals'))

  path = File.join(directory, 'mig.c')
  text = File.binread(path)
  text = replace_once(text, "#include \"error.h\"\n#include \"lexxer.h\"",
                      "#include \"error.h\"\n#include <stdio.h>\n#include \"lexxer.h\"\nextern FILE *yyin, *yyout;",
                      'MIG host stream declarations')
  text = replace_once(text, "    set_program_name(\"mig\");\n    parseArgs(argc, argv);",
                      "    set_program_name(\"mig\");\n    yyin = stdin;\n    yyout = stdout;\n    parseArgs(argc, argv);",
                      'MIG host stream initialization')
  write(path, text)

  path = File.join(directory, 'error.h')
  text = File.binread(path)
  %w[fatal warn error].each do |name|
    text = replace_once(text, "extern void #{name}(/* char *format, ... */);",
                        "extern void #{name}(char *format, ...);", "MIG #{name} host prototype")
  end
  write(path, replace_once(text, '#include <stddef.h>	/* for errno */',
                           '#include <errno.h>	/* host adapter for errno */',
                           'MIG host errno include'))

  path = File.join(directory, 'utils.h')
  text = File.binread(path)
  text = replace_once(text,
                      "extern void WriteCopyType(/* FILE *file, ipc_type_t *it,\n\t\t\t     char *left, char *right, ... */);",
                      'extern void WriteCopyType(FILE *file, ipc_type_t *it, char *left, char *right, ...);',
                      'MIG WriteCopyType host prototype')
  text = replace_once(text,
                      "extern void WritePackMsgType(/* FILE *file, ipc_type_t *it,\n\t\t\t\tboolean_t dealloc, boolean_t longform,\n\t\t\t\tchar *left, char *right, ... */);",
                      'extern void WritePackMsgType(FILE *file, ipc_type_t *it, boolean_t dealloc, boolean_t longform, char *left, char *right, ...);',
                      'MIG WritePackMsgType host prototype')
  write(path, text)

  path = File.join(directory, 'utils.c')
  text = File.binread(path)
  text = replace_once(text, '#include <varargs.h>', '#include <stdarg.h>', 'MIG stdarg header')
  helper = <<~'C'

    static void host_vfprintf(FILE *file, const char *format, va_list arguments)
    {
        va_list copy;
        va_copy(copy, arguments);
        (void)vfprintf(file, format, copy);
        va_end(copy);
    }
  C
  anchor = "}\n\n/*ARGSUSED*/\n/*VARARGS4*/\nvoid\nWriteCopyType"
  text = replace_once(text, anchor, "}\n#{helper}\n/*ARGSUSED*/\n/*VARARGS4*/\nvoid\nWriteCopyType",
                      'MIG va_list helper insertion')
  pattern = %r!/\*ARGSUSED\*/\n/\*VARARGS4\*/\nvoid\nWriteCopyType\(.*?\n\}\n(?=\nstatic void\nWritePackMsgTypeLong)!m
  replacement = <<~'C'
    void WriteCopyType(FILE *file, ipc_type_t *it, char *left, char *right, ...)
    {
        va_list pvar;
        va_start(pvar, right);
        if (it->itStruct) {
            fprintf(file, "\t"); host_vfprintf(file, left, pvar);
            fprintf(file, " = "); host_vfprintf(file, right, pvar);
            fprintf(file, ";\n");
        } else if (it->itString) {
    #if NeXT
            fprintf(file, "\t(void) strncpy(");
    #else
            fprintf(file, "\t(void) mig_strncpy(");
    #endif
            host_vfprintf(file, left, pvar); fprintf(file, ", ");
            host_vfprintf(file, right, pvar);
            fprintf(file, ", %d);\n\t", it->itTypeSize);
            host_vfprintf(file, left, pvar);
            fprintf(file, "[%d] = '\\\\0';\n", it->itTypeSize - 1);
        } else {
            fprintf(file, "\t{ typedef struct { char data[%d]; } *sp; * (sp) ", it->itTypeSize);
            host_vfprintf(file, left, pvar); fprintf(file, " = * (sp) ");
            host_vfprintf(file, right, pvar); fprintf(file, "; }\n");
        }
        va_end(pvar);
    }
  C
  text = replace_pattern_once(text, pattern, replacement, 'MIG WriteCopyType host body')
  formatter_count = text.scan(/_doprnt\(left, pvar, file\)/).length
  check(formatter_count == 13, "MIG formatter call count changed: #{formatter_count}")
  text = text.gsub('_doprnt(left, pvar, file)', 'host_vfprintf(file, left, pvar)')
  pattern = %r!/\*ARGSUSED\*/\n/\*VARARGS4\*/\nvoid\nWritePackMsgType\(.*?\n\}\s*\z!m
  replacement = <<~'C'
    void WritePackMsgType(FILE *file, ipc_type_t *it, boolean_t dealloc,
                          boolean_t longform, char *left, char *right, ...)
    {
        va_list pvar;
        va_start(pvar, right);
        fprintf(file, "#if\tUseStaticMsgType\n\t");
        host_vfprintf(file, left, pvar);
        fprintf(file, " = ");
        host_vfprintf(file, right, pvar);
        fprintf(file, ";\n#else\tUseStaticMsgType\n");
        if (longform)
            WritePackMsgTypeLong(file, it, dealloc, longform, left, pvar);
        else
            WritePackMsgTypeShort(file, it, dealloc, longform, left, pvar);
        fprintf(file, "#endif\tUseStaticMsgType\n");
        va_end(pvar);
    }
  C
  write(path, replace_pattern_once(text, pattern, replacement, 'MIG WritePackMsgType host body'))

  # MIG runs as a native host program but emits messages for the archived
  # 32-bit NeXT m68k ABI.  Make the target wire sizes explicit so LP64 host
  # pointer width and host structure layout cannot affect generated messages.
  path = File.join(directory, 'type.c')
  text = File.binread(path)
  write(path, replace_once(text, 'u_int bytes = sizeof(char *);',
                           'u_int bytes = 4;',
                           'MIG 32-bit NeXT out-of-line pointer wire size'))

  path = File.join(directory, 'routine.c')
  text = File.binread(path)
  text = replace_once(text, 'u_int size = sizeof(msg_header_t);',
                      'u_int size = 24;', 'MIG NeXT message-header wire size')
  text = replace_once(text, 'size += sizeof(msg_type_long_t);',
                      'size += 12;', 'MIG NeXT long message-type wire size')
  text = replace_once(text, 'size += sizeof(msg_type_t);',
                      'size += 4;', 'MIG NeXT short message-type wire size')
  write(path, text)
end

def build_rpcgen(records, source_root, output, cc)
  directory = File.join(output, 'host-tools/rpcgen-src')
  FileUtils.mkdir_p(directory)
  copy_sources(records, source_root, 'sgcmds-18/usr.bin/rpcgen', RPC_C + RPC_H, directory)
  path = File.join(directory, 'rpc_util.h')
  write(path, replace_once(File.binread(path), 'extern char *sprintf();',
                           'extern int sprintf(char *, const char *, ...);',
                           'rpcgen host sprintf declaration'))
  binary = File.join(output, 'host-tools/rpcgen')
  command = [cc, '-std=gnu89', '-fno-builtin', '-w', '-DNeXT_MOD',
             '-D__STRICT_BSD__', '-I', directory, '-o', binary] +
            RPC_C.map { |name| File.join(directory, name) }
  run(command)
  { 'path' => binary, 'sha256' => Digest::SHA256.file(binary).hexdigest,
    'command' => command,
    'source_hashes' => (RPC_C + RPC_H).to_h { |name| [name, Digest::SHA256.file(File.join(directory, name)).hexdigest] } }
end

def build_mig(records, source_root, sysroot, output, cc)
  directory = File.join(output, 'host-tools/mig-src')
  FileUtils.mkdir_p(directory)
  copy_sources(records, source_root, 'sgcmds-18/usr.bin/mig', MIG_C + MIG_H, directory)
  adapt_mig(directory)
  write(File.join(directory, 'host_yywrap.c'), "int yywrap(void) { return 1; }\n")

  includes = File.join(directory, 'host-include')
  sdk = File.join(sysroot, 'usr/include')
  sdk_error = File.join(sdk, 'mach/mach_error.h')
  header = replace_once(File.binread(sdk_error), '#import <mach/kern_return.h>',
                        '#include <mach/kern_return.h>', 'MIG host SDK mach_error adapter')
  write(File.join(includes, 'mach_error.h'), header)
  write(File.join(includes, 'errno.h'), "#include_next <errno.h>\n")
  {
    'sys/kern_return.h' => 'mach/kern_return.h',
    'sys/boolean.h' => 'mach/boolean.h',
    'sys/message.h' => 'mach/message.h'
  }.each { |name, target| write(File.join(includes, name), "#include <#{target}>\n") }
  MACHINE_HEADERS.each do |name|
    check(File.file?(File.join(sdk, 'mach/m68k', name)), "missing SDK M68k header: #{name}")
    write(File.join(includes, 'mach/machine', name), "#include <mach/m68k/#{name}>\n")
  end
  binary = File.join(output, 'host-tools/migcom')
  command = [cc, '-std=gnu89', '-fno-builtin', '-w', '-DNeXT=1', '-DNeXT_MOD',
             '-D__GNU__', '-D__ARCHITECTURE__="m68k"', '-I', includes,
             '-I', sdk, '-I', directory, '-o', binary] +
            MIG_C.map { |name| File.join(directory, name) } +
            [File.join(directory, 'host_yywrap.c')]
  run(command)
  adapter_hashes = (MIG_C + MIG_H + ['host_yywrap.c']).to_h do |name|
    [name, Digest::SHA256.file(File.join(directory, name)).hexdigest]
  end
  include_hashes = Dir.glob(File.join(includes, '**', '*')).select { |path| File.file?(path) }
                      .to_h { |path| [path.delete_prefix(includes + File::SEPARATOR),
                                    Digest::SHA256.file(path).hexdigest] }
  sdk_inputs = records.select { |record| record['root'] == 'sdk' }
                      .map { |record| record.reject { |key, _| key == '_path' } }
  { 'path' => binary, 'sha256' => Digest::SHA256.file(binary).hexdigest,
    'command' => command,
    'target_wire_layout' => {
      'architecture' => 'NeXT m68k 32-bit Mach IPC ABI',
      'pointer_size_bytes' => 4,
      'msg_header_size_bytes' => 24,
      'msg_type_size_bytes' => 4,
      'msg_type_long_size_bytes' => 12
    },
    'source_hashes' => (MIG_C + MIG_H).to_h { |name| [name, Digest::SHA256.file(File.join(directory, name)).hexdigest] },
    'adapter_hashes' => adapter_hashes,
    'host_include_hashes' => include_hashes,
    'sdk_header_inputs' => sdk_inputs }
end

def link_input(source, destination)
  FileUtils.mkdir_p(File.dirname(destination))
  FileUtils.rm_f(destination)
  File.symlink(source, destination)
end

def record_output(generated, key, path, command, metadata = {})
  check(File.file?(path), "generator did not write #{path}")
  generated[key] = { 'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest,
                     'command' => command }.merge(metadata)
end

def record_superseded_output(generated, producer, replacement)
  record = generated.fetch(producer)
  record['superseded_sha256'] = record.fetch('sha256')
  record['superseded_by'] = replacement
  record['sha256'] = Digest::SHA256.file(record.fetch('path')).hexdigest
end

def rpc_output(rpcgen, directory, args, key, generated)
  stdout, stderr = run([rpcgen, *args], chdir: directory)
  if (index = args.index('-o'))
    path = File.join(directory, args.fetch(index + 1))
    record_output(generated, key, path, [rpcgen, *args], 'stderr_sha256' => Digest::SHA256.hexdigest(stderr))
    nil
  else
    [stdout, stderr]
  end
end

def mig_output(migcom, cpp, source_root, mach_root, sysroot, directory,
               input, outputs, key, generated)
  include_dirs = [directory, File.join(source_root, 'libc-34.1/usr.include'),
                  mach_root, File.join(sysroot, 'usr/include')]
  cpp_command = [cpp, '-DNeXT=1'] + include_dirs.flat_map { |path| ['-I', path] } + [input]
  preprocessed, cpp_stderr = run(cpp_command, chdir: directory)
  mig_args = ['-q'] + outputs.flat_map { |kind, name| ["-" + kind, name] }
  stdout, stderr = run([migcom, *mig_args], chdir: directory, stdin_data: preprocessed)
  outputs.each do |_kind, name|
    path = File.join(directory, name)
    record_output(generated, "#{key}:#{name}", path, [migcom, *mig_args],
                  'cpp_command' => cpp_command,
                  'preprocessed_sha256' => Digest::SHA256.hexdigest(preprocessed),
                  'cpp_stderr_sha256' => Digest::SHA256.hexdigest(cpp_stderr),
                  'mig_stdout_sha256' => Digest::SHA256.hexdigest(stdout),
                  'mig_stderr_sha256' => Digest::SHA256.hexdigest(stderr))
  end
end

def generate_netinfo(source_root, mach_root, sysroot, output, rpcgen, migcom, cpp, generated)
  public = File.join(source_root, 'libc-34.1/usr.include/netinfo')
  directory = File.join(output, 'generated/netinfo')
  FileUtils.mkdir_p(directory)
  %w[ni_prot.x nibind_prot.x _lu_types.x lookup.defs].each do |name|
    link_input(File.join(public, name), File.join(directory, name))
  end
  { 'ni_prot.x' => 'ni_prot.h', 'nibind_prot.x' => 'nibind_prot.h' }.each do |input, header|
    rpc_output(rpcgen, directory, ['-h', input, '-o', header], "rpcgen -h #{input}", generated)
  end
  rpc_output(rpcgen, directory, ['-c', 'ni_prot.x', '-o', 'ni_prot_xdr.c'], 'rpcgen -c ni_prot.x', generated)
  raw, stderr = rpc_output(rpcgen, directory, ['-l', 'ni_prot.x'], 'rpcgen -l ni_prot.x', generated)
  pattern = /(static[ a-zA-Z0-9_]*);/
  substitutions = raw.scan(pattern).length
  output_text = raw.gsub(pattern) { "#{Regexp.last_match(1)} = { 0 };" }
  check(substitutions == 29, "original ni_prot_clnt.c sed substitution count changed: #{substitutions}")
  path = File.join(directory, 'ni_prot_clnt.c')
  write(path, output_text)
  record_output(generated, 'rpcgen -l ni_prot.x plus archived sed', path,
                [rpcgen, '-l', 'ni_prot.x', '| sed', 's,\\(static[ a-zA-Z0-9_]*\\);,\\1 = { 0 };,'],
                'rpcgen_stderr_sha256' => Digest::SHA256.hexdigest(stderr))
  rpc_output(rpcgen, directory, ['-c', 'nibind_prot.x', '-o', 'nb_prot_xdr.c'], 'rpcgen -c nibind_prot.x', generated)
  rpc_output(rpcgen, directory, ['-c', '_lu_types.x', '-o', '_lu_types_xdr.c'], 'rpcgen -c _lu_types.x', generated)
  rpc_output(rpcgen, directory, ['-h', '_lu_types.x', '-o', '_lu_types.h'], 'rpcgen -h _lu_types.x', generated)
  mig_output(migcom, cpp, source_root, mach_root, sysroot, directory, 'lookup.defs',
             [['header', 'lookup.h'], ['user', 'lookupUser.c'], ['server', 'lookupServer.c']],
             'mig lookup.defs', generated)
end

def generate_mach(source_root, mach_root, sysroot, output, migcom, cpp, generated)
  public = File.join(source_root, 'libc-34.1/usr.include')
  directory = File.join(output, 'generated/mach-include')
  FileUtils.mkdir_p(File.join(directory, 'servers'))
  %w[exc.defs mach.defs mach_host.defs].each do |name|
    link_input(File.join(public, name), File.join(directory, name))
  end
  %w[netname bootstrap].each do |name|
    link_input(File.join(public, "servers/#{name}.defs"), File.join(directory, "servers/#{name}.defs"))
  end
  mig_output(migcom, cpp, source_root, mach_root, sysroot, directory, 'exc.defs',
             [['header', 'exc.h'], ['user', 'exc_u.c'], ['server', 'exc_server.c']],
             'mig exc.defs', generated)
  write(File.join(directory, 'exc.h'), "#import <kern/exc.h>\n")
  record_output(generated, 'usr.include KERNHDR exc', File.join(directory, 'exc.h'),
                ['echo "#import <kern/exc.h>" > exc.h'])
  record_superseded_output(generated, 'mig exc.defs:exc.h', 'usr.include KERNHDR exc')
  mig_output(migcom, cpp, source_root, mach_root, sysroot, directory, 'mach.defs',
             [['header', 'mach_interface.h'], ['user', 'mach_u.c'], ['server', 'mach_server.c']],
             'mig mach.defs', generated)
  mig_output(migcom, cpp, source_root, mach_root, sysroot, directory, 'mach_host.defs',
             [['header', 'mach_host.h'], ['user', 'mach_host_u.c'], ['server', 'mach_host_server.c']],
             'mig mach_host.defs', generated)
  write(File.join(directory, 'mach_host.h'), "#import <kern/mach_host.h>\n")
  record_output(generated, 'usr.include KERNHDR mach_host', File.join(directory, 'mach_host.h'),
                ['echo "#import <kern/mach_host.h>" > mach_host.h'])
  record_superseded_output(generated, 'mig mach_host.defs:mach_host.h',
                           'usr.include KERNHDR mach_host')
  %w[netname bootstrap].each do |name|
    mig_output(migcom, cpp, source_root, mach_root, sysroot, directory, "servers/#{name}.defs",
               [['header', "servers/#{name}.h"], ['user', "servers/#{name}_u.c"],
                ['server', "servers/#{name}_server.c"]], "mig servers/#{name}.defs", generated)
  end
  mach = File.join(output, 'generated/mach')
  FileUtils.mkdir_p(mach)
  files = %w[exc_u.c exc_server.c mach_u.c mach_host_u.c mach_interface.h exc.h mach_host.h]
  %w[netname bootstrap].each { |name| files.concat(["servers/#{name}_u.c", "servers/#{name}.h"]) }
  files.each do |relative|
    source = File.join(directory, relative)
    destination = File.join(mach, File.basename(relative))
    write(destination, File.binread(source))
    record_output(generated, "mach interface copy #{relative}", destination, ['cp', relative, File.basename(relative)])
  end
end

def generate_target_compat_headers(records, output, generated)
  sdk_syslog = records.find do |record|
    record['root'] == 'sdk' && record['path'] == 'usr/include/bsd/sys/syslog.h'
  end
  check(sdk_syslog, 'pinned SDK syslog header is missing from generated-source inputs')
  original = File.binread(sdk_syslog.fetch('_path'))
  adapted = replace_once(original,
    'extern void syslog(int priority, const char *message, ...);',
    'extern void syslog(int priority, char *message, ...);',
    'original NetInfo syslog API adapter')
  path = File.join(output, 'generated/target-include/sys/syslog.h')
  write(path, adapted)
  record_output(generated, 'pinned SDK syslog declaration adapter', path,
                ['copy pinned SDK syslog.h and adapt the archived NetInfo declaration'],
                'source_sha256' => sdk_syslog.fetch('sha256'))

  rpc_types = records.find do |record|
    record['root'] == 'mach' && record['path'] == 'rpc/types.h'
  end
  check(rpc_types, 'pinned NeXTMach RPC types header is missing from generated-source inputs')
  original = File.binread(rpc_types.fetch('_path'))
  adapted = replace_once(original, 'extern char *malloc();',
                         "#include <stddef.h>\nextern void *malloc(size_t);",
                         'original NeXTMach RPC malloc declaration adapter')
  path = File.join(output, 'generated/target-include/rpc/types.h')
  write(path, adapted)
  record_output(generated, 'pinned NeXTMach RPC malloc declaration adapter', path,
                ['copy pinned NeXTMach rpc/types.h and reconcile malloc return type'],
                'source_sha256' => rpc_types.fetch('sha256'))

  pwd_header = records.find do |record|
    record['root'] == 'source' && record['path'] == 'libc-34.1/usr.include/pwd.h'
  end
  check(pwd_header, 'pinned original pwd.h is missing from generated-source inputs')
  original = File.binread(pwd_header.fetch('_path'))
  adapted = replace_once(original,
    'struct passwd *getpwnam(const char *name);',
    'struct passwd *getpwnam(char *name);',
    'original NetInfo getpwnam declaration adapter')
  path = File.join(output, 'generated/target-include/pwd.h')
  write(path, adapted)
  record_output(generated, 'pinned pwd.h getpwnam declaration adapter', path,
                ['copy pinned original pwd.h and match the archived implementation signature'],
                'source_sha256' => pwd_header.fetch('sha256'))

  mach_exception = records.find do |record|
    record['root'] == 'source' && record['path'] == 'libc-34.1/usr.include/mach_exception.h'
  end
  check(mach_exception, 'pinned original mach_exception.h is missing from generated-source inputs')
  original = File.binread(mach_exception.fetch('_path'))
  adapted = replace_pattern_once(original, /^char[ \t]+\*mach_exception_string\(/,
                                 'const char *mach_exception_string(',
                                 'original Mach exception return type adapter')
  adapted = replace_pattern_once(adapted,
                                 /^char[ \t]+\*mach_NeXT_exception_string\(/,
                                 'const char *mach_NeXT_exception_string(',
                                 'original NeXT exception return type adapter')
  path = File.join(output, 'generated/target-include/mach_exception.h')
  write(path, adapted)
  record_output(generated, 'pinned mach_exception.h return type adapter', path,
                ['copy pinned original mach_exception.h and match archived definitions'],
                'source_sha256' => mach_exception.fetch('sha256'))

  mach_machine = records.find do |record|
    record['root'] == 'mach' && record['path'] == 'sys/machine.h'
  end
  check(mach_machine, 'pinned original sys/machine.h is missing from generated-source inputs')
  machine_header = File.binread(mach_machine.fetch('_path'))
  subtype_values = %w[AT386 EXL].to_h do |name|
    pattern = /^#define[ \t]+CPU_SUBTYPE_#{name}[ \t]+\(\(cpu_subtype_t\)[ \t]*(\d+)\)[ \t]*$/
    matches = machine_header.scan(pattern).flatten
    check(matches.length == 1,
          "archived sys/machine.h must define CPU_SUBTYPE_#{name} once")
    [name, matches.fetch(0)]
  end
  subtype_header = <<~HEADER
    /* Output-only names from pinned NeXTMach sys/machine.h absent in the SDK. */
    #ifndef CPU_SUBTYPE_AT386
    #define CPU_SUBTYPE_AT386 #{subtype_values.fetch('AT386')}
    #endif
    #ifndef CPU_SUBTYPE_EXL
    #define CPU_SUBTYPE_EXL #{subtype_values.fetch('EXL')}
    #endif
  HEADER
  path = File.join(output, 'generated/target-include/nextstep/mach_subtype_compat.h')
  write(path, subtype_header)
  record_output(generated, 'pinned NeXTMach CPU subtype compatibility names', path,
                ['extract CPU_SUBTYPE_AT386 and CPU_SUBTYPE_EXL from pinned sys/machine.h'],
                'source_sha256' => mach_machine.fetch('sha256'))
end

def stage(options)
  source_root = File.realpath(options.fetch(:source_root))
  mach_root = File.realpath(options.fetch(:mach_root))
  sysroot = File.realpath(options.fetch(:sysroot))
  output = File.expand_path(options.fetch(:output_dir))
  check(output.start_with?(OUTPUT_ROOT + File::SEPARATOR), "use a generated output below #{OUTPUT_ROOT}")
  check(!File.symlink?(output), "generated output directory is a symlink: #{output}")
  FileUtils.mkdir_p(output)
  records = manifest(source_root, mach_root, sysroot)
  check(records.length >= 50, 'generated-source input manifest is incomplete')
  cc = identity(options.fetch(:host_cc))
  cpp = identity(options.fetch(:cpp))
  rpcgen = build_rpcgen(records, source_root, output, cc.fetch('path'))
  mig = build_mig(records, source_root, sysroot, output, cc.fetch('path'))
  generated = {}
  generate_netinfo(source_root, mach_root, sysroot, output, rpcgen.fetch('path'),
                   mig.fetch('path'), cpp.fetch('path'), generated)
  generate_mach(source_root, mach_root, sysroot, output, mig.fetch('path'),
                cpp.fetch('path'), generated)
  generate_target_compat_headers(records, output, generated)
  receipt = {
    'schema' => 1,
    'input_manifest_sha256' => Digest::SHA256.file(INPUT_MANIFEST).hexdigest,
    'original_inputs' => records.map { |item| item.reject { |key, _| key == '_path' } },
    'host_cc' => cc, 'host_cpp' => cpp,
    'rpcgen' => rpcgen, 'migcom' => mig,
    'cpp_flags' => ['-DNeXT=1', '-I.', '-I original libc usr.include', '-I original NeXTMach source root', '-I SDK usr/include'],
    'migcom_flags' => ['-q'],
    'generated' => generated.transform_values do |record|
      record.transform_values do |value|
        value.is_a?(String) && value.start_with?(output + File::SEPARATOR) ? value.delete_prefix(output + File::SEPARATOR) : value
      end
    end
  }
  receipt_path = File.join(output, 'generated/receipt.json')
  write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  fingerprint = Digest::SHA256.hexdigest(JSON.generate(receipt))
  write(File.join(output, '.prepare-libc-generated-fingerprint'), "#{fingerprint}\n")
  puts "Staged original libc RPCGEN/MIG sources and host tools under #{output}"
end

options = { host_cc: 'cc', cpp: '/usr/bin/cpp' }
OptionParser.new do |parser|
  parser.on('--source-root PATH') { |value| options[:source_root] = value }
  parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
  parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--host-cc PATH') { |value| options[:host_cc] = value }
  parser.on('--cpp PATH') { |value| options[:cpp] = value }
end.parse!
required = %i[source_root mach_root sysroot output_dir]
abort 'usage: prepare-libc-generated.rb --source-root PATH --mach-root PATH --sysroot PATH --output-dir PATH [--host-cc CC] [--cpp CPP]' unless required.all? { |key| options[key] }
stage(options)
