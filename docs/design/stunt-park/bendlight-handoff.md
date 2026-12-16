# Light at the bend · Long Narrows

Run `./run-stunt-park.command narrows` on Mac or `run-stunt-park.cmd narrows` on Windows. Follow the water past the gravel bank toward the light beyond the overhang. The gallery in the local checkout at `scratch/bendlight/index.html` has eleven matched views at 10:24 on Full, plus six extra angles under After. The low-pass plane is posed in Godot.

Stunt Park places one local light volume over the far rapid and draws 24 wisps in one MultiMesh. The shader integrates haze and a pair of shafts only to the visible surface. Their angle is art-directed for this opening and modulated by solar direction and cloud cover. It does not trace terrain shadows back to the sun. Only this mist uses the rising spray option. No flight, terrain or time-of-day settings changed.

Mac checks covered headless import, a 400-frame smoke, the boosted flight under the roof and rendered stills. The dummy renderer returned zero for every MultiMesh transform on readback, so that check remains unverified. A separate trace validated all 24 positions going into the renderer. No known existing test breaks. No full suite, performance or Windows run.
