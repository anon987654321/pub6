# frozen_string_literal: true

require "fileutils"
require "json"
require "tmpdir"
require "yaml"
require_relative "../../../repligen/test/minitest_helper"
require_relative "../../selfie/selfies_gallery"

# The gallery's manifest is the one generated file the page reads. These tests
# exercise the real generator against real files on disk: what it scans, how it
# pairs a still with its animation, and the shape the page depends on.
class TestSelfiesGallery < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @lora = File.join(@dir, "lora")
    @out = File.join(@dir, "selfies", "manifest.js")
    FileUtils.mkdir_p(@lora)
    FileUtils.mkdir_p(File.dirname(@out))
  end

  def teardown
    FileUtils.remove_entry(@dir) if File.directory?(@dir)
  end

  def build(**options)
    Studio::Visual::SelfiesGallery.new(root: @lora, out: @out, consent_root: @lora, **options).build
  end

  def touch(name, body = "x")
    path = File.join(@lora, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
    match = Studio::Visual::SelfiesGallery::SUBJECT.match(File.basename(name))
    grant_publication(match[:subject]) if match
    path
  end

  def grant_publication(subject)
    directory = File.join(@lora, subject)
    evidence = File.join(directory, "evidence")
    FileUtils.mkdir_p(evidence, mode: 0o700)
    File.chmod(0o700, directory)
    File.chmod(0o700, evidence)

    evidence_path = File.join(evidence, "subject-permission.txt")
    File.write(evidence_path, "Synthetic publication authority for tests.\\n", mode: "w", perm: 0o600)
    File.chmod(0o600, evidence_path)

    # The gate discovers each subject's required source sets itself (merethe
    # always carries me2_archive); the synthetic grant covers whatever it asks
    # for with one evidence file per source, exactly the shape it validates.
    scopes = Studio::Lora::Consent::SOURCE_PERMISSIONS.fetch(:publication)
    sources = Array(Studio::Lora::Consent.required_source_sets(
      subject:, subject_directory: directory, action: :publication
    ))
    source_evidence = write_publication_source_evidence(evidence, scopes, sources)
    record = publication_consent_record(subject, source_evidence)
    consent_path = File.join(directory, "consent.yml")
    File.write(consent_path, YAML.dump(record), mode: "w", perm: 0o600)
    File.chmod(0o600, consent_path)
  end

  def write_publication_source_evidence(evidence, scopes, sources)
    sources.each_with_object({}) do |source, acc|
      stored_at = "evidence/#{source}-permission.txt"
      File.write(File.join(evidence, "#{source}-permission.txt"),
                 "Synthetic source authority for tests.\\n", mode: "w", perm: 0o600)
      File.chmod(0o600, File.join(evidence, "#{source}-permission.txt"))
      acc[source] = {
        "granted_by" => "synthetic test authority",
        "granted_on" => "2026-11-16",
        "covers" => scopes,
        "stored_at" => stored_at,
      }
    end
  end

  def publication_consent_record(subject, source_evidence)
    {
      "schema" => 1,
      "subject" => subject,
      "subject_consent" => {
        "model_publication" => true,
        "evidence" => {
          "granted_by" => "synthetic test authority",
          "granted_on" => "2026-11-16",
          "covers" => ["model_publication"],
          "stored_at" => "evidence/subject-permission.txt",
        },
      },
      "source_rights" => {
        "model_publication" => true,
        "evidence" => source_evidence,
      },
    }
  end

  def test_an_unapproved_subject_is_excluded_from_the_manifest
    File.write(File.join(@lora, "unapproved_selfie_01.jpg"), "private render")

    manifest = build

    assert_equal "PARTIAL", manifest.fetch("publication_state")
    assert_equal 1, manifest.fetch("excluded_subject_count")
    assert_empty manifest.fetch("subjects")
    assert_empty manifest.fetch("items")
    body = File.read(@out)
    refute_includes body, "unapproved"
    refute_includes body, "private render"
  end

  def test_revoked_publication_consent_removes_subject_from_existing_manifest
    revoked = touch("ragnhild_selfie_01.jpg")
    kept = touch("merethe_selfie_01.jpg")
    first = build
    assert_equal %w[merethe ragnhild], first.fetch("subjects")

    FileUtils.rm_f(File.join(@lora, "ragnhild", "consent.yml"))
    second = build

    assert_equal "PARTIAL", second.fetch("publication_state")
    assert_equal 1, second.fetch("excluded_subject_count")
    assert_equal ["merethe"], second.fetch("subjects")
    assert second.fetch("items").all? { |item| item.fetch("subject") == "merethe" }
    body = File.read(@out)
    refute_includes body, "ragnhild"
    assert File.file?(revoked), "revocation must not delete the private source render"
    assert File.file?(kept), "the separately approved subject's render remains"
  end

  def test_empty_caption_is_rejected
    gallery = Studio::Visual::SelfiesGallery.new(root: @lora, out: @out)
    assert_raises(ArgumentError) { gallery.send(:caption, " ", "selfie_01.jpg") }
  end

  def test_a_still_becomes_an_item_named_for_its_subject
    touch("postpro_ragnhild_selfie_01_v1.jpg")
    manifest = build

    assert_equal 1, manifest.fetch("count")
    assert_equal ["ragnhild"], manifest.fetch("subjects")
    item = manifest.fetch("items").fetch(0)
    assert_equal "still", item.fetch("kind")
    assert_equal "ragnhild", item.fetch("subject")
    assert_equal "ragnhild selfie 01", item.fetch("caption")
  end

  def test_gallery_prefers_the_grade_but_retains_the_raw_provider_still
    raw = touch("ragnhild_selfie_01_20261120T120000_abcd12.jpg")
    graded = touch("postpro_ragnhild_selfie_01_20261120T120000_abcd12_1_v1.jpg")

    manifest = build

    assert_equal 1, manifest.fetch("count")
    src = manifest.fetch("items").fetch(0).fetch("src")
    assert src.end_with?(File.basename(graded)),
           "the graded take is listed, raw retained on disk: #{src}"
    assert File.file?(raw), "the private raw provider still must be retained"
    assert File.file?(graded), "the grade must be retained"
  end

  def test_grades_only_replace_the_matching_still_in_the_same_directory
    touch("one/ragnhild_selfie_01.jpg")
    touch("two/ragnhild_selfie_01.jpg")
    touch("two/postpro_ragnhild_selfie_01.jpg")

    stills = build.fetch("items").select { |item| item.fetch("kind") == "still" }
    assert_equal 2, stills.size
    assert stills.any? { |item| item.fetch("src").end_with?("one/ragnhild_selfie_01.jpg") }
    assert stills.any? { |item| item.fetch("src").end_with?("two/postpro_ragnhild_selfie_01.jpg") }
  end

  def test_film_stems_must_match_exactly
    touch("ragnhild_selfie_1.jpg")
    touch("ragnhild_selfie_10.jpg")
    touch("ragnhild_selfie_10_audio.mp4")

    films = build.fetch("items").select { |item| item.fetch("kind") == "film" }
    assert_equal 1, films.size
    assert films.first.fetch("poster").end_with?("ragnhild_selfie_10.jpg")
  end

  def test_a_film_is_paired_with_the_still_it_animates
    touch("ragnhild_selfie_01.jpg")
    touch("ragnhild_selfie_01.mp4")

    items = build.fetch("items")
    film = items.find { |item| item.fetch("kind") == "film" }
    refute_nil film, "the animation beside the still is not listed"
    assert film.fetch("src").end_with?("ragnhild_selfie_01.mp4")
    assert film.fetch("poster").end_with?("ragnhild_selfie_01.jpg"),
           "the film should carry its still as a poster"
  end

  def test_the_scored_cut_wins_over_the_silent_original
    touch("ragnhild_selfie_01.jpg")
    touch("ragnhild_selfie_01.mp4")
    touch("ragnhild_selfie_01_audio.mp4")

    film = build.fetch("items").find { |item| item.fetch("kind") == "film" }
    assert film.fetch("src").end_with?("ragnhild_selfie_01_audio.mp4"),
           "the cut with the soundtrack laid under it should be preferred"
  end

  def test_a_film_with_no_still_is_still_listed
    touch("ragnhild_film_20260101T000000_abc.mp4")

    film = build.fetch("items").find { |item| item.fetch("kind") == "film" }
    refute_nil film, "a film with no still beside it is dropped from the gallery"
  end

  def test_subject_filter_narrows_the_series
    touch("ragnhild_selfie_01.jpg")
    touch("merethe_selfie_01.jpg")

    manifest = build(subject: "merethe")
    assert_equal ["merethe"], manifest.fetch("subjects")
    assert_equal 1, manifest.fetch("items").length
  end

  def test_it_never_scans_a_symlink_out_of_the_tree
    outside = File.join(@dir, "outside_selfie_01.jpg")
    File.write(outside, "x")
    File.symlink(outside, File.join(@lora, "ragnhild_selfie_09.jpg"))

    assert_empty build.fetch("items"), "a symlinked render must not enter the manifest"
  end

  def test_manifest_is_written_owner_only
    touch("ragnhild_selfie_01.jpg")
    build

    assert_equal 0o600, File.stat(@out).mode & 0o777
  end

  def test_manifest_writer_refuses_symlinks_without_touching_the_target
    touch("ragnhild_selfie_01.jpg")
    target = File.join(@dir, "keep.js")
    File.write(target, "do not replace")
    File.symlink(target, @out)

    error = assert_raises(ArgumentError) { build }

    assert_match(/manifest destination is a symlink/, error.message)
    assert_equal "do not replace", File.read(target)
    assert File.symlink?(@out)
  end

  def test_the_manifest_is_loadable_javascript_naming_the_global
    touch("ragnhild_selfie_01.jpg")
    build

    body = File.read(@out)
    assert_includes body, "window.STUDIO_SELFIES"
    assert_includes body, "do not edit"
    # It must parse as the JS the page loads, not merely as JSON.
    assert system("node", "--check", @out, out: File::NULL, err: File::NULL),
           "manifest.js is not valid JavaScript"
  end

  def test_a_missing_lora_directory_is_a_clear_error
    FileUtils.remove_entry(@lora)
    error = assert_raises(ArgumentError) { build }
    assert_match(/not readable/, error.message)
  end

  def test_the_soundtrack_is_recorded_only_when_it_exists
    touch("ragnhild_selfie_01.jpg")
    FileUtils.mkdir_p(File.join(@dir, "selfies"))
    File.write(File.join(@dir, "selfies", "dilla.mp3"), "x")

    soundtrack = File.join(@dir, "selfies", "dilla.mp3")
    manifest = build(soundtrack:)
    assert_equal soundtrack, manifest.fetch("soundtrack")
    File.unlink(soundtrack)
    assert_nil build(soundtrack:).fetch("soundtrack")
  end
end

# The page itself, held to the same separation and no-inline rules the TRYM3000
# browser contract pins: page, styles and application code are separate assets,
# the carousel library is version-pinned, and the script builds nodes rather
# than setting innerHTML or evaluating strings.
class TestSelfiesBrowserContract < Minitest::Test
  def studio_root
    File.expand_path("../../..", __dir__)
  end

  def test_selfies_assets_are_separate_and_resolve
    html_path = File.join(studio_root, "photo", "selfie", "selfies", "selfies.html")
    css_path = File.join(studio_root, "photo", "selfie", "selfies", "selfies.css")
    js_path = File.join(studio_root, "photo", "selfie", "selfies", "selfies.js")
    [html_path, css_path, js_path].each { |path| assert File.file?(path), "missing #{path}" }

    html = File.read(html_path)
    assert_match(/<html[^>]+lang=["']en["']/i, html)
    assert_match(/<meta\s+charset=["']?utf-8/i, html)
    assert_includes html, 'href="selfies.css"'
    assert_includes html, 'src="selfies.js"'
    assert_includes html, 'href="#main-content"'
    assert_includes html, 'id="main-content"'
    refute_match(/<style\b|<script(?![^>]*\bsrc=)/i, html)
    refute_match(/\sstyle=["']/i, html)

    javascript = File.read(js_path)
    refute_match(/\.innerHTML\b|\beval\s*\(/, javascript)
    assert_includes javascript, "document.createElement"
    assert_includes File.read(css_path), "prefers-reduced-motion"
    assert_includes File.read(css_path), ":focus-visible"
  end

  def test_the_carousel_library_is_vendored_and_version_pinned
    vendor = File.join(studio_root, "photo", "selfie", "vendor", "swiper")
    js = File.join(vendor, "swiper-bundle.min.js")
    css = File.join(vendor, "swiper-bundle.min.css")
    assert File.file?(js), "swiper-bundle.min.js is not vendored"
    assert File.file?(css), "swiper-bundle.min.css is not vendored"
    assert_match(/Swiper 11\.\d+\.\d+/, File.read(js))
    assert_match(/Swiper 11\.\d+\.\d+/, File.read(css))

    html = File.read(File.join(studio_root, "photo", "selfie", "selfies", "selfies.html"))
    assert_includes html, "vendor/swiper/swiper-bundle.min.js"
    assert_includes html, "vendor/swiper/swiper-bundle.min.css"
  end

  def test_the_page_names_the_generated_manifest_and_bed
    html = File.read(File.join(studio_root, "photo", "selfie", "selfies", "selfies.html"))
    assert_includes html, 'src="manifest.js"'
    assert_includes html, "dilla.mp3"
  end
end
