# Flight music

The eleven stereo cues are original arrangements rendered by `tools/flight_music.py`.
Run it with `--fetch` for the first render. The game only needs the Ogg files.

The upright piano is by Simon Dalzell of Ivy Audio. Piano, arco vibrato and pizzicato
violin samples come from Versilian Studios' [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE/tree/440300901dfe9275fd84e0b7763af1f8443ae62e)
under [CC0](https://github.com/sgossner/VSCO-2-CE/blob/440300901dfe9275fd84e0b7763af1f8443ae62e/LICENSE).

FlightMusic waits for six seconds of flight, plays Paper, then leaves 17–41 seconds
of flight between pieces. Passage, coast and high-clearance cues share the same
player. The Music slider defaults to 65%. The pause menu pauses playback.

Checked with a headless import, 400-frame smoke and a flight mixer capture.
The driver also exercised the placement rules with synthetic inputs.
