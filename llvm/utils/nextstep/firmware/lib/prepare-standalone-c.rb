require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'

module NextStandaloneC
  module_function

  SOURCE_RULES = {
    'stand/en.c' => {
      'sha256' => '6f2debbd393b7cfb2c2c57f0e6ada7fd1b4d4a3fa3a1f10cb6fb30170879ee95',
      'changes' => [
        {
          'description' => 'Declare the broadcast address with the u_char typedef used by its definition in stand/tftp.c.',
          'before' => 'extern struct u_char etherbcastaddr[];',
          'after' => 'extern u_char etherbcastaddr[];'
        },
        {
          'description' => 'Use the integrated assembler spelling for the M68k status-register move.',
          'before' => 'asm ("movw #0x2500,sr");',
          'after' => 'asm ("move.w #0x2500, %sr");'
        },
        {
          'description' => 'Replace the reversed predecrement register mask with its equivalent D0-D1/A0-A1 list.',
          'before' => 'asm ("moveml #0xc0c0,sp@-");',
          'after' => 'asm ("movem.l %d0-%d1/%a0-%a1, -(%sp)");',
          'occurrences' => 2
        },
        {
          'description' => 'Replace the normal postincrement register mask with its equivalent D0-D1/A0-A1 list.',
          'before' => 'asm ("moveml sp@+,#0x0303");',
          'after' => 'asm ("movem.l (%sp)+, %d0-%d1/%a0-%a1");',
          'occurrences' => 2
        }
      ]
    },
    'stand/sys.c' => {
      'sha256' => '2b3b7d5cd2d2f99ee6fc60a1f57b3dece09eae797dd79679dab8961657f857e8',
      'changes' => [
        {
          'description' => 'Give the dlook forward declaration the static linkage of its existing definition.',
          'before' => "ino_t\tdlook();",
          'after' => "static ino_t\tdlook();"
        }
      ]
    },
    'stand/diagnostics.c' => {
      'sha256' => 'a6669c093035e4ea1297955f10914d4b94246b2cd1efe9d68b1169325c69c179',
      'changes' => [
        {
          'description' => 'Spell the M68k move instruction and D0 register in the integrated assembler syntax; keep this as basic asm and retain the following trap #13.',
          'before' => 'asm ("movl _boot_act, d0");',
          'after' => 'asm ("move.l _boot_act, %d0");'
        }
      ]
    }
  }.freeze

  def path_within?(path, root)
    expanded_path = File.expand_path(path)
    expanded_root = File.expand_path(root)
    expanded_path == expanded_root || expanded_path.start_with?("#{expanded_root}#{File::SEPARATOR}")
  end

  def output_path(path, source_root, label)
    expanded = File.expand_path(path)
    parent = File.dirname(expanded)
    existing_parent = parent
    until File.exist?(existing_parent)
      next_parent = File.dirname(existing_parent)
      raise ArgumentError, "cannot resolve #{label} parent directory: #{parent}" if next_parent == existing_parent

      existing_parent = next_parent
    end
    resolved = if File.exist?(expanded)
                 File.realpath(expanded)
               else
                 File.join(File.realpath(existing_parent),
                           Pathname.new(parent).relative_path_from(Pathname.new(existing_parent)).to_s,
                           File.basename(expanded))
               end
    if path_within?(resolved, source_root)
      raise ArgumentError, "#{label} must be outside the archived source tree"
    end

    resolved
  end

  def prepare(mach_root:, source:, output:, provenance:)
    source_root = File.realpath(mach_root)
    input_path = File.realpath(source)
    unless path_within?(input_path, source_root)
      raise ArgumentError, "source is outside the archived source root: #{input_path}"
    end

    relative = Pathname.new(input_path).relative_path_from(Pathname.new(source_root)).to_s
    rule = SOURCE_RULES[relative]
    raise ArgumentError, "no standalone C adapter is defined for #{relative}" unless rule

    input_bytes = File.binread(input_path)
    input_sha256 = Digest::SHA256.hexdigest(input_bytes)
    unless input_sha256 == rule.fetch('sha256')
      raise ArgumentError,
            "#{relative} source SHA-256 mismatch: expected #{rule.fetch('sha256')}, got #{input_sha256}"
    end

    adapted = input_bytes.dup
    applied_changes = rule.fetch('changes').map do |change|
      before = change.fetch('before')
      count = adapted.scan(before).length
      expected_count = change.fetch('occurrences', 1)
      unless count == expected_count
        raise ArgumentError,
              "#{relative} expected #{expected_count} occurrence(s) of the guarded adapter text, found #{count}"
      end

      adapted = adapted.gsub(before, change.fetch('after'))
      {
        'description' => change.fetch('description'),
        'occurrences' => expected_count,
        'before' => before,
        'after' => change.fetch('after')
      }
    end

    output_pathname = output_path(output, source_root, 'adapted source')
    provenance_pathname = output_path(provenance, source_root, 'provenance file')
    if output_pathname == provenance_pathname
      raise ArgumentError, 'adapted source and provenance paths must differ'
    end
    if output_pathname == input_path || provenance_pathname == input_path
      raise ArgumentError, 'adapter outputs must not overwrite their input source'
    end

    output_sha256 = Digest::SHA256.hexdigest(adapted)
    report = {
      'schema_version' => 1,
      'adapter' => 'prepare-standalone-c',
      'adapter_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
      'source_root' => source_root,
      'source_relative' => relative,
      'source_path' => input_path,
      'input_sha256' => input_sha256,
      'expected_input_sha256' => rule.fetch('sha256'),
      'output_path' => output_pathname,
      'output_sha256' => output_sha256,
      'changes' => applied_changes
    }

    FileUtils.mkdir_p(File.dirname(output_pathname))
    FileUtils.mkdir_p(File.dirname(provenance_pathname))
    File.binwrite(output_pathname, adapted)
    File.write(provenance_pathname, JSON.pretty_generate(report) + "\n")
    report
  end

  def run_cli(arguments)
    options = {}
    OptionParser.new do |parser|
      parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
      parser.on('--source PATH') { |value| options[:source] = value }
      parser.on('--output PATH') { |value| options[:output] = value }
      parser.on('--provenance PATH') { |value| options[:provenance] = value }
    end.parse!(arguments)

    required = %i[mach_root source output provenance]
    missing = required.reject { |key| options[key] }
    unless missing.empty?
      raise ArgumentError,
            "prepare-standalone-c requires #{missing.map { |key| "--#{key.to_s.tr('_', '-')}" }.join(' ')}"
    end

    report = prepare(**options)
    puts "Prepared #{report.fetch('source_relative')}: #{report.fetch('input_sha256')} -> #{report.fetch('output_sha256')}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    NextStandaloneC.run_cli(ARGV)
  rescue StandardError => error
    warn "prepare-standalone-c: #{error.message}"
    exit 1
  end
end
