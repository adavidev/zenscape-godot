# The Hanging Garden waterfall

Call `garden_fall.gd`’s `build(parent,field)` once with an identity Node3D in the active Garden. No tick needed. This reuses the wilderness water volume and foam shaders. The lip starts at XZ (9620,2410), 518 m above sea. The jet lands 24 m along (-0.28,-0.96), at 368 m above sea. Tune the constants against the dressed rock face.

Headless import, eight scratch checks of the instantiated waterfall in the flight scene and a 400-frame smoke of the unwired park passed. Trunk owns the scene hook, landing pool, rock clearance and visual review. No known test breakage.
