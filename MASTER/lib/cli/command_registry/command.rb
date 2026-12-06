# frozen_string_literal: true

module Master
  module CLI
    module CommandRegistry
      class Command
        # Matches OpenCrabs' skill-level `review_check: true`: a command
        # opts in to requiring an explicit, deliberate confirmation before
        # its side effects run, even under otherwise-autonomous operation.
        # /commit is the consumer: it commits the named paths under a
        # model-written message, so a person confirms before git runs.
        CONFIRM_FLAG = "--confirm"
        KEYWORD_KINDS = %i[key keyreq].freeze
        CONTEXT = :ctx

        # The dispatcher a built verb reaches, so a test can prove it exists
        # without calling it.
        attr_reader :method_name

        def initialize(receiver = nil, method_name = nil, *args, review_check: false, **kwargs, &handler)
          @receiver = receiver
          @method_name = method_name
          @args = args
          @kwargs = kwargs
          @handler = handler
          @review_check = review_check
        end

        def call(ctx)
          return review_check_notice if @review_check && !confirmed?(ctx)

          ctx = strip_confirm_flag(ctx) if @review_check
          return @handler.call(ctx) if @handler

          return @receiver.public_send(@method_name, **dependency_kwargs(ctx)) unless positional_fit?

          kwargs = takes_ctx? ? @kwargs.merge(ctx:) : @kwargs
          @receiver.public_send(@method_name, *@args, **kwargs)
        end

        private

        def confirmed?(ctx)
          ctx.to_h.fetch(:args, "").to_s.strip.split(/\s+/).include?(CONFIRM_FLAG)
        end

        def strip_confirm_flag(ctx)
          hash = ctx.to_h
          cleaned = hash.fetch(:args, "").to_s.strip.split(/\s+/).reject { |tok| tok == CONFIRM_FLAG }.join(" ")
          hash.merge(args: cleaned)
        end

        def review_check_notice
          "review_check: this command has side effects and needs explicit confirmation - " \
            "re-run with #{CONFIRM_FLAG} to proceed"
        end

        # The handler's signature decides the call shape. Guessing it from the ArgumentError a
        # first call raised re-ran a command whose own body raised one, side effects and all.
        def signature
          @receiver.method(@method_name).parameters
        rescue NameError
          [[:rest], [:keyrest]]
        end

        def takes_ctx?
          signature.any? { |kind, name| kind == :keyrest || (KEYWORD_KINDS.include?(kind) && name == CONTEXT) }
        end

        # The registered positional args satisfy the method, and no keyword other than the context is required.
        def positional_fit?
          kinds = signature.map(&:first)
          count = @args.size
          return false if count < kinds.count(:req)
          return false unless kinds.include?(:rest) || count <= kinds.count(:req) + kinds.count(:opt)

          signature.none? { |kind, name| kind == :keyreq && name != CONTEXT && !@kwargs.key?(name) }
        end

        def dependency_kwargs(ctx)
          parameters = @receiver.method(@method_name).parameters
          keys = parameters.filter_map { |type, name| name if %i[key keyreq].include?(type) && name != :ctx }
          # A dependency can legitimately *be* nil, so only optional (:key)
          # params may fall back to their own default when one is. Required
          # (:keyreq) params are passed through nil and all: compacting them
          # away turns a working nil dependency into a missing-keyword crash.
          required = parameters.filter_map { |type, name| name if type == :keyreq }
          mapped = keys.zip(@args).each_with_object({}) do |(name, value), acc|
            next if value.nil? && !required.include?(name)

            acc[name] = value
          end.merge(@kwargs)
          accepts_ctx = parameters.any? { |type, name| %i[key keyreq].include?(type) && name == :ctx }
          accepts_ctx ? mapped.merge(ctx:) : mapped
        end
      end
    end
  end
end
