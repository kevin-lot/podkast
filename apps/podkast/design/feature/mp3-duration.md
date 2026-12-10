# MP3 duration
- Date: 2026-12-07
- Status: accepted

## Context
`audio_metadata_reader` gives a wrong duration for some CBR files. In these
files, the first frame is a LAME "Info" header at another bitrate. LAME
does this at low bitrates: 56 kbit/s for a 32 kbit/s file. `mp3Duration`
gives the right duration.

## Feature
The duration comes from the first method that works, in order of
precision:

1. A `Xing`, `Info` or `VBRI` header with a frame count. The duration is
   exact, for CBR and VBR.
2. The bitrate of the first audio frame and the audio size. This is right
   for CBR.

## Examples
- Good: a 32 kbit/s CBR file starts with a LAME "Info" header at
  56 kbit/s. The frame count of the header gives the exact duration.
- Bad: the duration comes from the bitrate of the "Info" header, and the
  episode shows 34 minutes for 60 minutes of audio.
