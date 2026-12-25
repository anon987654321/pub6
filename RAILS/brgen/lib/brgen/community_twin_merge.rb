# frozen_string_literal: true

module Brgen
  # Folds the seed-twin communities older seeders left behind into their
  # canonical sibling. The English-slug generations (food, music) and the
  # Norwegian canonicals (mat, musikk) resolved to the same localized name, so
  # /posts/new offered "Food" and "Mat", "Music" and "Musikk" as separate
  # entries, and every first-time poster saw the picker disagree with itself.
  #
  # Two passes, both conservative:
  #
  #   Slug aliases. A community whose slug is a known English alias merges
  #   into the same city's canonical slug when one exists — name need not
  #   match, because the alias generation predates the localized names.
  #
  #   Same-name twins. Communities sharing a name inside one city merge into
  #   the oldest, but only when every member of the group carries seed
  #   provenance. A person creating a community named "Mat" next to the
  #   seeded one made real content, not a twin, and is left alone.
  #
  # Seed provenance means the owning account carries seed_origin — the stamp
  # the seeders write when they create the account, backfilled once for the
  # rows the pre-stamp seeders left. A name like "admin" or an admin@ address
  # is a name, not evidence: before the stamp, a member who picked such a
  # name could make their own community mergeable by a seeder run.
  module CommunityTwinMerge
    ALIASES = { "food" => "mat", "music" => "musikk" }.freeze

    class << self
      def run!
        # acts_as_tenant scopes every query to the current city while one is
        # set, which would quietly narrow the merge to that city. The seeder
        # pattern (BergenDemoSeeder) is the same: fold cities without a
        # tenant, then let each group stay within its own city_id.
        ActsAsTenant.without_tenant do
          Community.includes(:user).to_a.group_by(&:city_id).each_value do |communities|
            merge_group!(communities)
          end
        end
      end

      def merge_group!(communities)
        communities.each do |twin|
          canonical_slug = ALIASES[twin.slug]
          next unless canonical_slug

          keeper = communities.find { |c| c.slug == canonical_slug && c.persisted? }
          merge_into!(keeper, twin) if keeper && seed_provenance?(twin)
        end

        communities.group_by(&:name).each_value do |twins|
          twins = twins.select(&:persisted?)
          next if twins.size < 2 || twins.any? { |c| !seed_provenance?(c) }

          keeper = twins.min_by(&:id)
          twins.reject { |c| c.id == keeper.id }.each { |twin| merge_into!(keeper, twin) }
        end
      end

      # Move a twin's rows to the keeper, dropping the row the keeper already
      # holds under the same key so the unique index never trips. The twin is
      # destroyed afterwards, so a membership leaves with `delete`: the
      # last-owner rule protects a community that stays, not one being folded.
      def relocate(model, keeper, twin, key, drop: :destroy!)
        model.where(community_id: twin.id).find_each do |row|
          if model.exists?(community_id: keeper.id, key => row.public_send(key))
            row.public_send(drop)
          else
            row.update!(community_id: keeper.id)
          end
        end
      end

      def seed_provenance?(community)
        community.user&.seed_origin.present?
      end

      def merge_into!(keeper, twin)
        Post.where(community_id: twin.id).update_all(community_id: keeper.id)
        relocate(CommunityMembership, keeper, twin, :user_id, drop: :delete)
        relocate(CommunityBan, keeper, twin, :user_id)
        relocate(CommunityWikiPage, keeper, twin, :slug)

        twin.icon.purge_later if twin.icon.attached?
        twin.banner.purge_later if twin.banner.attached?

        # counter_cache fires on the moves above, but a destroy path or a
        # duplicate collapse can still leave the cached count behind; read it
        # back from the table rather than trusting the arithmetic.
        keeper.update_columns(members_count: CommunityMembership.where(community_id: keeper.id).count)
        twin.destroy!
      end
    end
  end
end
