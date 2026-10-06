require_relative 'prepare-standalone-c'
require_relative 'prepare-standalone-asm'

module NextROMC
  module_function

  INPUTS = {
    'dev/km.c' => ['ecc6d33a35a4328429dd9bb4e3e2a541d9374e9c71df5468d5ecdbfc8bc9048e', 65, 1, 6],
    'subr/prf.c' => ['b720f8ff73aeecbc5043b985a47bdb1254851d4dd2be431e3e69d80a51c7fd9e', 5, 0, 0],
    'boot/boot.c' => ['d33d5952a306a72eeaaa10d91c2c4525e377e97c45d07cfd7035def543b186e7', 0, 0, 0],
    'dev/en.c' => ['685e911a8b5ef4e4c9ae4549c0e1b96bb6ae555e4961e6312a319303979b5338', 0, 0, 0],
    'pot/POT.c' => ['6c9f7662e77483822f2271e173ce1ecf108996f48835221d4b0ea6a8cdf7b3aa', 0, 0, 0],
    'sys/main.c' => ['6eaa07deca968ecafd5c5cb159ee512ddd18708ead7da03d7e6dc4da8dddcb72', 0, 0, 0],
    'next/spl.h' => ['eb52e89cee5c7905af1c2eca8a45b9f2af57849b5386b5dc1ae6821cc0bdda28', 0, 0, 0]
  }.freeze

  # GNU cast-lvalue increments update the underlying variable by the cast
  # pointee size, even when that variable holds a byte pointer or an integer.
  # The comma expression returns the old typed address for postfix accesses.
  def adapt_casts(source, expected)
    expressions = [
      /\(\((int|short|char)\s*\*\)\s*(\w+)\)\+\+/,
      /\+\+\(\((int|short|char)\s*\*\)\s*(\w+)\)/,
      /\(\((int|short|char)\s*\*\)\s*(\w+)\)\s*\+=\s*(\d+)/
    ]
    expressions.each_with_index do |expression, index|
      count = source.scan(expression).size
      raise ArgumentError, 'cast-lvalue inventory changed' unless count == expected[index]
      source = source.gsub(expression) do
        type, variable, amount = Regexp.last_match.captures
        if index == 0
          "((#{type} *)(#{variable} += sizeof(#{type}), #{variable} - sizeof(#{type})))"
        elsif index == 1
          "((#{type} *)(#{variable} += sizeof(#{type})))"
        else
          "(#{variable} += #{amount} * sizeof(#{type}))"
        end
      end
    end
    source
  end

  def adapt(source, relative)
    source = adapt_casts(source, INPUTS.fetch(relative).drop(1))
    if relative == 'next/spl.h'
      # Keep the original two volatile status-register operations, using a
      # defined 16-bit result and register operands instead of fake memory
      # outputs at address zero. Clobbers express the interrupt-state barrier.
      source = source.gsub('({ register int ret;', '({ unsigned short ret;')
      source = source.gsub(%Q{"movw\tsr,%0" : "=dm" (ret)}, '"move.w %%sr,%0" : "=d" (ret)')
      source = source.gsub(%Q{"movw\t%1,sr" : "=m" (*(char *)0): "Jdm" ((x)*256+0x2000)},
                           '"move.w %0,%%sr" : : "di" ((unsigned short)((x)*256+0x2000)) : "memory", "cc"')
      source = source.gsub(%Q{"movw\t%1,sr" : "=m" (*(char *)0): "Jdm" ((short)x)},
                           '"move.w %0,%%sr" : : "d" ((unsigned short)(x)) : "memory", "cc"')
      return source
    end
    source = source.sub('extern struct u_char etherbcastaddr[];', 'extern u_char etherbcastaddr[];') if relative == 'dev/en.c'
    source.gsub(/asm\s*\(\s*"([^"\n]*)"\s*\)/) do |original|
      body = Regexp.last_match[1]
      if body.match?(/\A(?:movw|moveml|movml)\s/)
        body = body.sub(/\Amovml\b/, 'moveml')
        translated = case body
                     when /\Amoveml\s+#0xc0c0,sp@-\z/
                       'movem.l %d0-%d1/%a0-%a1, -(%sp)'
                     when /\Amoveml\s+sp@\+,#0x0303\z/
                       'movem.l (%sp)+, %d0-%d1/%a0-%a1'
                     when /\Amoveml\s+#0x7ffe,sp@-\z/
                       'movem.l %d1-%d7/%a0-%a6, -(%sp)'
                     when /\Amoveml\s+sp@\+,#0x7ffe\z/
                       'movem.l (%sp)+, %d1-%d7/%a0-%a6'
                     else
                       NextStandaloneAssembly.translate_instruction(body, 0, {}, {}, [], [], {})
                     end
        "asm (#{translated.dump})"
      elsif body.start_with?('.word ')
        # These cache-control opcode words are already present in the archived
        # source. Retain the bytes and convert its Sun assembler comment only.
        "asm (#{body.sub('.word ', '.short ').sub(/\s*\|.*/, '').dump})"
      else
        original
      end
    end
  end

  def prepare(rom_root:, source:, output:, provenance:)
    root = File.realpath(rom_root)
    input = File.realpath(source)
    raise ArgumentError, 'source escapes original ROM root' unless NextStandaloneC.path_within?(input, root)
    relative = Pathname.new(input).relative_path_from(Pathname.new(root)).to_s
    rule = INPUTS.fetch(relative) { raise ArgumentError, 'unlisted ROM C source' }
    bytes = File.binread(input)
    hash = Digest::SHA256.hexdigest(bytes)
    raise ArgumentError, 'ROM source SHA-256 mismatch' unless hash == rule.first
    adapted = adapt(bytes, relative)
    destination = NextStandaloneC.output_path(output, root, 'adapted ROM source')
    receipt = NextStandaloneC.output_path(provenance, root, 'ROM provenance')
    raise ArgumentError, 'output and provenance must differ' if destination == receipt
    report = {source_relative: relative, input_sha256: hash,
              output_sha256: Digest::SHA256.hexdigest(adapted),
              adapter_sha256: Digest::SHA256.file(__FILE__).hexdigest,
              cast_lvalue_inventory: rule.drop(1)}
    [destination, receipt].each { |path| FileUtils.mkdir_p(File.dirname(path)) }
    File.binwrite(destination, adapted) unless File.file?(destination) && File.binread(destination) == adapted
    File.write(receipt, JSON.pretty_generate(report) + "\n")
    report
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    %i[rom_root source output provenance].each do |name|
      parser.on("--#{name.to_s.tr('_', '-')} PATH") { |value| options[name] = value }
    end
  end.parse!
  begin
    NextROMC.prepare(**options)
  rescue StandardError => error
    warn "prepare-rom-c: #{error.message}"
    exit 1
  end
end
