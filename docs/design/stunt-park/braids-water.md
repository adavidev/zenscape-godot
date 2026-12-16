# The Braids · water

The Stunt Park river shader now shades shallow fans turquoise and pools blue, with moving white riffles along parts of the submerged gravel edges. The optical depth uses distance from the bank, bend and bar noise. The terrain bed, actual water height and flight physics are unchanged.

Keep the profile’s river silt and rush settings enabled for the comparison. Start at `--world=stunt_park --at=5900,6630`. Headless import and a 400-frame flight smoke passed. No known broken tests. Rendered checks are part of the combined pass.
