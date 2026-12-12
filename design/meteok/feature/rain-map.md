# Rain map
- Date: 2026-12-11
- Status: accepted

## Context
The graph tells when the rain comes at the place. The map shows where the
showers are around it, and where they go
([decision 0004](../decision/0004-rain-map-from-arome-pi.md) for the rain,
[decision 0005](../decision/0005-plan-ign-for-the-map.md) for the base).

## Feature
### Map
- The map is under the graph and its legend, when a forecast shows.
- The place of the phone is in the middle of the map, to about 1 km. When
  the phone moves, the map follows it at the next reading.
- The map shows about 30 to 40 km around the place. No mark on the place.
- The map is fixed: the finger does not move or zoom it. A pull of the
  screen still reads the forecast again.
- The base is Plan IGN, in its colors, the same in light mode and in dark
  mode.
- No attribution on the map: the settings show the sources.
- A screen reader says "Map of the rain around you". The graph gives the
  rain in words.

### Rain
- The rain is the rain rate of AROME-PI
  (`TOTAL_PRECIPITATION_RATE__GROUND_OR_WATER_SURFACE`), in the colors of
  a radar, on the base.
- The steps are the quarter of now, then each 15 minutes to one hour
  after it: 5 steps. AROME-PI gives the last run of the model.
- The map shows each step for 1 second, in a loop. The time of the step
  shows at the top left of the map.
- With the animations off, the map shows one step only: the first that
  has an image.
- The rain covers all the map. The pixels of the image are square in
  degrees: with other proportions, AROME-PI leaves a part of the image
  empty and moves the rain. The app then stretches the image on the map.
- The key goes in a header of the request, never in its address.
- Without the key of the API portal, the map shows the base only, and
  under it: "Enter the Météo-France API key to see the rain on the map",
  with a button to the settings.
- When Météo-France refuses the key (401 or 403), for example after its
  end date, the map shows the base only, and under it: "Météo-France
  refused the API key. Check it in the settings", with the same button.
  The app asks again at each new reading of the forecast.
- A new key or a new reading of the forecast loads the images again. The
  old image of a step stays until the new one comes, also after an error.
- The server refuses some of the connections that open at the same time:
  the app tries again, 3 times at most.
- A step with no image is not in the loop. An image that is empty or cut
  counts as no image.
- When no step has an image, the map shows the base only, and under it:
  "The rain on the map is not available now". If not, it looks like dry
  weather.
- In the background, or under another screen, the loop stops.

## Examples
- Good: the phone is in Lyon. The map shows Lyon in its middle, with the
  main roads around it.
- Good: the image of 15:00 does not load. The loop goes from 14:45 to
  15:15.
- Good: a shower is west of Lyon. The map shows it go east over Lyon, from
  14:30 to 15:30.
- Bad: a finger on the map moves it, and the place is no longer in the
  middle.
