MP3 files for `test/local/mp3_duration_test.dart`, generated with ffmpeg
(LAME), e.g.:

    ffmpeg -f lavfi -t 8 -i "sine=f=440:r=44100" -ac 1 -c:a libmp3lame -b:a 32k cbr32_info.mp3

The `*_info` files start with a LAME "Info" frame encoded at a higher bitrate
than the audio, which `audio_metadata_reader` misreads.
