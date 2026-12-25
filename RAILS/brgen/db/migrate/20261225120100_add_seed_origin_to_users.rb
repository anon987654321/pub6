# Seed provenance becomes a column, not a guess. The seeders write
# seed_origin when they create an account, and registration cannot set it —
# the sign-up params never carried it and never will. The name-and-address
# patterns the matchers used to trust (seed12@, reddit-seed@, admin@,
# username "admin") retire as live evidence: this migration is the one
# backfill that applies them once, to the rows the pre-stamp seeders left,
# so after it runs a spoofed "admin_whatever" username proves nothing.
class AddSeedOriginToUsers < ActiveRecord::Migration[8.2]
  def up
    add_column :users, :seed_origin, :string

    ActsAsTenant.without_tenant do
      User.where(seed_origin: nil).find_each do |user|
        origin = legacy_origin(user)
        user.update_column(:seed_origin, origin) if origin
      end
    end
  end

  def down
    remove_column :users, :seed_origin
  end

  private

  # The patterns as the pre-stamp seeders wrote them, frozen here so this
  # migration never moves even if the seeder classes change later.
  def legacy_origin(user)
    email = user.email_address.to_s.downcase
    username = user.username.to_s

    if email.start_with?("admin@") || username == "admin" || username.start_with?("admin_")
      "legacy_admin"
    elsif email.match?(/\A(?:seed\d+@|seed_[a-z0-9-]+_\d+@|reddit-seed@|seed-[0-9a-f]{12}@)/)
      "legacy_seed"
    elsif Brgen::BergenDemoSeeder::USERS.map(&:last).include?(username)
      "legacy_demo"
    end
  end
end
