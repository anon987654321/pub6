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
  JOB = ROOT.join("amber/app/jobs/wardrobe_media_job.rb")
  PROCESSOR = ROOT.join("__shared/app/services/shared/postpro_processor.rb")
  ICON = ROOT.join("__shared/app/views/shared/icons/_camera.html.erb")

  def test_the_corner_button_wears_the_shared_outline_icon
    form = FORM.read

    assert ICON.file?, "the shared camera outline icon is gone"
    assert_includes form, 'class: "media_picker_camera"'
    assert_includes form, "icon :camera"
    assert_includes form, 'data: { action: "click->media-picker#takePhoto" }'
  end

  def test_the_camera_input_takes_a_burst_and_uploads_nothing_itself
    form = FORM.read

    assert_match(/id="item_photo_camera"[^\n]*capture="environment"[^\n]*multiple/, form,
                 "the camera input is not asking for the rear camera and a burst")
    refute_match(/id="item_photo_camera"[^\n]*\bname=/, form,
                 "the camera input must not upload on its own; the gallery input does")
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
