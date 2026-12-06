# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = user_from_session || reject_unauthorized_connection
    end

    private
      def user_from_session
        session = Session.find_by(id: cookies.signed[:session_id])
        session&.user
      end
  end
end
