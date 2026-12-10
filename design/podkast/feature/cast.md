# Cast
- Date: 2026-12-07
- Status: accepted

## Context
While casting, the speaker plays, not the phone. The user must not see a
difference: the progress, the volume and the queue must work as on the
phone. `CastSync` does this.

## Feature
- The listening progress is saved while the speaker plays: every
  `saveEvery` of listening, and on pause. The episode then resumes there on
  the phone.
- The volume keys and the system volume panel set the volume of the
  speaker.
- An episode that ends on the speaker is marked as played.
- The next queued episode plays on the same speaker.
- Casting ends when the queue is empty. It also ends when the next episode
  is a file on the phone: a file on the phone cannot be cast.

## Examples
- Good: the user casts an episode and pauses at 12:30. The user stops the
  cast. On the phone, the episode resumes at 12:30.
- Good: the next queued episode is a local file. The cast ends, and the
  local file does not play on the speaker.
- Bad: the user presses a volume key while casting, and the volume of the
  phone changes, not the volume of the speaker.
