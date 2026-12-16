# Rolling grass study

Run `python3 tools/play.py --no-pull -- --no-title --world=wilderness --grass-level=ultra --seed=1 --at=732,418 --heading=0 --alt=7 --wind=gusty --hour=14.5 --day=0`. Add `--no-wind-study` to compare with the original wind on the same grass. Use `--no-grass-study` independently to restore the original grass mesh and texture.

The shared swell gives the short trains more weight and speed. Signed lean drives cool troughs and warm sun-facing crests across blades, far tufts and ground. The near shader packs signed lean and existing bend into one varying to stay within Godot's limit. Flight forces and weather are unchanged.

Headless import and 400-frame smoke passed. The local viewer at `scratch/grass/layered.html` compares Wilderness in afternoon gusts and morning backlight. Performance and other worlds remain unverified. No known broken tests.
