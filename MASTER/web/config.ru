# frozen_string_literal: true

require_relative "../lib/master"
require_relative "../lib/master/web"

run Master::Web.public_from_env
