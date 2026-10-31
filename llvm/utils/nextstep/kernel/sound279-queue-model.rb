# Candidate host-only owner-scoped event model. It is not an audio mixer,
# scheduler, DMA implementation, or claim of retained callback ordering.
class Sound279QueueModel
  def initialize(routes)
    @routes = routes
    @events = {}
    @completed = Hash.new(0)
    @next_event = 0
  end

  def enqueue(name, wire, owner, tag)
    selected = @routes.route(name, wire, owner)
    hold = @routes.hold(name)
    @next_event += 1
    @events[@next_event] = { alias: name, owner: selected, tag: tag,
                             hold: hold, aborted: false }
    @next_event
  end

  def abort(name, wire, owner, tag)
    selected = @routes.route(name, wire, owner)
    @events.each_value do |event|
      next unless event[:owner] == selected && (tag == 0 || event[:tag] == tag)
      event[:aborted] = true
    end
  end

  def complete(id)
    event = @events.delete(id) { raise ArgumentError, 'unknown event' }
    @routes.finish(event[:hold])
    return :aborted if event[:aborted]
    @completed[event[:alias]] += 1
    :completed
  end

  def completed(name)
    @completed[name]
  end
end
