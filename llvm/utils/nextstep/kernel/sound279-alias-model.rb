# Host-only candidate output-port routing and reference-lifetime model. Alias
# identity is not claimed to match retained Mach-port semantics. This is not
# kernel code, and it does not implement queues, rights, or synchronization.
class Sound279AliasModel
  class OwnerMismatch < StandardError; end
  class UnknownAlias < StandardError; end

  def initialize
    @owners = {}
    @aliases = {}
    @holds = {}
    @next_alias = 0
    @next_hold = 0
  end

  def acquire(owner)
    raise ArgumentError, 'duplicate owner' if @owners.key?(owner)
    @owners[owner] = { state: :live, streams: {}, refs: 0 }
  end

  def get_stream(owner, kind)
    record = @owners.fetch(owner)
    raise ArgumentError, 'owner closing' unless record.fetch(:state) == :live
    record.fetch(:streams)[kind] ||= begin
      @next_alias += 1
      @aliases[@next_alias] = owner
      @next_alias
    end
  end

  def route(name, wire, owner = nil)
    selected = @aliases.fetch(name) { raise UnknownAlias }
    case wire
    when :legacy
      selected
    when :sdk31
      raise OwnerMismatch unless selected == owner
      selected
    else
      raise ArgumentError, 'unknown wire'
    end
  end

  def hold(name)
    owner = @aliases.fetch(name) { raise UnknownAlias }
    @owners.fetch(owner)[:refs] += 1
    @next_hold += 1
    @holds[@next_hold] = owner
    @next_hold
  end

  def finish(token)
    owner = @holds.delete(token) { raise ArgumentError, 'unknown hold' }
    record = @owners.fetch(owner)
    record[:refs] -= 1
    @owners.delete(owner) if record[:state] == :draining && record[:refs].zero?
  end

  def release(owner)
    record = @owners.fetch(owner)
    raise ArgumentError, 'owner closing' unless record[:state] == :live
    record[:streams].each_value { |name| @aliases.delete(name) }
    record[:state] = :draining
    @owners.delete(owner) if record[:refs].zero?
  end

  def state(owner)
    @owners.key?(owner) ? @owners.fetch(owner).fetch(:state) : :dead
  end

  def shared_active?
    !@owners.empty?
  end
end
