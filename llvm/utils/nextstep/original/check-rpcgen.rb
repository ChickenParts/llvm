#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'optparse'
require 'pathname'

FORMAT = 'nextstep-original-rpcgen-source-v1'
MAKEFILE = 'sgcmds-18/usr.bin/rpcgen/Makefile'
GENERATOR = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
SOURCE_NAMES = %w[
  rpc_clntout.c rpc_cout.c rpc_hout.c rpc_main.c rpc_parse.c rpc_scan.c
  rpc_svcout.c rpc_util.c
].freeze
SOURCE_HEADERS = %w[rpc_parse.h rpc_scan.h rpc_util.h].freeze
SDK_HEADERS = %w[
  usr/include/ansi/ctype.h
  usr/include/ansi/standards.h
  usr/include/ansi/stdio.h
  usr/include/bsd/strings.h
  usr/include/bsd/sys/fcntl.h
  usr/include/bsd/sys/file.h
].freeze
SDK_FILES = %w[usr/lib/crt0.o usr/lib/libsys_s.a].freeze
BUILTINS = 'lib/clang/24/lib/m68k-next-nextstep/libclang_rt.builtins.a'
RPCGEN_DIR = 'sgcmds-18/usr.bin/rpcgen'
VERSION_COMMAND = 'vers_string -c rpcgen'
EXPECTED_RECIPES = {
  'PRODUCT' => %w[rpcgen],
  'CFILES' => SOURCE_NAMES,
  'HFILES' => SOURCE_HEADERS,
  'CDEFS' => %w[-DNeXT_MOD -D__STRICT_BSD__],
  'CFLAGS' => %w[-O -g -fwritable-strings -DNeXT_MOD -D__STRICT_BSD__],
  'LIBS' => %w[-lsys_s],
  'VERSION_COMMAND' => [VERSION_COMMAND]
}.freeze
FIELD_COUNTS = {
  'format' => 2,
  'makefile' => 4,
  'source' => 6,
  'header' => 4,
  'sdkfile' => 4,
  'generator' => 4,
  'toolfile' => 4,
  'recipe' => 3
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-rpcgen.rb --source-root DIR --sdk-root DIR --toolchain-root DIR --manifest FILE [--version-dir DIR]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--toolchain-root DIR') { |value| options[:toolchain_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--version-dir DIR') { |value| options[:version_dir] = value }
  parser.on('--builtins PATH') { |value| options[:builtins] = value }
