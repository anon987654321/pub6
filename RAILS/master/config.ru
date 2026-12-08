# frozen_string_literal: true

require_relative "../../MASTER/lib/master"
require_relative "../../MASTER/lib/master/web"

run Master::Web.public_from_env
