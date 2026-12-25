# frozen_string_literal: true

# Building the guest the prune job meets: an account with a password digest and
# a backdated created_at. Both apps run the same job, so both build the same
# guest the same way.
module GuestUsers
  def build_guest(created_at:)
    user = User.new(email_address: "guest_#{SecureRandom.hex(6)}@guest.local", guest: true)
    user.password_digest = BCrypt::Password.create("x", cost: BCrypt::Engine::MIN_COST)
    user.save!
    user.update_column(:created_at, created_at)
    user
  end
end