end.parse!
abort 'expected --source-root, --sdk-root, --toolchain-root, and --manifest' unless
  %i[source_root sdk_root toolchain_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

ROOT_OPTIONS = {
  'source' => :source_root,
  'sdk' => :sdk_root,
  'toolchain' => :toolchain_root
}.freeze

def fail_check(message)
  abort message
end

def safe_relative_path(path, description)
  pathname = Pathname.new(path)
  if pathname.absolute? || path.split('/').any? { |part| part.empty? || part == '.' || part == '..' } ||
     pathname.cleanpath.to_s != path
    fail_check("unsafe #{description} path: #{path}")
  end
  path
end

def within?(path, root)
  path == root || path.start_with?(root + File::SEPARATOR)
end

def paths_overlap?(left, right)
  within?(left, right) || within?(right, left)
end

def rooted_file(roots, root_name, relative_path, description)
  safe_relative_path(relative_path, description)
  root = roots.fetch(root_name) { fail_check("unsupported #{description} root: #{root_name}") }
  path = File.realpath(File.join(root, relative_path))
  unless within?(path, root) && File.file?(path)
    fail_check("missing or out-of-root #{description}: #{relative_path}")
  end
  path
rescue Errno::ENOENT
  fail_check("missing or out-of-root #{description}: #{relative_path}")
end

def sha256!(value, description)
  fail_check("malformed SHA-256 for #{description}") unless
    value.match?(/\A[0-9a-f]{64}\z/)
  value
end

def parse_manifest(path)
  fail_check("manifest is not a regular file: #{path}") unless File.file?(path)
  records = File.readlines(path, chomp: true).filter_map do |line|
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?('#')

    fields = stripped.split('|', -1)
    expected_count = FIELD_COUNTS[fields.fetch(0)]
    fail_check("unknown or malformed rpcgen manifest record: #{stripped}") unless
      expected_count && fields.length == expected_count
    fields
  end
  records
rescue Errno::ENOENT
  fail_check("missing rpcgen source manifest: #{path}")
end

def one_record(records, kind, description)
  matches = records.select { |record| record.fetch(0) == kind }
  fail_check("expected one #{description} record, found #{matches.length}") unless matches.length == 1
  matches.fetch(0)
end

def records_of(records, kind)
  records.select { |record| record.fetch(0) == kind }
end

def make_variable(path, variable, stack = [])
  fail_check("recursive variable in original Makefile: #{(stack + [variable]).join(' -> ')}") if
    stack.include?(variable)
  lines = File.readlines(path, chomp: true)
  index = lines.index { |line| line.match?(/\A\s*#{Regexp.escape(variable)}\s*=/) }
  fail_check("original Makefile has no #{variable} assignment") unless index

  value = +''
  current = lines.fetch(index).sub(/\A\s*#{Regexp.escape(variable)}\s*=\s*/, '')
  loop do
    continued = current.match?(/\\\s*\z/)
    value << current.sub(/\\\s*\z/, ' ')
    break unless continued

    index += 1
    fail_check("unterminated original Makefile #{variable} continuation") if index >= lines.length
    current = lines.fetch(index)
  end
  value = value.sub(/\s+#.*\z/, '').strip
  value.gsub(/\$\(([^)]+)\)|\$\{([^}]+)\}/) do
    name = Regexp.last_match(1) || Regexp.last_match(2)
    make_variable(path, name, stack + [variable]).join(' ')
  end.split
end

def make_recipe_command(path, target)
  lines = File.readlines(path, chomp: true)
  index = lines.index { |line| line.match?(/\A#{Regexp.escape(target)}\s*:/) }
  fail_check("original Makefile has no #{target} rule") unless index

  commands = []
  lines.drop(index + 1).each do |line|
    break unless line.start_with?("\t")

    command = line.strip
    commands << command unless command.empty?
  end
  command = commands.find { |line| !line.start_with?('@') }
  fail_check("original Makefile #{target} rule has no generator command") unless command
  expanded = command.gsub(/\$\(([^)]+)\)|\$\{([^}]+)\}/) do
    name = Regexp.last_match(1) || Regexp.last_match(2)
    make_variable(path, name).join(' ')
  end
  expanded.sub(/\s*>\s*\$@\z/, '').strip
end

def verify_version_receipt!(version_dir, generator_sha, roots)
  path = File.expand_path(version_dir)
  root = File.realpath(path)
  fail_check("version receipt directory is not canonical: #{path}") unless path == root
  fail_check("version receipt path is not a directory: #{root}") unless File.directory?(root)
  roots.each_value do |input_root|
    fail_check("version receipt directory overlaps RPCgen input root: #{input_root}") if
      paths_overlap?(root, input_root)
  end
  files = %w[vers.c receipt.json].to_h do |name|
    file = File.join(root, name)
    begin
      stat = File.lstat(file)
    rescue Errno::ENOENT
      fail_check("missing original rpcgen version input: #{file}")
    end
    fail_check("version input must be a regular, unlinked file: #{file}") unless
      stat.file? && !stat.symlink? && stat.nlink == 1
    resolved = File.realpath(file)
    fail_check("version input is outside its receipt directory: #{file}") unless within?(resolved, root)
    [name, resolved]
  end
  begin
    receipt = JSON.parse(File.read(files.fetch('receipt.json')))
  rescue JSON::ParserError => error
    fail_check("invalid original rpcgen version receipt JSON: #{error.message}")
  end
  fail_check('invalid original rpcgen version receipt format') unless
    receipt['format'] == 'next-original-rpcgen-version-v1'
  receipt_generator_sha = receipt['generator_sha256']
  sha256!(receipt_generator_sha, 'version receipt generator')
  fail_check('original vers_string script hash differs from version receipt') unless
    receipt_generator_sha == generator_sha
  fail_check("version receipt generator command must be '#{VERSION_COMMAND}'") unless
    receipt['generator_command'] == VERSION_COMMAND
  status = receipt['generator_status']
  fail_check('original version generator status must be zero') unless status == 0 || status == '0'
  fail_check('version receipt project must be sgcmds-18') unless receipt['project'] == 'sgcmds-18'
  revision = receipt['revision']
  fail_check('version receipt revision must be 18') unless revision == '18' || revision == 18
  logical_directory = receipt['logical_working_directory']
  unless logical_directory.is_a?(String) && Pathname.new(logical_directory).absolute? &&
         Pathname.new(logical_directory).cleanpath.to_s.end_with?('/sgcmds-18/usr.bin/rpcgen')
    fail_check('version receipt logical working directory must end in sgcmds-18/usr.bin/rpcgen')
  end
  source_sha = receipt['vers_c_sha256']
  sha256!(source_sha, 'vers.c')
  actual_source_sha = Digest::SHA256.file(files.fetch('vers.c')).hexdigest
  fail_check('vers.c SHA-256 differs from its original generator receipt') unless
    actual_source_sha == source_sha
  true
end

roots = ROOT_OPTIONS.to_h do |name, option|
  path = File.realpath(options.fetch(option))
  fail_check("#{option} is not a directory: #{path}") unless File.directory?(path)
  [name, path]
rescue Errno::ENOENT
  fail_check("#{option} does not exist: #{options.fetch(option)}")
end
roots.values.combination(2) do |left, right|
  fail_check("RPCgen input roots overlap: #{left} and #{right}") if paths_overlap?(left, right)
end
manifest_path = File.realpath(options.fetch(:manifest))
records = parse_manifest(manifest_path)
format_record = one_record(records, 'format', 'format')
fail_check("unsupported rpcgen manifest format: #{format_record.fetch(1)}") unless
  format_record.fetch(1) == FORMAT

makefile_record = one_record(records, 'makefile', 'original Makefile')
_, makefile_root, makefile_relative, makefile_sha = makefile_record
fail_check('rpcgen Makefile manifest root/path mismatch') unless
  [makefile_root, makefile_relative] == ['source', MAKEFILE]
sha256!(makefile_sha, 'rpcgen Makefile')
makefile_path = rooted_file(roots, 'source', MAKEFILE, 'Makefile')
fail_check('original rpcgen Makefile SHA-256 differs from pinned input') unless
  Digest::SHA256.file(makefile_path).hexdigest == makefile_sha

expected_source_rows = SOURCE_NAMES.map do |name|
  ["source", "source", "#{RPCGEN_DIR}/#{name}", 'CFILES', MAKEFILE]
end
source_rows = records_of(records, 'source')
actual_source_rows = source_rows.map { |record| record.values_at(0, 1, 2, 3, 4) }
fail_check("rpcgen source membership/order mismatch: expected=#{expected_source_rows.inspect} actual=#{actual_source_rows.inspect}") unless
  actual_source_rows == expected_source_rows
source_rows.each do |record|
  source_path = rooted_file(roots, record.fetch(1), record.fetch(2), 'source')
  source_sha = record.fetch(5)
  sha256!(source_sha, record.fetch(2))
  unless Digest::SHA256.file(source_path).hexdigest == source_sha
    fail_check("source SHA-256 differs from pinned input: #{File.basename(source_path)}")
  end
end

expected_headers = SOURCE_HEADERS.map { |name| ['source', "#{RPCGEN_DIR}/#{name}"] } +
  SDK_HEADERS.map { |path| ['sdk', path] }
header_rows = records_of(records, 'header')
actual_headers = header_rows.map { |record| record.values_at(1, 2) }
fail_check("rpcgen header membership/order mismatch: expected=#{expected_headers.inspect} actual=#{actual_headers.inspect}") unless
  actual_headers == expected_headers
header_rows.each do |record|
  header_path = rooted_file(roots, record.fetch(1), record.fetch(2), 'header')
  header_sha = record.fetch(3)
  sha256!(header_sha, record.fetch(2))
  unless Digest::SHA256.file(header_path).hexdigest == header_sha
    fail_check("header SHA-256 differs from pinned input: #{File.basename(header_path)}")
  end
end

expected_sdk_files = SDK_FILES.map { |path| ['sdkfile', 'sdk', path] }
sdk_file_rows = records_of(records, 'sdkfile')
actual_sdk_files = sdk_file_rows.map { |record| record.values_at(0, 1, 2) }
fail_check("rpcgen SDK link input membership mismatch: expected=#{expected_sdk_files.inspect} actual=#{actual_sdk_files.inspect}") unless
  actual_sdk_files == expected_sdk_files
sdk_file_rows.each do |record|
  file_path = rooted_file(roots, record.fetch(1), record.fetch(2), 'SDK link input')
  input_sha = record.fetch(3)
  sha256!(input_sha, record.fetch(2))
  fail_check("SDK link input SHA-256 differs from pinned input: #{record.fetch(2)}") unless
    Digest::SHA256.file(file_path).hexdigest == input_sha
end

expected_generators = [['generator', 'source', GENERATOR]]
generator_rows = records_of(records, 'generator')
actual_generators = generator_rows.map { |record| record.values_at(0, 1, 2) }
fail_check("original rpcgen version generator membership mismatch: #{actual_generators.inspect}") unless
  actual_generators == expected_generators
generator_row = generator_rows.fetch(0)
generator_path = rooted_file(roots, generator_row.fetch(1), generator_row.fetch(2), 'version generator')
generator_sha = generator_row.fetch(3)
sha256!(generator_sha, 'original vers_string script')
fail_check('original vers_string script SHA-256 differs from pinned input') unless
  Digest::SHA256.file(generator_path).hexdigest == generator_sha

expected_toolfiles = [['toolfile', 'toolchain', BUILTINS]]
toolfile_rows = records_of(records, 'toolfile')
actual_toolfiles = toolfile_rows.map { |record| record.values_at(0, 1, 2) }
fail_check("rpcgen compiler runtime membership mismatch: #{actual_toolfiles.inspect}") unless
  actual_toolfiles == expected_toolfiles
toolfile_row = toolfile_rows.fetch(0)
toolfile_path = rooted_file(roots, toolfile_row.fetch(1), toolfile_row.fetch(2), 'compiler builtins archive')
toolfile_sha = toolfile_row.fetch(3)
sha256!(toolfile_sha, 'compiler builtins archive')
fail_check('compiler builtins archive SHA-256 differs from pinned input') unless
  Digest::SHA256.file(toolfile_path).hexdigest == toolfile_sha
if options[:builtins]
  provided_builtins = File.realpath(options.fetch(:builtins))
  fail_check('configured compiler builtins archive differs from pinned input') unless
    provided_builtins == toolfile_path
end

expected_recipe_rows = EXPECTED_RECIPES.map { |key, value| ['recipe', key, value.join(' ')] }
recipe_rows = records_of(records, 'recipe')
actual_recipe_rows = recipe_rows.map { |record| record.values_at(0, 1, 2) }
fail_check("rpcgen recipe manifest mismatch: expected=#{expected_recipe_rows.inspect} actual=#{actual_recipe_rows.inspect}") unless
  actual_recipe_rows == expected_recipe_rows
EXPECTED_RECIPES.each do |variable, expected|
  actual = if variable == 'VERSION_COMMAND'
             [make_recipe_command(makefile_path, 'vers.c')]
           else
             make_variable(makefile_path, variable)
           end
  fail_check("original rpcgen Makefile #{variable} recipe mismatch: expected=#{expected.inspect} actual=#{actual.inspect}") unless
    actual == expected
end
cfiles = make_variable(makefile_path, 'CFILES')
fail_check('original rpcgen Makefile CFILES list does not match pinned source records') unless
  cfiles == SOURCE_NAMES

version_dir = options[:version_dir]
if version_dir
  verify_version_receipt!(version_dir, generator_sha, roots)
  puts 'Verified original rpcgen source identity and version receipt'
else
  puts 'Verified original rpcgen source identity and Makefile recipes'
end
