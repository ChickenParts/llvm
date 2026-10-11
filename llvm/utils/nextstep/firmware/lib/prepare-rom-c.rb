require_relative 'prepare-standalone-c'
require_relative 'prepare-standalone-asm'

module NextROMC
  module_function

  INPUTS = {
    'dev/km.c' => ['ecc6d33a35a4328429dd9bb4e3e2a541d9374e9c71df5468d5ecdbfc8bc9048e', 65, 1, 6],
    'dev/sc.c' => ['f7f87c223b7308b33505299f89e6e13e3505c8aeb69bb27364b1478c112fc4c4', 0, 0, 0],
    'subr/prf.c' => ['b720f8ff73aeecbc5043b985a47bdb1254851d4dd2be431e3e69d80a51c7fd9e', 5, 0, 0],
    'boot/boot.c' => ['d33d5952a306a72eeaaa10d91c2c4525e377e97c45d07cfd7035def543b186e7', 0, 0, 0],
    'dev/en.c' => ['685e911a8b5ef4e4c9ae4549c0e1b96bb6ae555e4961e6312a319303979b5338', 0, 0, 0],
    'pot/POT.c' => ['6c9f7662e77483822f2271e173ce1ecf108996f48835221d4b0ea6a8cdf7b3aa', 0, 0, 0],
    'pot/POT.h' => ['15f043d5b97aed676b9e6c64f2cd96a054442dbad96dd2f337811cc686a8c7fc', 0, 0, 0],
    'sys/main.c' => ['6eaa07deca968ecafd5c5cb159ee512ddd18708ead7da03d7e6dc4da8dddcb72', 0, 0, 0],
    'next/spl.h' => ['eb52e89cee5c7905af1c2eca8a45b9f2af57849b5386b5dc1ae6821cc0bdda28', 0, 0, 0]
  }.freeze
  INTERRUPT_HANDLER_CALLEES = {
    '_SCSIIntrHandler' => '_SCSIIntr',
    '_SCCIntrHandler' => '_SCCIntr',
    '_SystemTimerIntrHandler' => '_SystemTimerIntr',
    '_SoundOutIntrHandler' => '_SoundOutIntr',
    '_SoundOutOverRunIntrHandler' => '_SoundOutOverRunIntr'
  }.freeze
  SCSI_MMIO_POINTER_DECLARATIONS = 7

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

  def extract_interrupt_handlers(source)
    match = source.match(
      /^static void intrSetUp\(\)\s*\{\s*\/\* create some asm for intrs \*\/(.*?)^\}/m
    )
    raise ArgumentError, 'original POT interrupt setup routine changed' unless match

    statements = match[1].scan(/\basm\s*\(\s*"([^"]*)"\s*\)\s*;/).flatten
    statements.map! { |statement| statement.gsub(/\s+/, ' ').strip }
    expected = INTERRUPT_HANDLER_CALLEES.flat_map do |handler, callee|
      [".globl #{handler}", "#{handler}:", 'moveml #0x7ffe,sp@-',
       "jsr #{callee}", 'moveml sp@+,#0x7ffe', 'rte']
    end
    raise ArgumentError, 'original POT interrupt handler assembly changed' unless statements == expected

    assembly = statements.map do |statement|
      case statement
      when /\A(?:\.globl\s|[A-Za-z_.$][A-Za-z0-9_.$]*:\z)/
        statement
      when 'moveml #0x7ffe,sp@-'
        'movem.l %d1-%d7/%a0-%a6, -(%sp)'
      when 'moveml sp@+,#0x7ffe'
        'movem.l (%sp)+, %d1-%d7/%a0-%a6'
      else
        external = statement.start_with?('jsr ') ? [statement.split.last] : []
        NextStandaloneAssembly.translate_instruction(statement, 0, {}, [], [], external, {})
      end
    end
    file_scope_assembly = assembly.map { |line| (line + "\n").dump }.join("\n")
    source.sub(match[0]) { "__asm__(\n#{file_scope_assembly}\n);" }
  end

  def retain_interrupt_callees(source)
    INTERRUPT_HANDLER_CALLEES.each_value do |callee|
      name = callee.delete_prefix('_')
      pattern = /^static\s+void\s+#{Regexp.escape(name)}\s*\(/m
      matches = source.scan(pattern).length
      raise ArgumentError, "original POT interrupt body #{name} changed" unless matches == 1

      source = source.sub(pattern) { |definition| definition.sub('static', 'static __attribute__((used))') }
    end
    source
  end

  def adapt_rtc_test_seconds_register(source)
    function_pattern = /^static long RTCTest\(\)\s*\{.*?^\}/m
    matches = source.scan(function_pattern)
    raise ArgumentError, 'original POT RTC test routine changed' unless matches.length == 1

    function = matches.fetch(0)
    declaration = "    int         seconds, cnt = 0;\n"
    raise ArgumentError, 'original POT RTC test local inventory changed' unless function.scan(declaration).length == 1
    function = function.sub(declaration, declaration + "    u_char      seconds_register;\n")

    initialization = "    rtc_init();\n"
    raise ArgumentError, 'original POT RTC initialization changed' unless function.scan(initialization).length == 1
    function = function.sub(initialization,
                            initialization +
                            "    seconds_register = (rtc_read(RTC_STATUS) & RTC_NEW_CLOCK) ? RTC_CNTR3 : RTC_SEC;\n")

    old_register_reads = 'rtc_read(RTC_SEC)'
    raise ArgumentError, 'original POT RTC seconds-read inventory changed' unless function.scan(old_register_reads).length == 2
    function = function.gsub(old_register_reads, 'rtc_read(seconds_register)')
    source.sub(matches.fetch(0), function)
  end

  def adapt_scsi_mmio_pointer(source)
    declaration = /(?<!volatile )struct\s+scsi_5390_regs\s*\*\s*s5rp/
    count = source.scan(declaration).length
    unless count == SCSI_MMIO_POINTER_DECLARATIONS
      raise ArgumentError, 'original SCSI MMIO pointer declaration inventory changed'
    end

    source.gsub(declaration, 'volatile struct scsi_5390_regs *s5rp')
  end

  def adapt(source, relative)
    source = adapt_casts(source, INPUTS.fetch(relative).drop(1))
    source = adapt_scsi_mmio_pointer(source) if relative == 'dev/sc.c'
    if relative == 'pot/POT.h'
      declaration = /^([ \t]*)u_int([ \t]+\*dmacsr;)/
      count = source.scan(declaration).length
      raise ArgumentError, 'original POT DMA CSR pointer inventory changed' unless count == 2

      return source.gsub(declaration, '\\1volatile u_int\\2')
    end
    if relative == 'pot/POT.c'
      source = adapt_rtc_test_seconds_register(source)
      source = extract_interrupt_handlers(source)
      source = retain_interrupt_callees(source)
    end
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
    source.gsub(/(?<!_)asm\s*\(\s*"([^"\n]*)"\s*\)/) do |original|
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
    adaptations = if relative == 'dev/sc.c'
                    [{description: 'Make SCSI register accesses volatile so each FIFO read consumes one byte.',
                      declarations: SCSI_MMIO_POINTER_DECLARATIONS}]
                  else
                    []
                  end
    report = {source_relative: relative, input_sha256: hash,
              output_sha256: Digest::SHA256.hexdigest(adapted),
              adapter_sha256: Digest::SHA256.file(__FILE__).hexdigest,
              cast_lvalue_inventory: rule.drop(1),
              source_adaptations: adaptations}
    report[:volatile_dma_csr_pointer_declarations] = 2 if relative == 'pot/POT.h'
    if relative == 'pot/POT.c'
      report[:rtc_test_tick_register_selection] = {
        status_register: 'RTC_STATUS', status_mask: 'RTC_NEW_CLOCK',
        old_chip_register: 'RTC_SEC', old_chip_address: 0x20,
        new_chip_register: 'RTC_CNTR3', new_chip_address: 0x23
      }
    end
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
