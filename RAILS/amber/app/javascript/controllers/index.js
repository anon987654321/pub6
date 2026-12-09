import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
import { bootPub5Stimulus } from "shared/stimulus_boot"
import { bootSocialStimulus } from "shared/stimulus_boot_social"
import { bootAmberStimulus } from "shared/stimulus_boot_amber"

bootPub5Stimulus(application)
bootSocialStimulus(application)
bootAmberStimulus(application)
eagerLoadControllersFrom("controllers", application)
