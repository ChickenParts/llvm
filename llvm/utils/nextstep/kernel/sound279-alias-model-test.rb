require 'minitest/autorun'
require_relative 'sound279-alias-model'

class Sound279AliasModelTest < Minitest::Test
  def test_owner_bound_aliases_keep_legacy_and_sdk_routing_separate
    routes = Sound279AliasModel.new
    routes.acquire(:a)
    routes.acquire(:b)
    a = routes.get_stream(:a, :out44)
    b = routes.get_stream(:b, :out44)
    refute_equal a, b
    assert_equal a, routes.get_stream(:a, :out44)
    assert_equal :a, routes.route(a, :legacy)
    assert_equal :b, routes.route(b, :sdk31, :b)
    assert_raises(Sound279AliasModel::OwnerMismatch) { routes.route(a, :sdk31, :b) }
  end

  def test_release_revokes_only_departing_alias_and_last_owner_state
    routes = Sound279AliasModel.new
    routes.acquire(:a)
    routes.acquire(:b)
    a = routes.get_stream(:a, :out44)
    b = routes.get_stream(:b, :out44)
    routes.release(:a)
    assert_raises(Sound279AliasModel::UnknownAlias) { routes.route(a, :legacy) }
    assert_equal :b, routes.route(b, :legacy)
    assert routes.shared_active?
    routes.release(:b)
    refute routes.shared_active?
    assert_raises(Sound279AliasModel::UnknownAlias) { routes.route(b, :legacy) }
  end

  def test_inflight_work_defers_last_owner_teardown
    routes = Sound279AliasModel.new
    routes.acquire(:a)
    name = routes.get_stream(:a, :out44)
    token = routes.hold(name)
    routes.release(:a)
    assert_equal :draining, routes.state(:a)
    assert routes.shared_active?
    assert_raises(Sound279AliasModel::UnknownAlias) { routes.route(name, :legacy) }
    routes.finish(token)
    assert_equal :dead, routes.state(:a)
    refute routes.shared_active?
  end

  def test_draining_owner_keeps_peer_live_and_cannot_reuse_token
    routes = Sound279AliasModel.new
    routes.acquire(:a)
    routes.acquire(:b)
    a = routes.get_stream(:a, :out44)
    b = routes.get_stream(:b, :out44)
    token = routes.hold(a)
    routes.release(:a)
    assert_equal :b, routes.route(b, :sdk31, :b)
    assert_raises(ArgumentError) { routes.acquire(:a) }
    routes.finish(token)
    assert_raises(ArgumentError) { routes.finish(token) }
    assert_equal :b, routes.route(b, :legacy)
  end
  def test_new_owner_lifetime_does_not_revalidate_old_alias
    routes = Sound279AliasModel.new
    routes.acquire(:a)
    old = routes.get_stream(:a, :out44)
    routes.release(:a)
    routes.acquire(:a)
    current = routes.get_stream(:a, :out44)
    refute_equal old, current
    assert_raises(Sound279AliasModel::UnknownAlias) { routes.route(old, :legacy) }
    assert_equal :a, routes.route(current, :sdk31, :a)
  end

end
