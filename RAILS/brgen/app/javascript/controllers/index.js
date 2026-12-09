import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
import { bootPub5Stimulus } from "shared/stimulus_boot"
import { bootSocialStimulus } from "shared/stimulus_boot_social"
import { bootBrgenStimulus } from "shared/stimulus_boot_brgen"

bootPub5Stimulus(application)
bootSocialStimulus(application)
bootBrgenStimulus(application)
eagerLoadControllersFrom("controllers", application)
