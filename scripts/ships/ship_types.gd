extends RefCounted
## The ships of the 1870s to the 1900s that the navy can put on the water, each
## an entry the physics (warship.gd: hull form, centre of gravity, engine,
## sails, rudder) and the model (vessel_model.gd, or battleship_model.gd for
## the battleship: rig, funnels, deckhouses, paint) both read.
##
## Hull keys are HullForm vars. Sails: area m^2, ce (centre of effort, body
## frame: x starboard, y up, z aft), square (square-rigged). Rig: masts
## [{f (m forward), h (height over the deck), rig: square|gaff|lug|lateen|pole,
## yards, top}], bowsprit (m), funnels [{f, h, r}], houses [{f, l, w, h}].
## Liveries vary the paint per ship; names are picked in turn.
##
## Roles (navy.gd): "navy" lies at anchor or a berth and patrols now and then,
## "merchant" berths, sails off past the islands and comes back, "yacht"
## cruises round and anchors, "fishing" goes out to the grounds, drifts and
## comes home.

const BLACK := Color(0.07, 0.07, 0.075)
const RED := Color(0.45, 0.12, 0.08)
const WHITE := Color(0.92, 0.91, 0.86)
const CANVAS := Color(0.93, 0.89, 0.78)
const OCHRE := Color(0.82, 0.52, 0.18)
const TAN := Color(0.66, 0.32, 0.16)

