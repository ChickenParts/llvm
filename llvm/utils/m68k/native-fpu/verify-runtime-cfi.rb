#!/usr/bin/env ruby
# Verify the Linux hard-float M68k compiler-rt assembly and C-helper unwind
# records using the objects produced by LLVM's assembler and compiler.

require "open3"
require "optparse"
require "tmpdir"

ROOT = File.expand_path("../../../../", __dir__)
ASM_FUNCTION_COUNTS = {
  "hard-float-width.S" => 12,
  "hard-float-compare.S" => 4,
  "hard-float-int-convert.S" => 6,
  "hard-float-raise.S" => 8,
  "hard-float-muldiv.S" => 4,
}.freeze
C_HELPERS = %w[
  m68k/hard-float-extended.c
  m68k/hard-float-static-int.c
  m68k/hard-float-strict-convert.c
  m68k/hard-float-strict-narrow.c
  m68k/hard-float-strict-add.c
  m68k/hard-float-strict-sqrt.c
  m68k/hard-float-strict-muldiv.c
  m68k/hard-float-call-result.c
  m68k/hard-float-int-double.c
  m68k/hard-float-int64.c
  m68k/hard-float-int64-runtime.c
  m68k/hard-float-strict-rem.c
  m68k/hard-float-strict-rem-runtime.c
  m68k/hard-float-strict-int-round.c
  m68k/hard-float-strict-int-round-runtime.c
].freeze

options = {
  llvm_mc: "llvm-mc",
  readelf: "readelf",
  llvm_nm: "llvm-nm",
  llvm_objdump: "llvm-objdump",
  clang: "clang",
}
OptionParser.new do |parser|
  parser.banner = "Usage: verify-runtime-cfi.rb [tool options]"
  parser.on("--llvm-mc PATH", "llvm-mc executable") { |value| options[:llvm_mc] = value }
  parser.on("--readelf PATH", "GNU readelf executable") { |value| options[:readelf] = value }
  parser.on("--llvm-nm PATH", "llvm-nm executable") { |value| options[:llvm_nm] = value }
  parser.on("--llvm-objdump PATH", "llvm-objdump executable") do |value|
    options[:llvm_objdump] = value
  end
  parser.on("--clang PATH", "clang executable") { |value| options[:clang] = value }
end.parse!

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  warn "command failed (#{status.exitstatus}): #{command.join(' ')}"
  warn stderr unless stderr.empty?
  exit 1
end

def fail!(message)
  warn "runtime CFI verification failed: #{message}"
  exit 1
end

def function_symbols(nm_output)
  nm_output.lines.filter_map do |line|
    fields = line.split
    next unless fields.length >= 4 && fields[1].match?(/\A[TtWw]\z/)

    [fields[0], Integer(fields[2], 16), Integer(fields[3], 16)]
  end
end

def parse_fdes(dump)
  fdes = []
  current = nil
  columns = nil
  dump.each_line do |line|
    if (match = line.match(/\bFDE\b.*\bpc=([0-9a-f]+)\.\.([0-9a-f]+)/i))
      current = {
        start: Integer(match[1], 16),
        finish: Integer(match[2], 16),
        rows: [],
      }
      fdes << current
      columns = nil
    elsif current && (match = line.match(/^\s*LOC\s+CFA\s+(.+)$/i))
      columns = ["LOC", "CFA", *match[1].split]
    elsif current && columns && (fields = line.split).length == columns.length &&
          fields[0].match?(/\A[0-9a-f]+\z/i)
      cfa = fields[1].match(/\Ar(\d+)\+(-?\d+)\z/i)
      ra_column = columns.index("ra")
      ra = fields[ra_column].match(/\Ac(-?\d+)\z/i) if ra_column
      next unless cfa

      row = {
        pc: Integer(fields[0], 16),
        cfa_reg: Integer(cfa[1], 10),
        cfa: Integer(cfa[2], 10),
      }
      row[:ra_offset] = Integer(ra[1], 10) if ra
      current[:rows] << row
    elsif line.match?(/\bCIE\b/i)
      current = nil
      columns = nil
    end
  end
  fdes
end

def parse_disassembly(output, symbols)
  by_name = symbols.to_h do |name, start, size|
    [name, { start: start, finish: start + size, instructions: [] }]
  end
  current = nil
  output.each_line do |line|
    if (match = line.match(/^\s*[0-9a-f]+ <([^>]+)>:\s*$/i))
      current = by_name[match[1]]
    elsif current && (match = line.match(/^\s*([0-9a-f]+):\s+(.+?)\s*$/i))
      pc = Integer(match[1], 16)
      next unless pc >= current[:start] && pc < current[:finish]

      current[:instructions] << { pc: pc, text: match[2] }
    end
  end
  by_name
