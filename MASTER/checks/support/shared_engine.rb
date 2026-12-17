# frozen_string_literal: true

module Deploy
  # An app mounts the shared engine when its Gemfile declares rails-shared.
  # Three instruments ask this question; one answer keeps them from drifting.
  module SharedEngine
    DECLARATION = 'gem "rails-shared"'

    module_function

    def mounted?(app_dir)
      gemfile = File.join(app_dir, "Gemfile")
      File.file?(gemfile) && declared?(File.read(gemfile, encoding: "UTF-8"))
    rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
      File.file?(gemfile) && declared?(File.binread(gemfile).force_encoding("UTF-8").scrub)
    end

    def declared?(gemfile_source)
      gemfile_source.include?(DECLARATION)
    end
  end
end
