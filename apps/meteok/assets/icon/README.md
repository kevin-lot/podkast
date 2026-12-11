# App icon

- `meteok.svg`: the icon (rounded square, sky gradient, a K whose stem is a
  raindrop). Source of `meteok.png` (in-app logo).
- `meteok_foreground.svg`: the glyph alone, scaled into the adaptive-icon
  safe zone (66/108). Source of `mipmap-*/ic_launcher_foreground.png`; the
  adaptive background is `res/drawable/ic_launcher_background.xml`.

Regenerate after editing the SVGs (needs ImageMagick with librsvg):

```bash
res_path=android/app/src/main/res
for d in mdpi:108 hdpi:162 xhdpi:216 xxhdpi:324 xxxhdpi:432; do
  IFS=: read -r n fg <<<"$d"
  magick -background none assets/icon/meteok_foreground.svg -resize "${fg}x${fg}" -strip "${res_path}/mipmap-${n}/ic_launcher_foreground.png"
done
magick -background none assets/icon/meteok.svg -resize 256x256 -strip assets/icon/meteok.png
```