const TYPES := {
	"battleship": {"kind": "battleship", "role": "navy", "kg": -0.7, "resist": 2.0, "top_speed": 9.0,
		"names": ["HMS Sovereign", "HMS Hydra", "HMS Corsair", "HMS Thetis"]},
	"ironclad": {"kind": "ironclad", "role": "navy", "kg": -0.8, "resist": 1.6, "top_speed": 6.8, "rudder": 14.0, "rudder_rate": 5.0, "upperworks": 5.0,
		# An 1870s central-battery ironclad: an armoured box battery amidships
		# with the big guns at its ports, a ram bow, one funnel and a full
		# ship rig to cruise on (the screw for battle and harbour work).
		"hull": {"length": 88.0, "beam": 17.0, "draught": 7.6, "freeboard": 4.4, "sheer_fwd": 0.9, "sheer_aft": 0.5, "ram": 3.5, "ram_depth": 3.5, "counter": 2.0,
			"bow_fine": 1.9, "stern_fine": 2.3, "bilge": 4.0, "tumblehome": 0.05, "bow_rake": 0.0, "keel_rise": 0.25},
		"sails": [{"area": 700.0, "ce": Vector3(0, 22.0, -24.0), "square": true}, {"area": 780.0, "ce": Vector3(0, 23.0, 0.0), "square": true},
			{"area": 420.0, "ce": Vector3(0, 18.0, 25.0), "square": true}],
		"rig": {"masts": [{"f": 25.0, "h": 38.0, "rig": "square", "yards": 3, "top": true}, {"f": 1.0, "h": 40.0, "rig": "square", "yards": 3, "top": true},
			{"f": -24.0, "h": 32.0, "rig": "square", "yards": 3, "spanker": true}],
			"bowsprit": 10.0, "jib": true, "funnels": [{"f": -9.0, "h": 11.5, "r": 2.1}],
			"houses": [{"f": -2.0, "l": 22.0, "w": 15.5, "h": 2.6}, {"f": -20.0, "l": 6.0, "w": 6.0, "h": 2.2, "teak": true}],
			"ports": true, "boats": 4},
		"liveries": [{"top": BLACK, "boot": Color(0.82, 0.74, 0.52), "bottom": RED, "strake": Color(0.82, 0.74, 0.52), "house": BLACK, "funnel": Color(0.82, 0.74, 0.52), "band": BLACK, "sail": CANVAS},
			{"top": BLACK, "boot": WHITE, "bottom": RED, "strake": WHITE, "house": BLACK, "funnel": BLACK, "band": WHITE, "sail": CANVAS}],
		"names": ["Narenta", "Kerka", "Cetina"]},
	"packet": {"kind": "packet", "role": "merchant", "kg": -0.9, "resist": 1.0, "top_speed": 6.6, "rudder": 9.0, "upperworks": 6.0,
		"hull": {"length": 72.0, "beam": 9.6, "draught": 4.2, "freeboard": 3.8, "sheer_fwd": 1.4, "sheer_aft": 0.4, "ram": 0.0, "counter": 2.6,
			"bow_fine": 2.1, "stern_fine": 2.6, "bilge": 3.4, "tumblehome": 0.02, "bow_rake": 0.8, "keel_rise": 0.35},
		"rig": {"masts": [{"f": 24.0, "h": 22.0, "rig": "pole"}, {"f": -20.0, "h": 19.0, "rig": "pole"}],
			"funnels": [{"f": 2.0, "h": 11.0, "r": 1.45}], "houses": [{"f": 3.0, "l": 34.0, "w": 7.4, "h": 2.4}, {"f": 11.0, "l": 5.0, "w": 9.4, "h": 2.2, "y": 2.4}],
			"boats": 4},
		"liveries": [{"top": BLACK, "boot": WHITE, "bottom": RED, "house": WHITE, "funnel": Color(0.86, 0.66, 0.36), "band": BLACK, "name": "Lloyd Austriaco"},
			{"top": Color(0.12, 0.14, 0.2), "boot": WHITE, "bottom": RED, "house": WHITE, "funnel": Color(0.75, 0.15, 0.1), "band": BLACK, "name": "Navigazione Generale"}],
		"names": ["SS Adria", "SS Medusa", "SS Teodo", "SS Liburnia"]},
	# A cruising liner of the 1900s (after the first steamers built for
	# pleasure cruising, c.1900: a yacht's clipper bow and white paint on a
	# liner's hull), and, after the cross-channel steamers taken up as
	# seaplane carriers in 1914, a pair of folding-wing Short-type seaplanes
	# on her after deck for her defence, hoisted out by the derrick on her
	# mainmast (liner_air.gd: L launches them, they patrol round her, land
	# alongside and are hoisted back in).
	"liner": {"kind": "liner", "role": "yacht", "kg": -0.6, "resist": 1.0, "top_speed": 9.5, "rudder": 22.0, "upperworks": 9.0,
		"hull": {"length": 112.0, "beam": 14.0, "draught": 6.0, "freeboard": 6.4, "sheer_fwd": 2.2, "sheer_aft": 0.8, "ram": 0.0, "counter": 5.5,
			"bow_fine": 2.0, "stern_fine": 3.0, "bilge": 3.4, "tumblehome": 0.02, "bow_rake": 8.0, "keel_rise": 0.35},
		"rig": {"masts": [{"f": 36.0, "h": 26.0, "rig": "pole"}, {"f": -22.0, "h": 24.0, "rig": "pole"}],
			"funnels": [{"f": 13.0, "h": 13.0, "r": 1.9, "rake": 0.1}, {"f": -1.0, "h": 13.0, "r": 1.9, "rake": 0.1}],
			"houses": [{"f": 6.0, "l": 44.0, "w": 11.0, "h": 2.6}, {"f": 8.0, "l": 34.0, "w": 10.0, "h": 2.4, "y": 2.6},
				{"f": 23.0, "l": 5.0, "w": 13.4, "h": 2.2, "y": 5.0}],
			"boats": 6, "bowsprit": 4.0},
		"planes": {"kind": "floatplane", "slots": [-28.0, -41.0], "mast": -22.0},
		"liveries": [{"top": WHITE, "boot": Color(0.78, 0.62, 0.24), "bottom": RED, "house": WHITE, "funnel": Color(0.86, 0.66, 0.36), "band": BLACK, "name": "Riviera cruising line"}],
		"names": ["SS Principessa Iolanda", "SS Aurora"]},
	"steam_yacht": {"kind": "steam_yacht", "role": "yacht", "kg": -0.7, "resist": 1.0, "top_speed": 7.0, "rudder": 6.0, "upperworks": 3.0,
		"hull": {"length": 56.0, "beam": 8.0, "draught": 3.6, "freeboard": 3.0, "sheer_fwd": 1.6, "sheer_aft": 0.5, "ram": 0.0, "counter": 5.0,
			"bow_fine": 1.8, "stern_fine": 2.4, "bilge": 2.5, "tumblehome": 0.0, "bow_rake": 6.0, "keel_rise": 0.3},
		"sails": [{"area": 110.0, "ce": Vector3(0, 9.0, -10.0)}, {"area": 100.0, "ce": Vector3(0, 8.5, 12.0)}],
		"rig": {"masts": [{"f": 14.0, "h": 24.0, "rig": "gaff", "rake": 0.12}, {"f": -14.0, "h": 22.0, "rig": "gaff", "rake": 0.12}],
			"funnels": [{"f": 0.0, "h": 8.0, "r": 1.2, "rake": 0.14}], "houses": [{"f": 2.0, "l": 20.0, "w": 5.0, "h": 2.2, "teak": true}],
			"bowsprit": 7.0, "boats": 2},
		"liveries": [{"top": WHITE, "boot": Color(0.78, 0.62, 0.24), "bottom": Color(0.2, 0.42, 0.3), "house": Color(0.55, 0.38, 0.22), "funnel": Color(0.88, 0.7, 0.42), "band": BLACK},
			{"top": BLACK, "boot": Color(0.78, 0.62, 0.24), "bottom": RED, "house": Color(0.55, 0.38, 0.22), "funnel": Color(0.88, 0.7, 0.42), "band": BLACK}],
		"names": ["Erin", "Venetia", "Margarita"]},
	"cutter": {"kind": "cutter", "role": "yacht", "kg": -1.9, "resist": 1.0, "top_speed": 0.0, "rudder": 3.2, "rudder_rate": 14.0, "upperworks": 0.3,
		"hull": {"length": 22.0, "beam": 5.4, "draught": 3.4, "freeboard": 1.2, "sheer_fwd": 0.7, "sheer_aft": 0.2, "ram": 0.0, "counter": 4.5,
			"bow_fine": 1.7, "stern_fine": 2.0, "bilge": 1.9, "tumblehome": 0.0, "bow_rake": 3.0, "keel_rise": 0.25},
		"sails": [{"area": 200.0, "ce": Vector3(0, 10.0, 2.0)}, {"area": 85.0, "ce": Vector3(0, 7.5, -9.0)}],
		"rig": {"masts": [{"f": 3.5, "h": 26.0, "rig": "gaff", "boom": 17.0}], "bowsprit": 9.0, "jib": true},
		"liveries": [{"top": WHITE, "boot": Color(0.78, 0.62, 0.24), "bottom": Color(0.22, 0.4, 0.32), "sail": CANVAS},
			{"top": Color(0.08, 0.2, 0.14), "boot": Color(0.78, 0.62, 0.24), "bottom": Color(0.5, 0.5, 0.48), "sail": CANVAS}],
		"names": ["Thistle", "Valkyrie", "Meteor"]},
	"schooner": {"kind": "schooner", "role": "merchant", "kg": -0.9, "resist": 1.0, "top_speed": 0.0, "rudder": 3.0, "rudder_rate": 10.0, "upperworks": 0.6,
		"hull": {"length": 30.0, "beam": 7.4, "draught": 3.1, "freeboard": 1.8, "sheer_fwd": 1.0, "sheer_aft": 0.4, "ram": 0.0, "counter": 2.5,
			"bow_fine": 1.9, "stern_fine": 2.2, "bilge": 2.6, "tumblehome": 0.0, "bow_rake": 1.2, "keel_rise": 0.25},
		"sails": [{"area": 105.0, "ce": Vector3(0, 9.0, -4.0)}, {"area": 135.0, "ce": Vector3(0, 10.0, 5.5)}, {"area": 55.0, "ce": Vector3(0, 7.0, -15.0)}],
		"rig": {"masts": [{"f": 6.0, "h": 22.0, "rig": "gaff", "boom": 7.0}, {"f": -4.0, "h": 24.0, "rig": "gaff", "boom": 11.0}], "bowsprit": 8.0, "jib": true},
		"liveries": [{"top": Color(0.12, 0.28, 0.2), "boot": WHITE, "bottom": RED, "sail": CANVAS}, {"top": BLACK, "boot": Color(0.8, 0.7, 0.3), "bottom": RED, "sail": CANVAS}],
		"names": ["Stella Maris", "Speranza"]},
	"brig": {"kind": "brig", "role": "merchant", "kg": -1.0, "resist": 1.0, "top_speed": 0.0, "rudder": 4.0, "rudder_rate": 8.0, "upperworks": 0.8,
		"hull": {"length": 33.0, "beam": 8.6, "draught": 3.6, "freeboard": 2.3, "sheer_fwd": 1.2, "sheer_aft": 0.6, "ram": 0.0, "counter": 2.0,
			"bow_fine": 1.8, "stern_fine": 2.2, "bilge": 2.8, "tumblehome": 0.04, "bow_rake": 1.0, "keel_rise": 0.25},
		"sails": [{"area": 240.0, "ce": Vector3(0, 13.0, -6.0), "square": true}, {"area": 260.0, "ce": Vector3(0, 14.0, 6.0), "square": true}, {"area": 50.0, "ce": Vector3(0, 8.0, -17.0)}],
		"rig": {"masts": [{"f": 7.0, "h": 25.0, "rig": "square", "yards": 4}, {"f": -5.0, "h": 27.0, "rig": "square", "yards": 4, "spanker": true}], "bowsprit": 9.0, "jib": true, "ports": true},
		"liveries": [{"top": BLACK, "boot": WHITE, "bottom": RED, "strake": WHITE, "sail": CANVAS}, {"top": Color(0.3, 0.22, 0.14), "boot": Color(0.86, 0.78, 0.5), "bottom": RED, "strake": Color(0.86, 0.78, 0.5), "sail": CANVAS}],
		"names": ["Fortuna", "Due Fratelli"]},
	"barque": {"kind": "barque", "role": "merchant", "kg": -1.5, "resist": 1.0, "top_speed": 0.0, "rudder": 10.0, "rudder_rate": 6.0, "upperworks": 1.0,
		"hull": {"length": 66.0, "beam": 11.0, "draught": 5.4, "freeboard": 3.0, "sheer_fwd": 1.6, "sheer_aft": 0.8, "ram": 0.0, "counter": 3.0,
			"bow_fine": 2.0, "stern_fine": 2.6, "bilge": 3.0, "tumblehome": 0.03, "bow_rake": 2.0, "keel_rise": 0.3},
		"sails": [{"area": 650.0, "ce": Vector3(0, 20.0, -16.0), "square": true}, {"area": 720.0, "ce": Vector3(0, 21.0, 0.0), "square": true},
			{"area": 220.0, "ce": Vector3(0, 13.0, 18.0)}, {"area": 140.0, "ce": Vector3(0, 12.0, -36.0)}],
		"rig": {"masts": [{"f": 18.0, "h": 40.0, "rig": "square", "yards": 5}, {"f": 0.0, "h": 42.0, "rig": "square", "yards": 5}, {"f": -17.0, "h": 32.0, "rig": "gaff", "boom": 12.0}],
			"bowsprit": 14.0, "jib": true, "houses": [{"f": -26.0, "l": 9.0, "w": 6.0, "h": 2.0, "teak": true}], "ports": true},
		"liveries": [{"top": Color(0.42, 0.44, 0.46), "boot": WHITE, "bottom": RED, "strake": BLACK, "sail": CANVAS}, {"top": BLACK, "boot": WHITE, "bottom": RED, "strake": WHITE, "sail": CANVAS}],
		"names": ["Elisa", "Nostra Signora"]},
	"trabaccolo": {"kind": "trabaccolo", "role": "merchant", "kg": -0.4, "resist": 1.0, "top_speed": 0.0, "rudder": 1.8, "rudder_rate": 14.0, "upperworks": 0.3,
		"hull": {"length": 18.0, "beam": 5.6, "draught": 1.8, "freeboard": 1.3, "sheer_fwd": 1.0, "sheer_aft": 0.6, "ram": 0.0, "counter": 0.5,
			"bow_fine": 1.35, "stern_fine": 1.5, "bilge": 2.6, "tumblehome": 0.0, "bow_rake": 0.3, "keel_rise": 0.2},
		"sails": [{"area": 68.0, "ce": Vector3(0, 6.5, -2.5)}, {"area": 52.0, "ce": Vector3(0, 6.0, 4.5)}, {"area": 14.0, "ce": Vector3(0, 4.0, -10.5)}],
		"rig": {"masts": [{"f": 3.0, "h": 13.0, "rig": "lug"}, {"f": -4.5, "h": 11.5, "rig": "lug"}], "bowsprit": 4.0, "jib": true, "eyes": true},
		"liveries": [{"top": Color(0.18, 0.36, 0.5), "boot": Color(0.85, 0.75, 0.2), "bottom": BLACK, "sail": OCHRE, "emblem": "sun"},
			{"top": Color(0.62, 0.16, 0.12), "boot": WHITE, "bottom": BLACK, "sail": TAN, "emblem": "cross"},
			{"top": Color(0.16, 0.4, 0.26), "boot": Color(0.9, 0.86, 0.7), "bottom": BLACK, "sail": OCHRE, "emblem": "moon"}],
		"names": ["Madonna del Carmine", "San Nicolò", "Sant'Antonio"]},
	"bragozzo": {"kind": "bragozzo", "role": "fishing", "kg": -0.25, "resist": 1.0, "top_speed": 0.0, "rudder": 2.2, "rudder_rate": 16.0, "upperworks": 0.2,
		"hull": {"length": 13.0, "beam": 4.3, "draught": 0.9, "freeboard": 1.0, "sheer_fwd": 0.9, "sheer_aft": 0.6, "ram": 0.0, "counter": 0.2,
			"bow_fine": 1.6, "stern_fine": 1.8, "bilge": 6.0, "tumblehome": 0.0, "bow_rake": 0.6, "keel_rise": 0.1},
		"sails": [{"area": 42.0, "ce": Vector3(0, 5.0, -1.5)}, {"area": 26.0, "ce": Vector3(0, 4.2, 3.6)}],
		"rig": {"masts": [{"f": 1.5, "h": 10.0, "rig": "lug"}, {"f": -3.6, "h": 8.0, "rig": "lug"}], "eyes": true},
		"liveries": [{"top": Color(0.08, 0.08, 0.08), "boot": Color(0.85, 0.2, 0.12), "bottom": BLACK, "sail": Color(0.86, 0.42, 0.12), "emblem": "sun"},
			{"top": Color(0.08, 0.08, 0.08), "boot": Color(0.2, 0.5, 0.3), "bottom": BLACK, "sail": Color(0.9, 0.7, 0.2), "emblem": "cross"},
			{"top": Color(0.08, 0.08, 0.08), "boot": Color(0.95, 0.85, 0.2), "bottom": BLACK, "sail": Color(0.72, 0.18, 0.12), "emblem": "stripes"}],
		"names": ["Beata Vergine", "Due Sorelle", "San Marco"]},
	# The island ferries (scripts/city/ferries/: not in the navy's FLEET; the
	# city's ferry landings build them). A screw passenger steamer of the
	# 1890s-1900s, after the lagoon and gulf steamers of Venice, Naples and
	# the Dalmatian coast: a low black hull, a long white saloon with an
	# awning over the deck above it, a tall thin funnel; and a paddle steamer
	# of the same years (the lake and coast paddlers), her wheels in paddle
	# boxes either side amidships.
	"ferry": {"kind": "ferry", "role": "merchant", "kg": -0.5, "resist": 1.0, "top_speed": 6.0, "rudder": 4.0, "upperworks": 2.5,
		"hull": {"length": 36.0, "beam": 6.4, "draught": 1.9, "freeboard": 1.6, "sheer_fwd": 0.9, "sheer_aft": 0.3, "ram": 0.0, "counter": 1.8,
			"bow_fine": 1.9, "stern_fine": 2.2, "bilge": 2.6, "tumblehome": 0.0, "bow_rake": 1.2, "keel_rise": 0.2},
		"rig": {"masts": [{"f": 13.0, "h": 11.0, "rig": "pole"}],
			"funnels": [{"f": 2.0, "h": 7.5, "r": 0.62, "rake": 0.08}],
			"houses": [{"f": -2.0, "l": 22.0, "w": 5.2, "h": 2.2}, {"f": 7.5, "l": 2.6, "w": 3.2, "h": 1.8, "y": 2.2}],
			"awning": {"f": -5.0, "l": 18.0, "w": 5.8, "h": 2.1, "y": 2.2},
			"boats": 2},
		"liveries": [{"top": BLACK, "boot": WHITE, "bottom": RED, "house": WHITE, "funnel": Color(0.86, 0.66, 0.36), "band": BLACK, "awning": Color(0.92, 0.9, 0.82), "name": "Island steam ferries"},
			{"top": Color(0.12, 0.2, 0.16), "boot": WHITE, "bottom": RED, "house": WHITE, "funnel": BLACK, "band": Color(0.75, 0.15, 0.1), "awning": Color(0.86, 0.74, 0.56), "name": "Gulf steam navigation"}],
		"names": ["Isola", "Marina", "Gabbiano", "Sirena", "Stella del Mare", "Lido"]},
	"paddle_ferry": {"kind": "paddle_ferry", "role": "merchant", "kg": -0.5, "resist": 1.0, "top_speed": 6.5, "rudder": 4.0, "upperworks": 3.0,
		"hull": {"length": 44.0, "beam": 6.2, "draught": 1.6, "freeboard": 1.8, "sheer_fwd": 1.0, "sheer_aft": 0.4, "ram": 0.0, "counter": 1.6,
			"bow_fine": 2.0, "stern_fine": 2.1, "bilge": 2.2, "tumblehome": 0.0, "bow_rake": 1.6, "keel_rise": 0.15},
		"rig": {"masts": [{"f": 17.0, "h": 12.0, "rig": "pole"}],
			"funnels": [{"f": -1.0, "h": 8.5, "r": 0.75, "rake": 0.1}],
			"houses": [{"f": -11.0, "l": 14.0, "w": 5.4, "h": 2.2}, {"f": 9.0, "l": 8.0, "w": 5.0, "h": 2.2}, {"f": 2.0, "l": 3.0, "w": 9.0, "h": 1.4, "y": 3.2}],
			"awning": {"f": -11.0, "l": 13.0, "w": 6.0, "h": 2.1, "y": 2.2},
			"paddles": {"f": 2.0, "r": 2.6, "w": 2.2},
			"boats": 2},
		"liveries": [{"top": BLACK, "boot": WHITE, "bottom": RED, "house": WHITE, "funnel": Color(0.86, 0.66, 0.36), "band": BLACK, "awning": Color(0.92, 0.9, 0.82), "paddle_box": WHITE},
			{"top": WHITE, "boot": BLACK, "bottom": RED, "house": WHITE, "funnel": Color(0.75, 0.15, 0.1), "band": BLACK, "awning": Color(0.82, 0.3, 0.22), "paddle_box": BLACK}],
		"names": ["Regina", "Principessa", "Città di Lussino", "Vittoria"]},
	"fishing": {"kind": "fishing", "role": "fishing", "kg": -0.25, "resist": 1.0, "top_speed": 0.0, "rudder": 0.8, "rudder_rate": 20.0, "upperworks": 0.1,
		"hull": {"length": 8.5, "beam": 2.8, "draught": 0.8, "freeboard": 0.8, "sheer_fwd": 0.5, "sheer_aft": 0.4, "ram": 0.0, "counter": 0.0,
			"bow_fine": 1.6, "stern_fine": 1.6, "bilge": 2.4, "tumblehome": 0.0, "bow_rake": 0.3, "keel_rise": 0.1},
		"sails": [{"area": 24.0, "ce": Vector3(0, 3.8, -0.5)}],
		"rig": {"masts": [{"f": 1.5, "h": 5.5, "rig": "lateen"}]},
		"liveries": [{"top": WHITE, "boot": Color(0.15, 0.35, 0.62), "bottom": Color(0.15, 0.35, 0.62), "sail": CANVAS},
			{"top": Color(0.2, 0.45, 0.55), "boot": WHITE, "bottom": RED, "sail": CANVAS},
			{"top": Color(0.85, 0.75, 0.35), "boot": Color(0.15, 0.35, 0.62), "bottom": RED, "sail": Color(0.95, 0.92, 0.84)}],
		"names": ["Gozzo", "Leuto", "Pescatore", "Stella", "Rondine"]},
}

## The harbour's company: how many of each, largest first.
const FLEET := [["battleship", 3], ["ironclad", 1], ["liner", 1], ["packet", 2], ["barque", 1], ["steam_yacht", 1], ["brig", 1], ["schooner", 1],
	["cutter", 1], ["trabaccolo", 2], ["bragozzo", 3], ["fishing", 4]]

static func spec(kind: String) -> Dictionary:
	return TYPES[kind]
