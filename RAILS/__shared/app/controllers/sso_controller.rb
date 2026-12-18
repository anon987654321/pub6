# frozen_string_literal: true

class SsoController < ::ApplicationController
  include Shared::SsoConsume
  include Shared::SsoUserProvisioning
end
