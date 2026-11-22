# Reference parser and stack accounting for the Clang IA-16 DOS CRT.
module IA16DOSStartup
  ENVIRONMENT_MAX_BYTES = 4096
  ENVIRONMENT_MAX_ENTRIES = 128
  PROGRAM_PATH_MAX_BYTES = 260
  COMMAND_TAIL_MAX_BYTES = 126
  ARGUMENT_COUNT_MAX = 64 # Includes argv[0].
  ARGUMENT_SCRATCH_BYTES = 128
  DEFAULT_STACK_RESERVE = 1024
  ENTRY_STACK_MINIMUM = 128
  SEGMENT_BYTES = 65_536

  PROFILES = {
    tiny:    { near_data_pointer_bytes: 2, far_data_pointer_bytes: 0,
               near_code_return_bytes: 2 },
    small:   { near_data_pointer_bytes: 2, far_data_pointer_bytes: 0,
               near_code_return_bytes: 2 },
    medium:  { near_data_pointer_bytes: 2, far_data_pointer_bytes: 0,
               near_code_return_bytes: 4 },
    compact: { near_data_pointer_bytes: 2, far_data_pointer_bytes: 4,
               near_code_return_bytes: 2 },
    large:   { near_data_pointer_bytes: 2, far_data_pointer_bytes: 4,
               near_code_return_bytes: 4 }
  }.freeze

  class ContractError < StandardError
    attr_reader :reason

    def initialize(reason, message = nil)
      @reason = reason
      super(message || reason.to_s)
    end
  end

  Environment = Struct.new(:entries, :environment_bytes, :program_path,
                           :program_path_bytes, :copied_bytes, :padding_bytes,
                           :argv0_source,
                           keyword_init: true)
  Arguments = Struct.new(:arguments, :argc, :scratch_bytes, keyword_init: true)
  Account = Struct.new(:model, :environment_entries, :environment_bytes,
                       :program_path_bytes, :argc, :argument_scratch_bytes,
                       :copied_environment_bytes, :near_environment_vector_bytes,
                       :near_argument_vector_bytes, :far_environment_vector_bytes,
                       :far_argument_vector_bytes, :main_argument_bytes,
                       :null_environment_padding_bytes,
                       :main_call_bytes, :startup_stack_bytes, :reserve_bytes,
                       :required_stack_bytes, keyword_init: true)
  Decision = Struct.new(:accepted, :reason, :available_stack_bytes,
                        :required_stack_bytes, keyword_init: true)

  module_function

  def segment_range?(offset, length)
    offset.is_a?(Integer) && length.is_a?(Integer) &&
      offset >= 0 && offset < SEGMENT_BYTES && length >= 0 &&
      offset + length <= SEGMENT_BYTES
  end

  def parse_environment(environment, dos_major:)
    return Environment.new(entries: [], environment_bytes: 0,
                           program_path: nil, program_path_bytes: 0,
                           copied_bytes: 0, padding_bytes: 4,
                           argv0_source: :psp_empty) if environment.nil?

    bytes = environment.b
    terminator = bytes.index("\0\0".b)
    unless terminator && terminator + 2 <= ENVIRONMENT_MAX_BYTES
      if bytes.bytesize >= ENVIRONMENT_MAX_BYTES
        raise ContractError.new(:environment_bytes,
                                "environment block exceeds #{ENVIRONMENT_MAX_BYTES} bytes")
      end
      raise ContractError.new(:environment_terminator,
                              'environment lacks a bounded double-NUL terminator')
    end

    environment_bytes = terminator + 2
    entries = if terminator.zero?
                []
              else
                bytes.byteslice(0, terminator).split("\0".b, -1)
              end
    if entries.any?(&:empty?)
      raise ContractError.new(:environment_terminator,
                              'environment contains an empty entry before its terminator')
    end
    if entries.length > ENVIRONMENT_MAX_ENTRIES
      raise ContractError.new(:environment_entries,
                              "environment has more than #{ENVIRONMENT_MAX_ENTRIES} entries")
    end

    path = nil
    path_bytes = 0
    trailer_bytes = 0
    if dos_major >= 3
      unless segment_range?(environment_bytes, 2) && bytes.bytesize >= environment_bytes + 2
        raise ContractError.new(:program_path_trailer,
                                'DOS 3+ environment lacks its bounded program-path trailer')
      end
      trailing_strings = bytes.byteslice(environment_bytes, 2).unpack1('v')
      unless trailing_strings == 1
        raise ContractError.new(:program_path_count,
                                'DOS 3+ environment must contain one trailing program path')
      end
      path_offset = environment_bytes + 2
      path_window_bytes = [PROGRAM_PATH_MAX_BYTES,
                           bytes.bytesize - path_offset,
                           SEGMENT_BYTES - path_offset].min
      path_window = bytes.byteslice(path_offset, path_window_bytes) || ''.b
      terminator_offset = path_window.index("\0".b)
      unless terminator_offset
        reason = path_window.bytesize == PROGRAM_PATH_MAX_BYTES ? :program_path_bytes :
          :program_path_trailer
        raise ContractError.new(reason,
                                "program path lacks a NUL within #{PROGRAM_PATH_MAX_BYTES} bytes")
      end
      path_bytes = terminator_offset + 1
      unless segment_range?(path_offset, path_bytes)
        raise ContractError.new(:program_path_trailer,
                                'program-path string exceeds the environment segment')
      end
      path_with_nul = path_window.byteslice(0, path_bytes)
      path = path_with_nul.byteslice(0, path_bytes - 1)
      trailer_bytes = 2 + path_bytes
    end

    copied_bytes = environment_bytes + trailer_bytes
    unless segment_range?(0, copied_bytes)
      raise ContractError.new(:environment_segment_wrap,
                              'environment copy wraps its 64KB segment')
    end

    Environment.new(entries: entries, environment_bytes: environment_bytes,
                    program_path: path, program_path_bytes: path_bytes,
                    copied_bytes: copied_bytes, padding_bytes: 0,
                    argv0_source: path ? :environment_path : :psp_empty)
  end

  def parse_command_tail(psp_command_tail)
    bytes = psp_command_tail.b
    length = bytes.getbyte(0)
    raise ContractError.new(:command_tail_terminator,
                            'PSP command tail lacks a length byte') unless length
    if length > COMMAND_TAIL_MAX_BYTES
      raise ContractError.new(:command_tail_bytes,
                              "PSP command tail exceeds #{COMMAND_TAIL_MAX_BYTES} bytes")
    end
    unless bytes.bytesize >= length + 2 && bytes.getbyte(length + 1) == 13
      raise ContractError.new(:command_tail_terminator,
                              'PSP command-tail CR does not match its length byte')
    end

    body = bytes.byteslice(1, length)
    if body.include?("\r".b) || body.include?("\0".b)
      raise ContractError.new(:command_tail_terminator,
                              'command tail contains an early CR or NUL byte')
    end

    arguments = decode_arguments(body)
    argc = arguments.length + 1
    if argc > ARGUMENT_COUNT_MAX
      raise ContractError.new(:argument_count,
                              "command tail produces more than #{ARGUMENT_COUNT_MAX} arguments")
    end
    scratch_bytes = arguments.sum { |argument| argument.bytesize + 1 }
    if scratch_bytes > ARGUMENT_SCRATCH_BYTES
      raise ContractError.new(:argument_scratch,
                              "parsed command tail exceeds #{ARGUMENT_SCRATCH_BYTES} bytes")
    end

    Arguments.new(arguments: arguments, argc: argc, scratch_bytes: scratch_bytes)
  end

  def account(model:, environment:, dos_major:, psp_command_tail:,
              reserve_bytes: DEFAULT_STACK_RESERVE)
    profile = PROFILES[model.to_sym]
    raise ContractError.new(:memory_model, "unknown DOS memory model #{model.inspect}") unless profile
    unless reserve_bytes.is_a?(Integer) && reserve_bytes >= 0
      raise ContractError.new(:stack_cost_overflow, 'stack reserve must be a non-negative integer')
    end

    env = parse_environment(environment, dos_major: dos_major)
    args = parse_command_tail(psp_command_tail)
    copied = align(env.copied_bytes, 2)
    near_env = (env.entries.length + 1) * profile.fetch(:near_data_pointer_bytes)
    near_argv = (args.argc + 1) * profile.fetch(:near_data_pointer_bytes)
    far_env = (env.entries.length + 1) * profile.fetch(:far_data_pointer_bytes)
    far_argv = (args.argc + 1) * profile.fetch(:far_data_pointer_bytes)
    main_arguments = profile.fetch(:far_data_pointer_bytes).zero? ? 6 : 10
    main_call = profile.fetch(:near_code_return_bytes)
    components = [copied, near_env, near_argv, far_env, far_argv,
                  env.padding_bytes, main_arguments, main_call]
    startup_stack = checked_sum(components)
    required = checked_sum([startup_stack, reserve_bytes])

    Account.new(model: model.to_sym,
                environment_entries: env.entries.length,
                environment_bytes: env.environment_bytes,
                program_path_bytes: env.program_path_bytes,
                argc: args.argc,
                argument_scratch_bytes: args.scratch_bytes,
                copied_environment_bytes: copied,
                near_environment_vector_bytes: near_env,
                near_argument_vector_bytes: near_argv,
                far_environment_vector_bytes: far_env,
                far_argument_vector_bytes: far_argv,
                main_argument_bytes: main_arguments,
                null_environment_padding_bytes: env.padding_bytes,
                main_call_bytes: main_call,
                startup_stack_bytes: startup_stack,
                reserve_bytes: reserve_bytes,
                required_stack_bytes: required)
  end

  def preflight(account, stack_top:, stack_floor:)
    unless stack_top.is_a?(Integer) && stack_top.between?(0, 0xffff) &&
           stack_floor.is_a?(Integer) && stack_floor.between?(0, 0xffff)
      return Decision.new(accepted: false, reason: :invalid_stack_boundary,
                          available_stack_bytes: 0,
                          required_stack_bytes: account.required_stack_bytes)
    end
    top = stack_top.zero? ? SEGMENT_BYTES : stack_top
    if top < stack_floor
      return Decision.new(accepted: false, reason: :invalid_stack_boundary,
                          available_stack_bytes: 0,
                          required_stack_bytes: account.required_stack_bytes)
    end
    available = top - stack_floor
    if available < ENTRY_STACK_MINIMUM
      return Decision.new(accepted: false, reason: :entry_stack_too_small,
                          available_stack_bytes: available,
                          required_stack_bytes: ENTRY_STACK_MINIMUM)
    end
    if available < account.required_stack_bytes
      return Decision.new(accepted: false, reason: :insufficient_stack,
                          available_stack_bytes: available,
                          required_stack_bytes: account.required_stack_bytes)
    end

    Decision.new(accepted: true, reason: nil, available_stack_bytes: available,
                 required_stack_bytes: account.required_stack_bytes)
  end

  def align(value, boundary)
    (value + boundary - 1) & -boundary
  end
  private_class_method :align

  def checked_sum(components)
    total = 0
    components.each do |component|
      total += component
      if total > 0xffff
        raise ContractError.new(:stack_cost_overflow,
                                'combined startup stack cost exceeds a 16-bit offset')
      end
    end
    total
  end
  private_class_method :checked_sum

  def decode_arguments(body)
    arguments = []
    cursor = 0
    while cursor < body.bytesize
      cursor += 1 while [9, 32].include?(body.getbyte(cursor))
      break if cursor >= body.bytesize

      if body.getbyte(cursor) == 34
        argument, cursor = decode_quoted(body, cursor + 1)
        arguments << argument
        next
      end

      argument = String.new(encoding: Encoding::BINARY)
      argument_finished = false
      loop do
        break if cursor >= body.bytesize
        byte = body.getbyte(cursor)
        if [9, 32].include?(byte)
          cursor += 1
          arguments << argument
          argument_finished = true
          break
        elsif byte == 34
          cursor += 1
          arguments << argument
          quoted, cursor = decode_quoted(body, cursor)
          arguments << quoted
          argument_finished = true
          break
        elsif byte == 92
          following = body.getbyte(cursor + 1)
          if following.nil?
            argument << '\\'.b
            cursor = body.bytesize
            arguments << argument
            argument_finished = true
            break
          elsif [9, 32].include?(following)
            argument << '\\'.b
            cursor += 2
            arguments << argument
            argument_finished = true
            break
          elsif following == 34
            argument << '"'.b
            cursor += 2
          elsif following == 92
            argument << '\\'.b
            cursor += 2
          else
            argument << '\\'.b << following
            cursor += 2
          end
        else
          argument << byte
          cursor += 1
        end
      end
      arguments << argument unless argument_finished
    end
    arguments
  end
  private_class_method :decode_arguments

  def decode_quoted(body, cursor)
    argument = String.new(encoding: Encoding::BINARY)
    while cursor < body.bytesize
      byte = body.getbyte(cursor)
      if byte == 34
        return [argument, cursor + 1]
      elsif byte == 92
        following = body.getbyte(cursor + 1)
        if following.nil?
          argument << '\\'.b
          return [argument, body.bytesize]
        elsif following == 34
          argument << '"'.b
          cursor += 2
        elsif following == 92
          argument << '\\'.b
          cursor += 2
        else
          argument << '\\'.b << following
          cursor += 2
        end
      else
        argument << byte
        cursor += 1
      end
    end
    [argument, cursor]
  end
  private_class_method :decode_quoted
end
