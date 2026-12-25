# frozen_string_literal: true

require "test_helper"

# find_each stops at the first exception, and the next run meets the same row
# first. One order or refund that raises must not strand the ones after it.
class Marketplace::PayoutAndRefundJobsTest < ActiveJob::TestCase
  def row(id, seen, method, raises: false)
    Object.new.tap do |object|
      object.define_singleton_method(:id) { id }
      object.define_singleton_method(method) do
        raise "boom #{id}" if raises

        seen << id
      end
    end
  end

  def relation(rows)
    Object.new.tap { |object| object.define_singleton_method(:find_each) { |&block| rows.each(&block) } }
  end

  test "a receipt that raises does not stop the next order being confirmed" do
    seen = []
    rows = relation([ row(1, seen, :mark_delivered!, raises: true), row(2, seen, :mark_delivered!) ])
    scoped = Object.new.tap { |object| object.define_singleton_method(:receipt_overdue) { rows } }

    Marketplace::Order.stub(:strict_loading, scoped) { Marketplace::ConfirmReceiptJob.perform_now }

    assert_equal [ 2 ], seen
  end

  test "a refund that raises does not stop the next return being refunded" do
    seen = []
    rows = relation([ row(1, seen, :retry_refund!, raises: true), row(2, seen, :retry_refund!) ])
    owed = Object.new.tap { |object| object.define_singleton_method(:strict_loading) { |_flag| rows } }

    Marketplace::Return.stub(:refund_owed, owed) { Marketplace::RefundReturnsJob.perform_now }

    assert_equal [ 2 ], seen
  end
end
