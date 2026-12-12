# Rain today and tomorrow
- Date: 2026-12-12
- Status: accepted

## Context
The rain of the next hour tells if the user can go out now. It does not
help to plan the day or the next one.

## Feature
A bar at the bottom of the screen has three buttons:

| Button | Period | Length of a step |
|---|---|---|
| Now | The next hour ([rain in the next hour](rain-next-hour.md)) | 5, then 10 minutes |
| Today | From midnight to midnight | 1 hour |
| Tomorrow | From midnight to midnight | 1 hour |

### Forecast
- The source is the hourly forecast of Météo-France
  ([decision 0006](../decision/0006-days-from-meteo-france.md)).
- The app reads it at the first look at Today or Tomorrow. Then it reads
  the forecast of the view on the screen at the same times as for the next
  hour. The problems and their buttons are also the same.
- The level of an hour comes from its rain: light to 2.5 mm, moderate to
  7.6 mm, then heavy.
- Outside France, the app tells that it has no forecast here.
- The snow is not shown: Météo-France does not count it in the rain.

### View of a day
- The headline tells if rain comes: "Rain today", "No rain until midnight",
  "Rain tomorrow" or "No rain tomorrow". For today, only the rain still to
  come counts.
- When Météo-France does not give the rain of some hours, and the others are
  dry, the headline is "Some hours are missing": a wrong "No rain" is worse
  than no forecast.
- Beside it: the lowest and the highest temperature of the day.
- Under it: one line for each rain, with its hours and its strongest level,
  for example "10:00 to 16:00, light rain". The hours of rain that touch
  are one rain.
- The graph goes from midnight to midnight, with a bar for each hour. The
  bars are the same as for the next hour. Météo-France no longer gives the
  first hours of today: their place stays empty. An hour with no rain value
  also stays empty.
- Under the graph: 0:00, 6:00, 12:00, 18:00 and 0:00, each at its place in
  the day, with its temperature when it is known.
- There is no map: AROME-PI gives only the next hours.

## Examples
- Good: at 12:10, rain comes from 23:00 to midnight. Today shows "Rain
  today" and "23:00 to 00:00, light rain".
- Good: it rained in the morning, and no rain is to come. Today shows "No
  rain until midnight".
- Bad: at 12:10, the graph of today starts at 9:00, the first hour of the
  answer. The same place in the graph is then not the same hour for today
  and for tomorrow.
