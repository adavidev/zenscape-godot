# The Braids gravel

The ground shader follows the actual channel margins and paints an extra raised landing bar through (5900, 6630), running east at −0.68 m of z per metre of x. Keep the width and landing formulas in sync across the shader, EndlessPatch and grass_cell.h. Use `Patch.on_river_bank(x,z,field.last_river)` to omit tufts on both types of gravel.

The headless flight smoke passed. A scratch probe rejected grass on all 9,657 samples of the landing corridor. Rebuild native grass before checking the combined map. Landing, rendered colour and visual margins need the integrated channel layout. No known broken tests.
