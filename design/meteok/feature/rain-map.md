# Rain map
- Date: 2026-12-11
- Status: accepted

## Context
The graph tells when the rain comes at the place. The map shows where the
showers are around it, and where they go
([decision 0004](../decision/0004-rain-map-from-arome-pi.md)).

## Feature
### Map
- The map is under the graph and its legend, when a forecast shows.
- The place of the phone is in the middle of the map, to about 1 km. When
  the phone moves, the map follows it at the next reading.
- The map shows about 30 to 40 km around the place. No mark on the place.
- The map is fixed: the finger does not move or zoom it. A pull of the
  screen still reads the forecast again.
- The base is OpenStreetMap, in grays: pale in light mode, dark in dark
  mode.
- The attribution shows at the bottom right: "© OpenStreetMap
  contributors, Météo-France".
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
- With the animations off, the map shows the step of now only.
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
- A new key or a new reading of the forecast loads the images again.
- When the image of a step does not load, the map says "Rain not
  available" for this step: an empty map means no rain.
- In the background, or under another screen, the loop stops.

## Examples
- Good: the phone is in Lyon. The map shows Lyon in its middle, with the
  hills around it in grays.
- Good: a shower is west of Lyon. The map shows it go east over Lyon, from
  14:30 to 15:30.
- Bad: a finger on the map moves it, and the place is no longer in the
  middle.
