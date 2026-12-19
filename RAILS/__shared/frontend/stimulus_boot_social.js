// Controllers mounted only by brgen and amber's views — not bsdports.
// Split out of stimulus_boot.js so bsdports never imports these modules.
// See stimulus_boot.js for controllers every app registers.
import MediaExclusive from "shared/media_exclusive"
import BrowserFingerprint from "shared/browser_fingerprint"
import DirectUpload from "shared/direct_upload"
import DotNavigation from "shared/dot_navigation_controller"
import Autosave from "shared/autosave"
import DraftStore from "shared/draft_store"
import MediaPicker from "shared/media_picker"
import FeedCompose from "shared/feed_compose"
import LinkPreview from "shared/link_preview"
import VisualSurface from "shared/visual_surface"
import OutboundClick from "shared/outbound_click"
import ConversationLog from "shared/conversation_log"
import CameraBurst from "shared/camera_burst"
import PhotoLightbox from "shared/photo_lightbox"
export function bootSocialStimulus(application) {
  application.register("media-exclusive", MediaExclusive)
  application.register("browser-fingerprint", BrowserFingerprint)
  application.register("direct-upload", DirectUpload)
  application.register("dot-navigation", DotNavigation)
  application.register("autosave", Autosave)
  application.register("draft-store", DraftStore)
  application.register("media-picker", MediaPicker)
  application.register("feed-compose", FeedCompose)
  application.register("link-preview", LinkPreview)
  application.register("visual-field", VisualSurface)
  application.register("outbound-click", OutboundClick)
  application.register("conversation-log", ConversationLog)
  application.register("camera-burst", CameraBurst)
  application.register("photo-lightbox", PhotoLightbox)

}
