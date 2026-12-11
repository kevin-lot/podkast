# Rain in the next hour
- Date: 2026-12-11
- Status: accepted

## Context
The user lives in a place with frequent and short showers. The most
important information is "rain in 10 minutes" or "the rain stops in 15
minutes". A forecast of the day does not give it.

## Feature
The app has one screen. It shows the rain of the next hour where the phone
is.

### Place
- The app uses the position of the phone (GPS), at an accuracy of about
  100 m. A shower is 1 to 3 km wide.
- The app asks for the location permission at the first start. The user
  can give the approximate place only.
- No city search, no saved place.

### Forecast
- The source is the rain forecast of Météo-France for a point
  ([decision 0001](../decision/0001-rain-from-the-meteo-france-app.md)).
- The forecast has 9 steps: 6 steps of 5 minutes, then 3 steps of
  10 minutes. Each step has a level: dry, light, moderate or heavy.
- At some places, Météo-France flags the forecast as not available, but it
  still gives radar data (for example Strasbourg, Grenoble, Biarritz). The
  app shows this forecast, with a note: "The forecast may be less precise
  here". The meaning of the flag is not documented.
- The app reads the place and the forecast again:
  - each 5 minutes while the app is in front, never in the background;
  - when the app comes back from the background. A dialog of Android, as
    the permission, or the notification shade does not count;
  - when the user pulls the screen down.
- When a new reading fails, the problem shows above the old forecast: the
  user knows that the forecast is not new.

### Screen
- At the top: the name of the place and the time of the forecast.
- The headline tells the next change, from the steps still to come:

  | Rain | Headline | Line under it |
  |---|---|---|
  | None in the hour | No rain | Dry until 15:30 |
  | Later | Rain in 8 min | Moderate rain for 20 min, then dry |
  | Later, to the end | Rain in 8 min | Light rain until the end of the hour |
  | Now | Rain stops in 13 min | Heavy rain now, again at 15:10 |
  | Now, to the end | Rain until 15:30 | Light rain now |

  - The level of rain to come is its strongest level.
  - A wait of less than 1 minute shows "1 min".
- Under the headline: a graph with one bar for each step.
  - The width of a bar is the length of its step.
  - The height and the color of a bar are the level. A dry step is a thin
    line.
  - A step that ended is paler.
  - A legend gives the 4 levels. A screen reader reads each change, for
    example "dry until 14:40, light rain until 14:50".

### Problems
The screen tells what happened, then what to do.

| Problem | Buttons |
|---|---|
| The location of the phone is off | Open settings, Try again |
| No position in time, for example indoors | Try again |
| The permission is refused | Try again |
| The permission is refused for ever | Open settings, Try again |
| No forecast at this place (outside France) | Try again |
| No connection, or an error of the API | Try again |
| Météo-France refuses the token of the build | Try again |
| The build has no token | None |

## Examples
- Good: at 14:32, the steps are dry, then moderate from 14:40 to 15:00.
  The headline is "Rain in 8 min", and the line under it is "Moderate rain
  for 20 min, then dry".
- Good: the step of 14:30 was heavy, and it is 14:36. The step ended, so
  the headline is "No rain".
- Bad: the headline says "Rain for the next hour", but the forecast ends
  in 40 minutes. It says "Rain until 15:30".
- Bad: the headline says "Rain in 0 min". The rain is still to come, so the
  wait is at least 1 minute.
- Bad: at a flagged place, the app shows "No rain forecast here". The
  steps hold radar data: the app shows them, with the note.
- Bad: an unknown level in the answer becomes a dry step. The app shows an
  error: a wrong "No rain" is worse than no forecast.
