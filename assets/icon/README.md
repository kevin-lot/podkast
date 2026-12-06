# App icon

- `podkast.svg`: the icon (rounded square, gradient, a K whose stem is a
  microphone). Source of
  `podkast.png` (in-app logo, Linux window icon) and the legacy Android
  `mipmap-*/ic_launcher.png`.
- `podkast_foreground.svg`: the glyph alone, scaled into the adaptive-icon
  safe zone (66/108). Source of `mipmap-*/ic_launcher_foreground.png`; the
  adaptive background is `res/drawable/ic_launcher_background.xml`.

Regenerate after editing the SVGs (needs ImageMagick with librsvg):

```bash
res_path=android/app/src/main/res
for d in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
  IFS=: read -r n legacy fg <<<"$d"
  magick -background none assets/icon/podkast.svg -resize "${legacy}x${legacy}" -strip "${res_path}/mipmap-${n}/ic_launcher.png"
  magick -background none assets/icon/podkast_foreground.svg -resize "${fg}x${fg}" -strip "${res_path}/mipmap-${n}/ic_launcher_foreground.png"
done
magick -background none assets/icon/podkast.svg -resize 256x256 -strip assets/icon/podkast.png
```
