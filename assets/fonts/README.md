# Fonts

- `PixelifySans-{Regular,SemiBold,Bold}.ttf`: static instances (wght 400, 600,
  700) of Pixelify Sans, made with `fonttools varLib.instancer`.
- `VT323-Regular.ttf`: VT323.
- `Manrope-*` and `CormorantGaramond-*`: the old Klasik fonts, removed with
  the last Klasik screens.

Pixelify Sans and VT323 are patched by `tool/fonts/patch_pixel_fonts.py`: it
adds U+2192 and squares the Pixelify "5". Both are licensed under the SIL
Open Font License 1.1 with no Reserved Font Name (`OFL-PixelifySans.txt`,
`OFL-VT323.txt`), which allows these modifications.

Rebuild: download the fonts from google/fonts (`ofl/pixelifysans`,
`ofl/vt323`), run `fonttools varLib.instancer "PixelifySans[wght].ttf"
wght=400 -o PixelifySans-Regular.ttf` (same for 600 and 700), then
`python tool/fonts/patch_pixel_fonts.py <dir with the TTFs>`.
