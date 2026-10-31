require 'minitest/autorun'
require_relative 'sound279-alias-model'
require_relative 'sound279-queue-model'

class Sound279QueueModelTest < Minitest::Test
  def setup
    @routes = Sound279AliasModel.new
    @routes.acquire(:a)
    @routes.acquire(:b)
    @a = @routes.get_stream(:a, :out44)
    @b = @routes.get_stream(:b, :out44)
  end

  def test_abort_with_equal_tags_does_not_change_peer_work
    queue = Sound279QueueModel.new(@routes)
    a = queue.enqueue(@a, :sdk31, :a, 7)
    b = queue.enqueue(@b, :sdk31, :b, 7)
    queue.abort(@a, :sdk31, :a, 7)
    assert_equal :aborted, queue.complete(a)
    assert_equal :completed, queue.complete(b)
    assert_equal 1, queue.completed(@b)
    assert_equal 0, queue.completed(@a)
  end

  def test_closing_owner_waits_for_its_inflight_event_not_peer
    queue = Sound279QueueModel.new(@routes)
    a = queue.enqueue(@a, :legacy, nil, 7)
    b = queue.enqueue(@b, :sdk31, :b, 7)
    @routes.release(:a)
    assert_equal :draining, @routes.state(:a)
    assert_equal :completed, queue.complete(b)
    assert_equal :draining, @routes.state(:a)
    assert_equal :completed, queue.complete(a)
    assert_equal :dead, @routes.state(:a)
    assert_equal :live, @routes.state(:b)
  end
  def test_wrong_sdk_owner_cannot_abort_selected_stream
    queue = Sound279QueueModel.new(@routes)
    a = queue.enqueue(@a, :sdk31, :a, 7)
    assert_raises(Sound279AliasModel::OwnerMismatch) { queue.abort(@a, :sdk31, :b, 7) }
    assert_equal :completed, queue.complete(a)
    assert_equal 1, queue.completed(@a)
  end

end
