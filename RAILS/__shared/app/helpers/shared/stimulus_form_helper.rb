# frozen_string_literal: true

module Shared
  module StimulusFormHelper
    # @stimulus-components/character-counter — countdown mode with maxlength.
    # label renders a visually hidden label inside the field and class_name
    # names the wrapper, for forms that lay the counter out with the rest of
    # their fields; without them the bare field stays bare, as its first
    # callers use it.
    def character_counter_field(form, method, max:, label: nil, class_name: nil, **options)
      tag.div(class: class_name, data: {
        controller: "character-counter",
        character_counter_countdown_value: true,
      }) do
        field_options = options.deep_dup
        field_options[:maxlength] = max
        field_options[:data] = (field_options[:data] || {}).merge(character_counter_target: "input")

        safe_join([
          (form.label(method, label, class: "visually_hidden") if label),
          form.text_area(method, **field_options),
          tag.span(class: "char_counter", data: { character_counter_target: "counter" }, aria: { live: "polite" }),
        ].compact)
      end
    end

    # @stimulus-components/password-visibility
    def password_visibility_field(form, method, **options)
      opts = options.deep_dup
      opts[:data] = (opts[:data] || {}).merge(password_visibility_target: "input")
      opts[:spellcheck] = false unless opts.key?(:spellcheck)

      tag.div(data: { controller: "password-visibility" }, class: "password_field") do
        safe_join([
          form.password_field(method, **opts),
          tag.button(
            type: "button",
            class: "button button_ghost password_toggle",
            data: { action: "password-visibility#toggle" },
            aria: { label: I18n.t("auth.toggle_password_visibility") },
          ) do
            safe_join([
              tag.span(I18n.t("actions.show"), data: { password_visibility_target: "icon" }),
              tag.span(I18n.t("actions.hide"), data: { password_visibility_target: "icon" }, class: "hidden"),
            ])
          end,
        ])
      end
    end

    # @stimulus-components/read-more
    # Defaults through t(), not English literals: a default argument bypasses
    # the i18n discipline the rest of the tree keeps, and these render inside
    # a page whose default locale is nb.
    def read_more(text, lines: 3, more: nil, less: nil, class_name: "read_more_content")
      more ||= t("shared.read_more", default: "Read more")
      less ||= t("shared.read_less", default: "Read less")
      return "" if text.blank?

      # The caller's line count sits on the wrapper: the controller expands by
      # setting --read-more-line-clamp on the content and collapses by removing
      # it, so the content inherits this value again after a collapse.
      tag.div(
        style: "--read-more-line-clamp: #{lines.to_i}",
        data: {
          controller: "read-more",
          read_more_more_text_value: more,
          read_more_less_text_value: less,
        },
      ) do
        # simple_format ran with sanitize: false and its output went straight to
        # the page, so anything a user typed into a bio was rendered as markup —
        # a stored XSS on every surface that reads a profile. simple_format still
        # does the newline-to-paragraph work, and the result then goes through the
        # same allow-list every other user rich text uses, which also makes this
        # safe for a field a Tiptap editor writes HTML into.
        safe_join([
          tag.div(
            sanitize(simple_format(text, {}, sanitize: false), tags: Shared::RichTextHelper::TAGS, attributes: []),
            class: class_name, data: { read_more_target: "content" }
          ),
          tag.button(type: "button", class: "button_link", data: { action: "read-more#toggle" }) { more },
        ])
      end
    end
  end
end
