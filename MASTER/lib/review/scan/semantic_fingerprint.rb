# frozen_string_literal: true

require "digest"

module Master
  module Review
    module Scan
      # A finding belongs to the exact bytes that its detector reviewed.
      # Structural counts miss changes to values, operators and method bodies.
      # Scanner and repair must share this one source-identity function.
      module SemanticFingerprint
        module_function

        def for(code) = Digest::SHA256.hexdigest(code)
      end
    end
  end
end
