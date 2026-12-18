# frozen_string_literal: true

module Shared
  # The affiliate unit disappears without an error when the catalogue is empty
  # or old: the helper returns no deals and the partial renders nothing. That
  # is the right behaviour for a reader and the wrong behaviour for the
  # operator, because a failed snapshot export looks exactly like "nobody has
  # inventory today". This turns the silent state into a named one.
  module AffiliateHealth
    MAX_AGE = 2.days

    module_function

    def snapshot(now: Time.current)
      return unavailable unless AffiliateProduct.table_exists?

      scope = AffiliateProduct.sellable.real.where(source: "tradedoubler")
      count = scope.count
      newest = scope.maximum(:last_seen_at)
      age = newest ? now - newest : nil
      state = if count.zero?
        :empty
      elsif age && age > MAX_AGE
        :stale
      else
        :ok
      end
      { state:, count:, newest:, age: }
    rescue ActiveRecord::StatementInvalid
      unavailable
    end

    def alert?(snapshot: snapshot())
      snapshot.fetch(:state) != :ok
    end

    def message(app:, snapshot: snapshot())
      case snapshot.fetch(:state)
      when :empty
        "#{app} affiliate catalogue is empty: no fresh TradeDoubler products"
      when :stale
        hours = (snapshot.fetch(:age).to_i / 1.hour).round
        "#{app} affiliate catalogue is stale: newest product is #{hours}h old"
      else
        "#{app} affiliate catalogue is unavailable"
      end
    end

    def unavailable
      { state: :unavailable, count: 0, newest: nil, age: nil }
    end
  end
end
