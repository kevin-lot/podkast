MP3 files with ID3v2 chapters (`CTOC` and `CHAP` frames), for
`test/local/id3_chapters_test.dart`. ffmpeg writes them from an
FFMETADATA file with three chapters: "Intro" at 0 s, "Café talk" at 2 s,
"Outro" at 5 s.

    ffmpeg -f lavfi -t 6 -i "sine=f=440:r=8000" -i chapters.txt -map_metadata 1 -map_chapters 1 -ac 1 -c:a libmp3lame -b:a 8k -id3v2_version 3 id3v23.mp3

`id3v24.mp3` uses `-id3v2_version 4`. ID3v2.3 stores the accent in UTF-16,
ID3v2.4 in UTF-8.
