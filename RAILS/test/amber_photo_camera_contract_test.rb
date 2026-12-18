# frozen_string_literal: true

require "minitest/autorun"
require "pathname"

# The wardrobe picker's camera used to be a text button in the row of controls,
# with a single-shot camera input behind it. It now sits in the picker's own
# bottom-right corner wearing the shared outline icon, and the input takes the
# whole burst: media-picker keeps every frame the camera returns and
# WardrobeMediaJob grades each photo of the set through postpro. Four files
# carry that chain and no test named any of them.
class AmberPhotoCameraContractTest < Minitest::Test
  ROOT = Pathname.new(File.expand_path("..", __dir__))
  FORM = ROOT.join("amber/app/views/items/_form.html.erb")
  SHEET = ROOT.join("amber/app/assets/stylesheets/application.scss")
  PICKER = ROOT.join("__shared/frontend/media_picker_controller.js")
  BURST = ROOT.join("__shared/frontend/camera_burst_controller.js")
  BOOT = ROOT.join("__shared/frontend/stimulus_boot_social.js")
  PINS = ROOT.join("__shared/config/importmap_baseline.rb")
  JOB = ROOT.join("amber/app/jobs/wardrobe_media_job.rb")
  PROCESSOR = ROOT.join("__shared/app/services/shared/postpro_processor.rb")
  ICON = ROOT.join("__shared/app/views/shared/icons/_camera.html.erb")

  def test_the_overlay_can_be_dismissed_by_tapping_outside_it
    form = FORM.read
    burst = BURST.read

    assert_includes form, 'closedby="any"', "the dialog leaves dismissal to the browser it knows"
    assert_includes burst, "#backdropTap", "nothing closes the overlay on a backdrop tap"
  end

  def test_the_corner_button_wears_the_shared_outline_icon
    form = FORM.read

    assert ICON.file?, "the shared camera outline icon is gone"
    assert_includes form, 'class: "media_picker_camera"'
    assert_includes form, "icon :camera"
    assert_includes form, 'data: { action: "click->camera-burst#open" }'
  end

  def test_the_camera_input_takes_a_burst_and_uploads_nothing_itself
    form = FORM.read

    assert_match(/id="item_photo_camera"[^\n]*capture="environment"[^\n]*multiple/, form,
                 "the camera input is not asking for the rear camera and a burst")
    refute_match(/id="item_photo_camera"[^\n]*\bname=/, form,
                 "the camera input must not upload on its own; the gallery input does")
  end

  def test_the_corner_camera_opens_the_burst_overlay
    form = FORM.read

    assert_includes form, 'data-controller="media-picker direct-upload camera-burst"'
    assert_includes form, 'data-camera-burst-target="video"'
    assert_includes form, 'data-camera-burst-target="count"'
    assert_includes form, 'data-action="click->camera-burst#burst"'
    assert_includes form, 'aria-labelledby="camera_burst_title"'
  end

  def test_the_burst_controller_is_registered_and_pinned
    assert_includes BOOT.read, 'application.register("camera-burst", CameraBurst)'
    assert_includes PINS.read, 'pin "shared/camera_burst", to: "camera_burst_controller.js"'
    assert BURST.file?, "the burst controller is gone"
  end

  def test_a_browser_without_a_camera_falls_back_to_the_file_input
    source = BURST.read

    assert_includes source, "getUserMedia"
    assert_includes source, "getControllerForElementAndIdentifier"
    assert_includes source, "takePhoto"
  end

  def test_the_preview_opens_in_the_shared_light_gallery
    form = FORM.read

    assert_includes form, 'data-controller="photo-lightbox"'
    assert_includes PICKER.read, "img.dataset.src = url"
    assert_includes PICKER.read, 'new CustomEvent("media-picker:preview"'
    assert_includes BOOT.read, 'application.register("photo-lightbox", PhotoLightbox)'
    assert_includes PINS.read, 'pin "shared/photo_lightbox", to: "photo_lightbox_controller.js"'
    assert_includes PINS.read, 'pin "lightgallery", to: "lightgallery.js"'
  end

  def test_the_form_pages_load_the_lightbox_stylesheet
    %w[new edit].each do |view|
      sheet = ROOT.join("amber/app/views/items/#{view}.html.erb").read
      assert_includes sheet, 'href: "/lightgallery.css"', "the #{view} form would open an unstyled lightbox"
    end
  end

  def test_the_picker_keeps_every_frame_the_camera_returns
    assert_includes PICKER.read, "Array.from(event?.target?.files || [])",
                    "media-picker#capture no longer keeps the whole burst"
  end

  def test_the_button_sits_in_the_pickers_bottom_right_corner
    sheet = SHEET.read
    picker = sheet[/\.media_picker \{(.*?)\}/m, 1]
    camera = sheet[/\.media_picker_camera \{(.*?)\}/m, 1]

    refute_nil picker, "the wardrobe picker rule is gone"
    refute_nil camera, "the corner camera rule is gone"
    assert_includes picker, "position: relative"
    assert_includes camera, "position: absolute"
    assert_includes camera, "inset-block-end"
    assert_includes camera, "inset-inline-end"
    assert_includes camera, "min-block-size: var(--tap-min)"
  end

  def test_every_photo_of_the_burst_is_graded
    assert_includes JOB.read, "apply_to_record!(item, :photos, preset:"
    assert_includes PROCESSOR.read, "grade_each_in_place!",
                    "a set of photos is no longer graded photo by photo"
  end
end
