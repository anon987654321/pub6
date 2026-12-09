import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
import { bootPub5Stimulus } from "shared/stimulus_boot"

bootPub5Stimulus(application)
eagerLoadControllersFrom("controllers", application)
