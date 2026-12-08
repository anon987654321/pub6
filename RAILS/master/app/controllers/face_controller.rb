# frozen_string_literal: true

# Rails owns routing and HTTP lifecycle; MASTER owns authorization, inference,
# and the exact face bytes used by the shared content-security policy.
class FaceController < ActionController::Metal
  def serve
    runtime = Rails.application.config.x.master_runtime.call
    status, headers, body = runtime.call(request.env)
    self.status = status
    headers.each { |name, value| response.headers[name] = value }
    self.response_body = body
  end
end