end

def branch_target(instruction)
  text = instruction[:text]
  match = text.match(/\A(b[a-z]+)(?:\.[a-z]+)?\s+\$(-?[0-9a-f]+)\b/i)
  return nil unless match

  mnemonic = match[1].downcase
  displacement = match[2].start_with?("-") ? -Integer(match[2][1..], 16) : Integer(match[2], 16)
  [mnemonic, instruction[:pc] + 2 + displacement]
end

def stack_effect(text, pc)
  if (match = text.match(/\A(suba|adda)\.l\s+#(\d+),\s*%sp\z/i))
    amount = Integer(match[2], 10)
    return match[1].downcase == "suba" ? amount : -amount
  end

  # A call briefly pushes its own return address, but returns to this frame
  # with the same SP. Its callee has a separate FDE while it is executing.
  return 0 if text.match?(/\A(?:jsr|bsr)(?:\.[a-z]+)?\b/i)
  return 0 if text.match?(/\Arts\b/i)

  implicit_update = text.match?(/\A(?:link|unlk|pea|rtd|rtr|rte)\b/i) ||
                    text.match?(/(?:-\([^)]*%(?:sp|a7)[^)]*\)|\([^)]*%(?:sp|a7)[^)]*\)\+)/i)
  operands = text.split(/\s+/, 2)[1].to_s.split(",").map(&:strip)
  direct_write = operands.last.to_s.match?(/\A%(?:sp|a7)\z/i)
  if implicit_update || direct_write
    fail!("unmodeled SP-changing instruction at #{pc.to_s(16)}: #{text}")
  end

  0
end

def expected_stack_states(function)
  instructions = function[:instructions]
  by_pc = instructions.to_h { |instruction| [instruction[:pc], instruction] }
  next_pc = {}
  instructions.each_cons(2) { |first, second| next_pc[first[:pc]] = second[:pc] }
  states = {}
  queue = [[function[:start], 0]]

  until queue.empty?
    pc, stack_depth = queue.shift
    instruction = by_pc[pc]
    next unless instruction

    if states.key?(pc)
      fail!("inconsistent SP depth at #{pc.to_s(16)} in function") if states[pc] != stack_depth
      next
    end
    states[pc] = stack_depth

    text = instruction[:text]
    stack_depth += stack_effect(text, pc)
    fail!("SP rises above function entry at #{pc.to_s(16)}") if stack_depth.negative?

    if (branch = branch_target(instruction))
      mnemonic, target = branch
      fail!("branch from #{pc.to_s(16)} leaves function") unless by_pc.key?(target)
      queue << [target, stack_depth]
      queue << [next_pc[pc], stack_depth] unless mnemonic == "bra"
    elsif text.match?(/\Arts\b/i)
      fail!("return at #{pc.to_s(16)} leaves SP adjusted by #{stack_depth} bytes") unless stack_depth.zero?
    else
      queue << [next_pc[pc], stack_depth] if next_pc.key?(pc)
    end
  end

  states.transform_values { |depth| depth + 4 }
end

