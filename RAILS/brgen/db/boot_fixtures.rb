# frozen_string_literal: true

# The release boots each build against an empty schema before vm23 runs it.
# Brgen refuses a city it cannot resolve (503), so give the check the same
# city rows production holds.
Brgen::CitySeed.sync!
