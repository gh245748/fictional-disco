# Fonts

- `PixelifySans-{Regular,SemiBold,Bold}.ttf`: static instances (wght 400, 600,
  700) of Pixelify Sans, made with `fonttools varLib.instancer`.
- `VT323-Regular.ttf`: VT323.

Pixelify Sans and VT323 are patched by `tool/fonts/patch_pixel_fonts.py`: it
adds U+2192, squares the Pixelify "5" and gives the Pixelify "B" a straight,
square-cornered stem (so it does not read as "8"). Both are licensed under the SIL
Open Font License 1.1 with no Reserved Font Name (`OFL-PixelifySans.txt`,
`OFL-VT323.txt`), which allows these modifications.

Rebuild: download the fonts from google/fonts (`ofl/pixelifysans`,
`ofl/vt323`), run `fonttools varLib.instancer "PixelifySans[wght].ttf"
wght=400 -o PixelifySans-Regular.ttf` (same for 600 and 700), then
`python tool/fonts/patch_pixel_fonts.py <dir with the TTFs>`.