def check_assembly_object(object, expected_count, tools)
  symbols = function_symbols(run!(tools[:llvm_nm], "--defined-only", "--format=posix", object))
  fail!("expected #{expected_count} function entries in #{File.basename(object)}, found #{symbols.length}") unless symbols.length == expected_count

  dump = run!(tools[:readelf], "--debug-dump=frames-interp", object)
  fail!("missing M68k return column 24 in #{File.basename(object)}") unless dump.match?(/\bra=24\b/)
  fdes = parse_fdes(dump)
  fail!("expected #{expected_count} FDEs in #{File.basename(object)}, found #{fdes.length}") unless fdes.length == expected_count

  disassembly = run!(tools[:llvm_objdump], "--mcpu=M68040", "-d", "--no-show-raw-insn", object)
  functions = parse_disassembly(disassembly, symbols)
  by_start = fdes.to_h { |fde| [fde[:start], fde] }
  recovered = 0

  symbols.each do |name, start, size|
    fde = by_start[start]
    fail!("no FDE starts at #{name} (#{start.to_s(16)})") unless fde
    fail!("FDE range for #{name} does not match its symbol size") unless fde[:finish] == start + size

    function = functions.fetch(name)
    expected = expected_stack_states(function)
    fail!("no disassembled instructions for #{name}") if expected.empty?
    rows = fde[:rows]
    fail!("no decoded FDE rows for #{name}") if rows.empty?
    fail!("FDE entry row for #{name} does not start at the function") unless rows.first[:pc] == start
    fail!("FDE row for #{name} does not land on an instruction boundary") unless
      (rows.map { |row| row[:pc] } - expected.keys).empty?

    expected.each do |pc, cfa_offset|
      row = rows.select { |candidate| candidate[:pc] <= pc }.last
      fail!("missing CFI row at #{pc.to_s(16)} in #{name}") unless row
      unless row[:cfa_reg] == 15 && row[:cfa] == cfa_offset && row[:ra_offset] == -4
        fail!("wrong CFI at #{name}+0x#{(pc - start).to_s(16)}: expected CFA=r15+#{cfa_offset}, RA=CFA-4, got r#{row[:cfa_reg]}+#{row[:cfa]}, RA=CFA#{row[:ra_offset]}")
      end

      # Model a caller return address saved at entry SP. A correct row must
      # recover it from CFA-4 at every reachable instruction, including calls.
      entry_sp = 0x1000
      stack_depth = cfa_offset - 4
      current_sp = entry_sp - stack_depth
      cfa = current_sp + row[:cfa]
      memory = { entry_sp => 0x1badb002 }
      fail!("caller return address is not recoverable at #{name}+0x#{(pc - start).to_s(16)}") unless memory[cfa + row[:ra_offset]] == 0x1badb002
      recovered += 1
    end
  end

  [symbols.length, fdes.length, recovered]
end

def check_c_helper_object(object, tools)
  symbols = function_symbols(run!(tools[:llvm_nm], "--defined-only", "--format=posix", object))
  fail!("no C helper functions found in #{File.basename(object)}") if symbols.empty?
  dump = run!(tools[:readelf], "--debug-dump=frames-interp", object)
  fail!("C helper object #{File.basename(object)} lacks return column 24") unless dump.match?(/\bra=24\b/)
  fdes = parse_fdes(dump)
  fail!("#{File.basename(object)} has #{symbols.length} function symbols but #{fdes.length} FDEs") unless fdes.length == symbols.length
  fdes.each do |fde|
    fail!("empty FDE in #{File.basename(object)}") unless fde[:finish] > fde[:start]
    fail!("missing decoded rows in #{File.basename(object)}") if fde[:rows].empty?
    fail!("unrecoverable return address in #{File.basename(object)}") unless
      fde[:rows].all? { |row| row[:ra_offset] == -4 }
  end
  [symbols.length, fdes.length]
end

totals = { asm_functions: 0, asm_fdes: 0, call_sites: 0, c_helpers: 0, c_helper_fdes: 0 }
Dir.mktmpdir("m68k-runtime-cfi") do |temporary_directory|
  ASM_FUNCTION_COUNTS.each do |filename, expected_count|
    source = File.join(ROOT, "compiler-rt/lib/builtins/m68k", filename)
    object = File.join(temporary_directory, filename.sub(/\.S\z/, ".o"))
    run!(options[:llvm_mc], "-triple=m68k-unknown-linux-gnu", "-mcpu=M68040", "-filetype=obj", "-o", object, source)
    functions, fdes, recovered = check_assembly_object(object, expected_count, options)
    totals[:asm_functions] += functions
    totals[:asm_fdes] += fdes
    totals[:call_sites] += recovered
  end

  C_HELPERS.each do |filename|
    source = File.join(ROOT, "compiler-rt/lib/builtins", filename)
    object = File.join(temporary_directory, File.basename(filename).sub(/\.c\z/, ".o"))
    run!(options[:clang], "--target=m68k-unknown-linux-gnu", "-mcpu=M68040", "-mhard-float", "-malign-int", "-ffreestanding", "-fno-stack-protector", "-O3", "-fasynchronous-unwind-tables", "-c", source, "-o", object)
    functions, fdes = check_c_helper_object(object, options)
    totals[:c_helpers] += functions
    totals[:c_helper_fdes] += fdes
  end
end

puts "verified #{totals[:asm_functions]} assembly functions / #{totals[:asm_fdes]} FDEs, caller recovery at #{totals[:call_sites]} reachable instruction PCs, and #{totals[:c_helpers]} C helper functions / #{totals[:c_helper_fdes]} FDEs"
