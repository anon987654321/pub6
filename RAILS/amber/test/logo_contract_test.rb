# frozen_string_literal: true

require "test_helper"

# Contract: Amber logo geometry and gradient match the canonical Caprasimo swoosh design.
# Since amber-057 the wordmark is outlined SVG paths: the real Caprasimo glyph
# outlines for "amber®" at 120 viewBox units on the swoosh (startOffset 2%,
# letter-spacing -3, the registered mark a 24-unit tspan at dx=10 dy=-40),
# verified pixel-equivalent against the browser's own text rendering in
# headless Chrome before the change landed. No webfont is fetched for the mark.
class LogoContractTest < ActionView::TestCase
  test "logo partial matches canonical swoosh path and white hairlines" do
    render partial: "shared/logo", locals: { id_prefix: "test" }
    html = rendered

    assert_includes html, 'viewBox="0 0 1000 500"'
    # Through the key, and now for both names. The <title> was asserted as the
    # English literal "Amber Logo - Nice Version" on the reasoning that it is an
    # internal name rather than chrome a screen reader reads. It is not
    # internal: SVG <title> is the accessible name whenever no aria-label wins,
    # it surfaces as a tooltip regardless, and "Nice Version" was never copy
    # anybody meant to ship. Both say the same thing through the same key, so
    # neither can drift into English on a Norwegian page.
    assert_equal 2, html.scan(I18n.t("amber.logo_aria")).size
    assert_includes html, "animated_gradient"
    assert_includes html, 'stroke="#FFFFFF"'
    assert_includes html, 'stroke-width="0.5"'
    assert_includes html, 'stroke-width="4"'
    assert_includes html, 'd="M50,238 C200,158 400,258 600,158 S850,218 950,188"'
  end

  test "the wordmark is outlined Caprasimo glyphs, not live text" do
    render partial: "shared/logo", locals: { id_prefix: "test" }
    html = rendered

    %w[a m b e r registered].each do |glyph|
      assert_includes html, "id=\"test-caprasimo-#{glyph}\"",
                      "the #{glyph} outline is missing from the clip"
      assert_includes html, "href=\"#test-caprasimo-#{glyph}\""
    end
    # Six glyph placements: a, m, b, e, r and the registered mark.
    assert_equal 6, html.scan("<use href=\"#test-caprasimo-").size
    # Live text would need the webfont; the outlined mark renders without it.
    refute_includes html, "<text"
    refute_includes html, "<textPath"
    refute_includes html, "font-family"
  end

  test "the wordmark needs no webfont anywhere" do
    render partial: "shared/logo", locals: { id_prefix: "test" }
    refute_includes rendered, "caprasimo-latin"

    layout = Rails.root.join("app/views/layouts/application.html.erb").read
    refute_match(%r{preload.*caprasimo}, layout,
                 "the layout preloads a webfont the outlined wordmark never reads")

    css = Rails.root.join("app/assets/stylesheets/application.scss").read
    refute_match(/@font-face[^}]*Caprasimo/m, css)
    refute_match(/\.amber_logo_svg \.amber-logo-word/, css)
  end

  test "logo uses unique ids per instance" do
    render partial: "shared/logo", locals: { id_prefix: "a" }
    first = rendered
    render partial: "shared/logo", locals: { id_prefix: "b" }
    second = rendered

    assert_includes first, "a-text-mask"
    assert_includes first, "a-caprasimo-a"
    assert_includes second, "b-text-mask"
    assert_includes second, "b-caprasimo-a"
  end

  test "the dark choice repaints the paper as well as the text" do
    css = Rails.root.join("app/assets/stylesheets/application.scss").read
    light = css[/^  body\[data-surface="luxury"\] \{.*?^  \}/m]
    dark = css[/^  :root\[data-theme="dark"\] body\[data-surface="luxury"\] \{.*?^  \}/m]
    assert dark, "dark text on an unrepainted white page hides the menu"
    (light.scan(/--amber-(?:pink|lilac|blue|mint|yellow|ink|muted|rule|danger)[\w-]*(?=:)|--luxury-surface(?=:)/) -
      dark.scan(/--[\w-]+(?=:)/)).then { |missing| assert_empty missing }
    assert_match(/\.amber_logo_svg > path \{\s*stroke: var\(--luxury-surface\);/, css)
  end

  test "chrome uses the amber mark, not the shared brgen wordmark" do
    layout = Rails.root.join("app/views/layouts/application.html.erb").read

    assert_includes layout, 'render "shared/logo"'
    refute_match(%r{render ["']shared/brand_mark["']}, layout)
  end

  test "pixel-anime decorations are isolated from the canonical logo" do
    layout = Rails.root.join("app/views/layouts/application.html.erb").read
    logo = Rails.root.join("app/views/shared/_logo.html.erb").read
    css = Rails.root.join("app/assets/stylesheets/application.scss").read

    assert_includes layout, 'class="amber_magic_layer" aria-hidden="true"'
    assert_operator layout.index('class="amber_magic_layer"'), :<,
                    layout.index('class: "amber_logo_home"')
    assert_includes layout, 'if home'
    assert_includes css, ".amber_magic_layer"
    assert_includes css, "pointer-events: none"
    assert_includes css, "@media (prefers-reduced-motion: reduce)"
    # One sprite sheet of five frames, held whole, and a still star for reduced motion.
    assert_match(/animation: amber-sparkle [\d.]+s steps\(5\) infinite/, css)
    assert_match(/prefers-reduced-motion: reduce\) \{.*?\.amber_sparkle \{\s*mask-position: calc\(-18/m, css)
    assert_equal layout[/(\d+)\.times do %><span class="amber_sparkle"/, 1].to_i, css.scan(/\.amber_sparkle:nth-child\(/).size
    # The decorations must never become part of, or style, the canonical SVG.
    refute_includes logo, "amber_sparkle"
    refute_match(/\.amber_sparkle[^}]*\.amber_logo_svg/m, css)
  end

  test "public brand icons exist with amber palette" do
    root = Rails.root.join("public")
    %w[icon.svg icon.png icon-192.png apple-touch-icon.png favicon.ico].each do |name|
      path = root.join(name)
      assert File.file?(path), "missing #{name}"
      assert File.size?(path).to_i.positive?, "empty #{name}"
    end
    svg = File.read(root.join("icon.svg"))
    css = Rails.root.join("app/assets/stylesheets/application.scss").read
    ink = css.scan(/--amber-logo-\w+: (#\h{6});/).flatten.map(&:upcase)
    assert_equal %w[#FFB999 #E6CCE6 #CCE6CC #99E6E6], ink
    assert_equal ink, svg.scan(/stop-color="(#\h{6})"/).flatten, "the icon and the wordmark share one ink"
    assert_includes svg, "Amber"
    refute_includes svg, "<text", "a font fallback once replaced the Caprasimo letter"
  end

  test "monochrome icons carry a letter on a transparent ground" do
    %w[icon-mono-192.png icon-mono-512.png].each do |name|
      header = File.binread(Rails.root.join("public", name), 26)
      assert_equal 6, header.getbyte(25), "#{name} has no alpha channel, so it masks to a solid square"
    end
  end

  test "the cropped wordmark box holds every glyph" do
    boxes = %w[app/views/layouts/application.html.erb app/views/shared/_footer.html.erb].map do |path|
      Rails.root.join(path).read[/view_box: "([^"]+)"/, 1]
    end
    assert_equal 1, boxes.uniq.size
    x, y, width, height = boxes.first.split.map(&:to_f)
    # The ink's bounds, measured in headless Chrome: the a's foot reaches 215.3.
    assert_operator x, :<=, 64.2
    assert_operator y, :<=, 107.8
    assert_operator x + width, :>=, 466.4
    assert_operator y + height, :>=, 215.4
    css = Rails.root.join("app/assets/stylesheets/application.scss").read
    assert_equal 2, css.scan("aspect-ratio: #{width.to_i} / #{height.to_i};").size
  end

  test "logo study plates preserve the canonical white swoosh geometry" do
    source = Rails.root.join("app/views/shared/_logo.html.erb").read
    canonical = source.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)

    assert_equal 9, canonical.size
    plates = Dir.glob(Rails.root.join("__logo/plates/[0-9][0-9]_*.svg").to_s)
    assert_equal 11, plates.size

    plates.each do |path|
      svg = File.read(path)
      number = File.basename(path)[0, 2].to_i
      actual = svg.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
      first_line = svg.index('<path stroke="#FFFFFF"')
      line_group = svg.rindex(%(<g clip-path="url(#pl#{number}-text)">), first_line)
      group_end = svg.index("</g>", first_line)

      assert_equal canonical, actual, "#{path} changed the source swoosh"
      assert line_group && line_group < first_line && first_line < group_end,
             "#{path} lets the study swoosh escape its glyph clip"
    end
  end

  test "production logo reference keeps the full-width swoosh outside the ink clip" do
    source = Rails.root.join("app/views/shared/_logo.html.erb").read
    canonical = source.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
    reference = Rails.root.join("__logo/plates/reference-original.svg").read

    assert_includes reference, 'viewBox="0 0 1000 500"'
    assert_equal canonical, reference.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
    assert_equal 1, reference.scan('<g clip-path="url(#pl0-text)">').size
    assert_operator reference.index("</g>"), :<, reference.index('<path stroke="#FFFFFF"')
  end

  test "logo study avatars remain transparent and preserve the canonical swoosh" do
    source = Rails.root.join("app/views/shared/_logo.html.erb").read
    canonical = source.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
    avatars = Dir.glob(Rails.root.join("__logo/plates/avatars/*.svg").to_s)

    assert_equal 3, avatars.size
    avatars.each do |path|
      svg = File.read(path)
      assert_equal canonical, svg.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
      refute_includes svg, 'fill="#0B0B0B"', "avatar exports must not include a solid ground"
    end
  end

  test "logo study generator reads the live partial and clears old plates before generation" do
    generator = Rails.root.join("__logo/generate.mjs").read

    assert_includes generator, 'const ROOT = join(DIR, "../../..");'
    assert_includes generator, 'RAILS/amber/app/views/shared/_logo.html.erb'
    assert_includes generator, "function canonicalHairlines()"
    assert_includes generator, 'for (const f of readdirSync(OUT)) rmSync(join(OUT, f), { recursive: true });'
    refute_includes generator, "steppedLine"
    refute_includes generator, "pony_rainbow"
    refute_includes generator, "starlight_comet"
    refute_includes generator, "stepped swoosh"
    refute_includes generator, "roams behind the letters"
    refute_includes generator, "tail7"
  end
  test "GLM logo renders are installed as app-owned public assets" do
    root = Rails.root.join("public")
    %w[
      amber-logo-dither4-press.png
      amber-logo-signal-orbit.png
      amber-logo-hue-flow.png
      amber-logo-starlight.png
      amber-logo-grade-teal-amber.png
      amber-logo-avatar-bit8.svg
      amber-logo-avatar-candy.svg
      amber-logo-avatar-canon.svg
      amber-logo-bit8-pixel-ink.png
      amber-logo-reference.png
    ].each do |name|
      path = root.join(name)
      assert File.file?(path), "missing generated logo asset: #{name}"
      assert File.size?(path).to_i.positive?, "empty generated logo asset: #{name}"
    end
  end

  test "reviewed alternative marks ship as propshaft assets and never drift from the plates" do
    plates = {
      "amber/dither4-press.svg" => "plates/03_dither4_press.svg",
      "amber/signal-orbit.svg" => "plates/04_signal_orbit.svg",
      "amber/hue-flow.svg" => "plates/05_hue_flow.svg",
      "amber/starlight.svg" => "plates/07_starlight.svg",
      "amber/grade-teal-amber.svg" => "plates/09_grade_teal_amber.svg",
      "amber/reference.svg" => "plates/reference-original.svg",
      "amber/avatar-canon.svg" => "plates/avatars/amber-canon.svg",
      "amber/avatar-bit8.svg" => "plates/avatars/amber-bit8.svg",
      "amber/avatar-candy.svg" => "plates/avatars/amber-candy.svg",
    }
    plates.each do |asset, source|
      installed = Rails.root.join("app/assets/images", asset)
      assert File.file?(installed), "missing propshaft logo asset: #{asset}"
      assert_equal File.read(Rails.root.join("__logo", source)), installed.read,
                   "#{asset} drifted from the reviewed plate it was copied from"
    end
  end

  test "avatar cuts render at 128, 64 and 32 px with a transparent ground" do
    %w[avatar-canon avatar-bit8 avatar-candy].each do |ink|
      [ 128, 64, 32 ].each do |size|
        path = Rails.root.join("app/assets/images/amber/cuts/#{ink}-#{size}.png")
        assert File.file?(path), "missing avatar cut: #{path}"
        assert File.size?(path).to_i.positive?, "empty avatar cut: #{path}"

        # PNG IHDR: byte 25 holds the color type; 6 is truecolor-with-alpha,
        # which is what omitBackground screenshots produce for a cut on
        # transparent ground. A flattened cut loses its checkerboard-free edge.
        header = File.binread(path, 26)
        assert_equal "PNG", header[1, 3], "#{path} is not a PNG"
        assert_equal 6, header.getbyte(25), "#{path} lost its alpha channel"
      end
    end
  end

  test "the nav mark keeps the canonical swoosh unless a variant is configured" do
    layout = Rails.root.join("app/views/layouts/application.html.erb").read

    # Default: the canonical inline mark, still rendered by the layout itself.
    assert_includes layout, 'render "shared/logo"'
    # The variant branch exists and reads the helper.
    assert_includes layout, "amber_variant_logo_tag(amber_logo_variant)"

    helper = Rails.root.join("app/helpers/amber_logo_helper.rb").read
    assert_includes helper, "VARIANT_ASSETS"
    assert_match(%r{"dither4-press" => "amber/dither4-press\.svg"}, helper)
  end

  test "public avatar cuts are transparent generator-owned SVG exports" do
    root = Rails.root.join("public")
    source = Rails.root.join("__logo/plates/avatars")
    {
      "amber-logo-avatar-canon.svg" => "amber-canon.svg",
      "amber-logo-avatar-bit8.svg" => "amber-bit8.svg",
      "amber-logo-avatar-candy.svg" => "amber-candy.svg",
    }.each do |public_name, generated_name|
      public_svg = root.join(public_name).read
      generated_svg = source.join(generated_name).read

      assert_equal generated_svg, public_svg, "#{public_name} drifted from the generated cut"
      assert_includes public_svg, "transparent ground"
      body = public_svg.sub(/\A<svg\b[^>]*>/, "").sub(%r{</svg>\z}, "")
      body = body.sub(%r{\A<defs>.*?</defs>}m, "")
      refute_match(/\A\s*<rect\b/, body, "#{public_name} must not paint a background")
    end
  end
  test "the intro plate condenses carriers into the mark and honours reduced motion" do
    intro = Rails.root.join("__logo/plates/11_intro_condense.svg").read
    source = Rails.root.join("app/views/shared/_logo.html.erb").read
    canonical = source.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)

    # Many carriers, one accent colour, and the canonical swoosh inside the clip.
    assert_operator intro.scan('class="ic"').size, :>=, 1000
    assert_equal 12, intro.scan('class="ia"').size
    assert_equal canonical, intro.scan(/<path stroke="#FFFFFF" stroke-width="([\d.]+)" stroke-opacity="1\.0" fill="none" d="([^"]+)"\/>/)
    assert_includes intro, "#C8F55F", "the one signal accent must be the token signal colour"
    assert_operator intro.index(%(<g clip-path="url(#pl11-text)">)), :<, intro.index('<path stroke="#FFFFFF"')

    # The assembled mark is the base state, so a disabled animation still reads,
    # and prefers-reduced-motion pins it assembled instead of leaving it scattered.
    assert_includes intro, "animation:icondense"
    assert_includes intro, "@media (prefers-reduced-motion:reduce)"
    assert_match(/prefers-reduced-motion:reduce\)\{[^}]*animation:none/, intro)

    # Monochrome ink only, per tokens.yml: colour is a sparse semantic accent,
    # never the substance, so no bright carrier field is allowed.
    fills = intro.scan(/fill="#([0-9a-fA-F]{6})"/).flatten.uniq
    assert_equal %w[0B0B0B 7C7C84 C8F55F E8E8E6], fills.sort,
                 "carriers must be monochrome ink with the one signal accent"
  end

  test "logo study gallery paths and plate descriptions stay in sync" do
    root = Rails.root.join("__logo")
    html = root.join("all-plates.html").read
    images = html.scan(/<img\b[^>]*\bsrc="([^"]+)"/).flatten

    assert_equal 21, images.size
    images.each do |asset|
      assert File.file?(root.join(asset)), "missing gallery asset: #{asset}"
    end

    assert_includes html, "07 · starlight — night-sky ink and stars inside the glyphs"
    refute_includes html, "starlight comet"
    assert_includes html, "@media (max-width: 700px)"

    pixel = File.read(root.join("plates/02_bit8_pixel.svg"))
    assert_includes pixel, "the original white swoosh"
    refute_includes pixel, "stepped swoosh"

    signal_orbit = File.read(root.join("plates/04_signal_orbit.svg"))
    assert_includes signal_orbit, "the radial ink roams inside the letters"
    refute_includes signal_orbit, "behind the letters"

    starlight = File.read(root.join("plates/07_starlight.svg"))
    assert_includes starlight, "original white swoosh unchanged"
    refute_includes starlight, "tail7"

    generator = root.join("generate.mjs").read
    assert_includes generator, "@media (max-width: 700px)"
  end
end
