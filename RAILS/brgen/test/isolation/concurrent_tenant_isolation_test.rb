# frozen_string_literal: true

require "test_helper"

# D1 acceptance runs tenant scopes in separate threads and database
# connections. Transactions are disabled because another connection cannot
# observe setup rows held inside the test connection's transaction.
class ConcurrentTenantIsolationTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    Brgen::CitySeed.sync!
    @bergen = City.find_by!(domain: "brgen.no")
    @oshlo = City.find_by!(domain: "oshlo.no")
    token = SecureRandom.hex(6)
    @bergen_user = create_user(@bergen, "bergen-#{token}@example.com")
    @oshlo_user = create_user(@oshlo, "oshlo-#{token}@example.com")
    @bergen_post = create_post(@bergen, @bergen_user, "bergen-#{token}")
    @oshlo_post = create_post(@oshlo, @oshlo_user, "oshlo-#{token}")
  end

  teardown do
    ActsAsTenant.without_tenant do
      Post.where(id: [ @bergen_post&.id, @oshlo_post&.id ].compact).destroy_all
      User.where(id: [ @bergen_user&.id, @oshlo_user&.id ].compact).destroy_all
    end
    ActsAsTenant.current_tenant = nil
  end

  test "concurrent tenant scopes cannot read or update another city's post" do
    ready = Queue.new
    release = Queue.new
    results = Queue.new
    errors = Queue.new

    threads = [
      [ @bergen, @bergen_post, @oshlo_post ],
      [ @oshlo, @oshlo_post, @bergen_post ],
    ].map do |city, own_post, foreign_post|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ActsAsTenant.with_tenant(city) do
            ready << true
            release.pop
            visible = Post.where(id: [ own_post.id, foreign_post.id ]).pluck(:id)
            foreign_updates = Post.where(id: foreign_post.id).update_all(updated_at: Time.current)
            results << [ city.id, ActsAsTenant.current_tenant.id, visible, foreign_updates ]
          end
          results << [ :restored, ActsAsTenant.current_tenant ]
        end
      rescue StandardError => error
        errors << error
      ensure
        ActsAsTenant.current_tenant = nil
      end
    end

    2.times { ready.pop }
    2.times { release << true }
    threads.each(&:join)
    raise errors.pop unless errors.empty?

    observations = 4.times.map { results.pop }
    scoped = observations.reject { |row| row.first == :restored }
    restored = observations.select { |row| row.first == :restored }

    assert_equal 2, scoped.size
    assert_equal 2, restored.size
    assert restored.all? { |row| row.last.nil? }, "with_tenant must restore each thread's empty context"
    scoped.each do |city_id, current_id, visible, foreign_updates|
      expected_post = city_id == @bergen.id ? @bergen_post : @oshlo_post
      assert_equal city_id, current_id
      assert_equal [ expected_post.id ], visible
      assert_equal 0, foreign_updates, "tenant scope must make a cross-city update a no-op"
    end
  end

  test "without_tenant restores each thread's tenant after an exception" do
    errors = Queue.new
    restored = Queue.new

    [ @bergen, @oshlo ].map do |city|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ActsAsTenant.with_tenant(city) do
            assert_raises(RuntimeError) do
              ActsAsTenant.without_tenant { raise "injected failure" }
            end
            restored << [ city.id, ActsAsTenant.current_tenant&.id ]
          end
        end
      rescue StandardError => error
        errors << error
      ensure
        ActsAsTenant.current_tenant = nil
      end
    end.each(&:join)

    raise errors.pop unless errors.empty?
    assert_equal [ [ @bergen.id, @bergen.id ], [ @oshlo.id, @oshlo.id ] ].sort,
                 2.times.map { restored.pop }.sort
  end

  private

  def create_user(city, email)
    ActsAsTenant.with_tenant(city) do
      User.create!(email_address: email, password: "password123", city: city)
    end
  end

  def create_post(city, user, title)
    ActsAsTenant.with_tenant(city) do
      Post.create!(title: title, content: "tenant isolation fixture", user: user, city: city)
    end
  end
end
