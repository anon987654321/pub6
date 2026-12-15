# frozen_string_literal: true

class DeclutterDashboard
  def initialize(user)
    @user = user
  end

  def summary
    items = @user.items
    active = items.active_wardrobe
    released = items.where(lifecycle_state: %w[released donated sold recycled])

    {
      total_items: items.count,
      active_items: active.count,
      declutter_box: items.declutter_box.count,
      sentimental_archive: items.sentimental.count,
      released_items: released.count,
      never_worn: active.never_worn.count,
      duplicate_groups: DuplicateDetector.new(@user).groups.count,
      amount_recovered: @user.declutter_outcomes.sum(:amount_recovered_cents).to_i / 100.0,
      top_candidates: top_candidates,
      matrix: matrix,
    }
  end

  private

  def top_candidates
    scores.sort_by { |_item, score| -score[:total_release_score] }.first(12).map(&:first)
  end

  def matrix = scores.map { |_item, score| score[:quadrant] }.tally

  # Each active garment scored once. The duplicates are counted up front: a
  # score on its own reads the whole wardrobe to count them.
  def scores
    @scores ||= begin
      items = @user.items.active_wardrobe.includes(:declutter_review, :sustainability_metric, :photos_attachments).to_a
      alike = items.map(&:duplicate_key).tally
      items.map { |item| [ item, item.declutter_score(alike: alike.fetch(item.duplicate_key)) ] }
    end
  end
end
