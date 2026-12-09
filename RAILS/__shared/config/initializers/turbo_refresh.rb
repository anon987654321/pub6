# frozen_string_literal: true

# ApplicationController declares +turbo_refreshes_with+ at class level, but
# turbo-rails only defines the helper for views, where it provides the two meta
# tags for :head.
#
# The declaration has to reach the view context that renders the layout. The
# controller's `helpers` proxy is a different view context, so tags provided
# there reach no page and Turbo refreshes with its defaults: replace, and
# scroll to the top.
ActiveSupport.on_load(:action_controller_base) do
  class_attribute :turbo_refresh_preference, instance_writer: false, default: nil

  def self.turbo_refreshes_with(method = :replace, scroll: :reset)
    self.turbo_refresh_preference = { method:, scroll: }
  end

  def view_context
    super.tap do |view|
      view.turbo_refreshes_with(**turbo_refresh_preference) if turbo_refresh_preference
    end
  end
end
