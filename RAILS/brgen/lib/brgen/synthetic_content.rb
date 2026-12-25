# frozen_string_literal: true

module Brgen
  # The invented residents and posts the seeders once wrote into a public
  # database, and their removal. New ones are refused by DemoMode.
  #
  # A row matches when the seeder stamped it (seed_origin, written at creation
  # and never settable through registration) or, for rows the pre-stamp
  # seeders wrote, when a seeder's own address and username match or a post's
  # words are the seed text verbatim. A real person's post that mentions the
  # same thing never matches.
  #
  # Accounts go the way a member's own deletion goes: hidden everywhere at once,
  # restorable for 30 days, then erased by UserPurgeJob. Posts and comments are
  # stamped removed_at.
  class SyntheticContent
    BULK_EMAIL = /\Aseed(\d+)@/
    CITY_EMAIL = /\Aseed_[a-z0-9-]+_\d+@/
    SCRAPED_EMAIL = /\A(?:reddit-seed|seed-[0-9a-f]{12})@/
    LATIN = /\b(?:dolor|ipsum|voluptat|eveniet|iusto|aliquid|tenetur|suscipit|eligendi|consequatur|repellendus|necessitatibus|quisquam)/i
    LATIN_WORDS = 2

    def self.account?(seed_origin: nil, email:, username:)
      return true if seed_origin.present?

      email = email.to_s.downcase
      return demo_addresses.include?(email) if demo_handles.include?(username.to_s)
      return true if email.match?(CITY_EMAIL) || email.match?(SCRAPED_EMAIL)

      index = email[BULK_EMAIL, 1]
      index.present? && username.to_s.match?(/\Aseed#{index}_|_#{index}\z/)
    end

    def self.demo_handles = @demo_handles ||= BergenDemoSeeder::USERS.to_set(&:last)
    def self.demo_addresses = @demo_addresses ||= demo_handles.to_set { |handle| "#{handle}@brgen.no" }

    def self.text?(content)
      text = content.to_s.strip
      return false if text.empty?

      written_texts.include?(text) || composed?(text) || text.scan(LATIN).size >= LATIN_WORDS
    end

    def self.written_texts
      @written_texts ||= [
        BergenDemoSeeder::LIVE_NOTES.pluck(:body),
        (BergenDemoSeeder::FEATURED_POSTS + BergenDemoSeeder::POSTS).pluck(:content),
        CityContent::POSTS_BY_DOMAIN.values.flatten(1).map { |_title, content, _comments| content },
        PlausibleContent::Prose::NORWEGIAN_POST_STORIES,
        PlausibleContent::Prose::ENGLISH_POST_STORIES,
      ].flatten.compact.to_set(&:strip)
    end

    # PlausibleContent.post_body joins an opener and a closer.
    def self.composed?(text)
      prose = PlausibleContent::Prose
      [ [ prose::NORWEGIAN_POST_OPENERS, prose::NORWEGIAN_POST_CLOSERS ],
        [ prose::ENGLISH_POST_OPENERS, prose::ENGLISH_POST_CLOSERS ] ].any? do |openers, closers|
        openers.any? { |opener| text.start_with?("#{opener} ") && closers.include?(text.delete_prefix("#{opener} ")) }
      end
    end

    def counts
      { accounts: account_ids.size, posts: posts.count, comments: comments.count, votes: votes.count }
    end

    def remove!
      before = counts
      now = Time.current
      votes.find_each(&:destroy!)
      posts.update_all(removed_at: now, updated_at: now)
      comments.update_all(removed_at: now, updated_at: now)
      User.where(id: account_ids).find_each(&:schedule_deletion!)
      before
    end

    private

    # A guest row is minted per visitor and carries no address, so it is never
    # loaded; the rest is read in plain columns. Stamped accounts surface in
    # the candidate set whatever their address, and account? settles them.
    def account_ids
      @account_ids ||= User.where(deletion_scheduled_at: nil)
                           .where("seed_origin IS NOT NULL OR email_address LIKE 'seed%' OR email_address LIKE 'reddit-seed@%' OR username IN (?)", self.class.demo_handles.to_a)
                           .pluck(:id, :email_address, :username, :seed_origin)
                           .filter_map { |id, email, username, origin| id if self.class.account?(seed_origin: origin, email:, username:) }
    end

    def posts
      Post.kept.where(user_id: account_ids).or(Post.kept.where(id: written_post_ids))
    end

    def written_post_ids
      @written_post_ids ||= Post.kept.pluck(:id, :content).filter_map { |id, content| id if self.class.text?(content) }
    end

    def comments = Comment.kept.where(user_id: account_ids)
    def votes = Vote.where(user_id: account_ids)
  end
end
