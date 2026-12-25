# frozen_string_literal: true

# /internal/version answers only behind MASTER_INTERNAL_TOKEN. Three apps test it,
# and each has to set the token for one test and put the previous value back, or
# a later test in the same process sees a token it never set.
module InternalToken
  TOKEN = "internal-version-test-token"

  def install_internal_token!
    @previous_token = ENV["MASTER_INTERNAL_TOKEN"]
    ENV["MASTER_INTERNAL_TOKEN"] = TOKEN
  end

  def restore_internal_token!
    if @previous_token.nil?
      ENV.delete("MASTER_INTERNAL_TOKEN")
    else
      ENV["MASTER_INTERNAL_TOKEN"] = @previous_token
    end
  end
end
