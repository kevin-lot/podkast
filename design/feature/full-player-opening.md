# Full player opening
- Date: 2026-12-09
- Status: accepted

## Context
The full player opens from the compact player. In portrait, the compact
player is a bar at the bottom of the screen. In landscape, it is a column on
the left (`PlayerDock.side`). The full player must come from the place of
the compact player, so the user sees where it comes from and where it goes
back.

## Feature

### Portrait
- The full player is a sheet that slides up from the mini player
  (`slideUpRoute`).
- A swipe up on the mini player opens it, and the sheet follows the finger.
- A swipe down on the sheet, or the back button, closes it.

### Landscape
- A tap on the side player opens the full player as a page that slides in
  from the left edge (`slideInRoute`).
- The downloads screen opens the full player in the same way.
- A swipe to the left closes the page. The page follows the finger.

| Release of the swipe | Result |
| --- | --- |
| Faster than 700 px/s to the left | The page closes |
| Faster than 700 px/s to the right | The page comes back |
| Slow, less than half of the width | The page comes back |
| Slow, more than half of the width | The page closes |

- The seek bar keeps its horizontal swipes: a swipe on it seeks.
- The back button closes the page.
- The page closes when nothing is left to play, as the sheet does.

### Both
- Without animations (Android setting), the player opens at once.
- The route stays the same when the phone turns: a sheet stays a sheet.

## Examples
- Good: the phone is on its side. The user taps the side player. The full
  player slides in from the left, over the side player. A swipe to the left
  closes it.
- Bad: the phone is on its side, and the full player slides up from the
  bottom. The side player is on the left, so the player comes from a place
  where nothing was.
