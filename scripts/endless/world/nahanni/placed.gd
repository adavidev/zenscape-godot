extends RefCounted
## Nahanni's placed sites (read by scripts/endless/placed_sites.gd; the row
## format is wilderness/placed.gd's): the megaliths, kind `megalith`
## (scripts/endless/kinds/megalith.gd, layouts in megalith_lay.gd), giant
## sarsens and trilithons in the world's ruin tone (the profile's
## "ruin_tone"). Each stone stands on the land as it is when the site is
## built, so a row names only where the site stands and how it is laid out;
## move one with the layout file (or here), add one with a row.
##
## Each site: [handle, kind, skin, x, z, heading, params]; heading in degrees,
## 0 faces north (-Z), 90 west (-X). params: the layout's (megalith_lay.gd)
## and the reader's (clear: trees and rock groups kept off; clears: more
## circles [m right, m ahead, r]).
const SITES := [
	# The great ring on the open field east of the river, in view of the fin
	# ridge: thirty sarsens under a ring of lintels (191 m across, 13 m
	# between stones, lintels 24 m up), a horseshoe of five trilithons
	# inside (32 m) opening south-south-east down the avenue.
	["nahanni/great_ring","megalith","ring",270.0,120.0,207.0,{"seed":11,"stones":30,"trilithons":5,"inner":50.0,"clear":125.0}],
	# The avenue up to it: two lintelled rows 40 m apart, 260 m long, to fly
	# down the inside of or weave through, a stretch of one fallen.
	["nahanni/avenue","megalith","row",400.0,378.0,26.8,{"seed":5,"rows":2,"length":260.0,"apart":40.0,"clear":40.0,
		"clears":[[0,-110,40],[0,-55,40],[0,55,40],[0,110,40]]}],
	# The gate at the narrows below the pass: one giant trilithon over the
	# river (a 40 m slot, 46 m up), its fallen partner behind it upstream.
	["nahanni/narrows_gate","megalith","gate",-540.0,3400.0,0.0,{"seed":3,"slot":40.0,"w":10.0,"t":5.0,"h":46.0,"behind":150.0,"partner_x":-35.0,"clear":60.0,
		"clears":[[0,-150,50]]}],
	# The drowned ring on the west lake's shore: twenty sarsens, half of them
	# standing in the water, most of their lintels fallen in.
	["nahanni/drowned_ring","megalith","ring",-2470.0,-2975.0,135.0,{"seed":7,"stones":20,"r":62.0,"missing":0.2,"fallen":0.55,"leaning":2,"clear":80.0}],
	# The broken arc on the bench over the east lake: a horseshoe of five
	# trilithons opening to the water inside the back half of a ring.
	["nahanni/lake_arc","megalith","ring",2840.0,-2405.0,0.0,{"seed":19,"stones":26,"arc":0.5,"r":84.0,"trilithons":5,"inner":46.0,"th":30.0,"altar":false,"clear":145.0}],

	# The ruins, kind `isle_ruin` (scripts/endless/kinds/isle_ruin.gd): the
	# archived aqueduct isle's own kit (the code ruin kit's aqueduct and gothic
	# pieces, its stone and ivy), grown 1.6x: lines to fly, each a different
	# one. --ruins=0: none; --ruins=temple: the temple-kit ruins below instead
	# (params.off / params.on). Each row's heading lays its frame along its
	# line, +X down it (the flight's solid stays tight round it); the line
	# itself is in world XZ.
	#
	# Two tiers striding over the main river where the upper valley opens out
	# of the narrows: ragged broken ends, a fallen span (a stump either side)
	# west of the river, the river under the lower arcade's fourth arch east of
	# the gap; thread the lower arches (15 m clear) or the upper. Lengthened
	# (runs after the first; --isle-long=0 builds the first alone): west,
	# past a gap, single-tier spans at the two-tier's upper deck level where
	# its lower tier has sunk into the knoll, over the dip beyond with a fallen
	# span; east, past a fallen span, a short single tier stepped up onto the
	# rising slope, broken off. Further either way the land climbs too fast.
	["nahanni/isle_viaduct","isle_ruin","aqueduct",12.0,2519.0,-36.87,{"seed":31,"off":["--ruins=0","--ruins=temple"],"reach":3600.0,
		"line":[[-360.0,2240.0],[560.0,2930.0]],"runs":[[350.0,"<TTT>.<TTTTT>"],
			[154.64,"<SS>.<SSS>.",238.7],[580.88,".<SS>",243.0]],
		"clear_line":[[40.0,[[-88.0,2444.0],[112.0,2594.0]]],[30.0,[[-240.0,2330.0],[-88.0,2444.0]]],[30.0,[[112.0,2594.0],[184.0,2648.0]]]]}],
	# The ridge (spec-isle-sets.md task 2): a ruined cathedral along the wedge's top,
	# kind gorge_ruin, items in world coordinates. Flown south to north: in
	# through the west front's portal (tower at its left corner), down a nave of
	# seven bays (two rib-broken, one with a fallen pier) between aisle walls torn
	# open in places, out through the east end's portal under the great window.
	# Laid out on measured land by the isle-sets loop (scratch cath/gen.py).
	# --ridge=old: the old arcade instead; --ridge=0 or --ruins=0: none.
	["nahanni/ridge_cathedral","gorge_ruin","",91.78,817.8,0.0,{"y":0.0,"off":["--ridge=old","--ridge=0","--ruins=0","--ruins=temple"],"reach":1600.0,
		"items":[["gwall_plain_b",85.64,193.73,877.3,24.21,0,1.0],
		["gwall_plain_t_a",85.64,211.73,877.3,24.21,0,1.0],
		["gwall_portal_a",103.88,193.63,869.1,24.21,0,1.0],
		["gwall_plain_c",122.12,192.97,860.9,24.21,0,1.0],
		["gwall_edge_t_a",122.12,210.97,860.9,24.21,0,1.0],
		["gwall_plain_c",61.44,197.27,774.7,204.21,0,1.0],
		["gwall_edge_t_a",61.44,215.27,774.7,204.21,0,1.0],
		["gwall_portal_a",61.44,196.27,774.7,24.21,0,1.0],
		["gwall_window_t_a",61.44,232.27,774.7,24.21,0,1.0],
		["gwall_plain_t_a",79.68,196.28,766.5,24.21,0,1.0],
		["cath_bay_a",108.9,195.17,855.88,-155.79,0,1.0],
		["cath_bay_broken_a",103.16,195.89,843.11,-155.79,0,1.0],
		["cath_bay_b",97.42,196.61,830.34,24.21,0,1.0],
		["cath_bay_fallen_a",91.68,197.33,817.57,-155.79,0,1.0],
		["cath_bay_a",85.94,198.05,804.8,24.21,0,1.0],
		["cath_bay_broken_b",80.2,198.77,792.03,-155.79,0,1.0],
		["cath_bay_b",74.46,199.49,779.27,-155.79,0,1.0],
		["gwall_plain_t_a",88.36,194.1,873.61,114.21,0,0.825],
		["gwall_plain_b",81.6,193.2,858.56,114.21,0,0.825],
		["gwall_edge_t_a",74.83,196.06,843.51,114.21,0,0.825],
		["gwall_edge_t_a",54.54,197.18,798.36,294.21,0,0.825],
		["gwall_plain_t_a",54.54,198.32,798.36,114.21,0,0.825],
		["gwall_plain_c",135.79,193.06,852.29,114.21,0,0.825],
		["gwall_edge_t_a",129.03,193.1,837.24,114.21,0,0.825],
		["gwall_edge_t_a",101.96,196.42,777.04,294.21,0,0.825],
		["gwall_plain_b",101.96,195.43,777.04,114.21,0,0.825],
		["cath_tower_base_a",77.93,195.7,879.67,24.21,0,1.0],
		["cath_tower_stage_a",77.93,207.7,879.67,24.21,0,1.0],
		["cath_tower_stage_a",77.93,219.7,879.67,24.21,0,1.0],
		["cath_tower_belfry_a",77.93,231.7,879.67,24.21,0,1.0],
		["cath_tower_crown_a",77.93,245.7,879.67,24.21,0,1.0]],
		"clear_line":[45.0,[[137.6,919.7],[46.0,715.9]]]}],
	# A broken gothic arcade along the wedge's top: four pointed arches in a
	# line to fly through one after the other, lancet walls, a buttress and a
	# fallen pier beside them, then off the wedge's tip over the field. Grown a
	# little more than the aqueducts (1.85): the kit's lone arch is narrower.
	# Behind --ridge=old since the cathedral took the ridge.
	["nahanni/isle_wedge","isle_ruin","arcade",91.6,797.8,110.3,{"seed":17,"grow":1.85,"on":"--ridge=old","off":["--ruins=0","--ruins=temple"],
		"line":[[135.0,915.0],[48.0,680.0]],
		"items":[[30,0,"arch"],[62,-16,"lancet_wall",90],[85,0,"arch"],[115,14,"fallen_pier",20],[140,0,"arch"],[170,-15,"buttress",0],[195,0,"arch"],[225,12,"pier"]],
		"clear_line":[40.0,[[150.0,955.0],[40.0,660.0]]]}],
	# From the east valley's shore out into the east lake: low over the shore,
	# two spans fallen at the water's edge, tall over the water (the arches
	# some 30 m over it), a gap, then one pier alone in the lake with its
	# broken spans either side. Lengthened (--isle-long=0: the first run
	# alone) on out across the lake: two spans past a gap,
	# a two-tier stretch over the deep water (its upper deck level with the
	# single tier's), a gap, single-tier spans, a fallen pair, and a last
	# broken pier in the shallows.
	["nahanni/isle_lake","isle_ruin","aqueduct",2508.3,-2848.0,34.38,{"seed":41,"off":["--ruins=0","--ruins=temple"],"reach":3200.0,
		"line":[[2061.0,-2542.0],[2824.0,-3064.0]],"runs":[[400.0,"<SSSS>..<SSS>.<>",-27.0],
			[684.16,".<SS>..","=0"],[808.48,"<TTTTT>.",-33.0],[950.56,"<SSSS>..<S>","=0"]],
		"clear_line":[[35.0,[[2382.9,-2762.2],[2634.6,-2934.4]]],[30.0,[[2634.6,-2934.4],[3010.1,-3191.3]]]]}],
	# The gorge ruins, kind `gorge_ruin` (scripts/endless/kinds/gorge_ruin.gd),
	# items in world coordinates [id, x, y, z, yaw, pitch, scale, ext?]. Round 4
	# (spec-isle-sets.md task 1): three full-height landmarks with bare gorge
	# between, each rooted in both cliffs: the gate at the head, the bridge in
	# the open reach, the slalom of fins in the lower pinch. Laid out from the
	# land's cross-sections by the isle-sets loop (scratch r4.py).
	# --gorge-ruins=0 or --ruins=0: none; --gorge-ruins=old: round 3's five beats instead.
	# The gate: a curtain wall across the head of the gorge, river to near the rim; the river arch, the portal over it, a broken window at the top.
	["nahanni/gorge_gate4","gorge_ruin","",-640.08,-619.68,0.0,{"y":0.0,"off":["--gorge-ruins=0","--ruins=0","--gorge-ruins=old"],"reach":1600.0,
		"items":[["gwall_plain_rf_a",-641.47,30.6,-589.71,87.33,0,1.1],
			["gwall_river_a",-640.45,30.6,-611.69,87.33,0,1.1],
			["gwall_plain_rf_a",-638.4,30.6,-655.64,-92.67,0,1.1],
			["gwall_plain_r_b",-641.47,50.4,-589.71,87.33,0,1.1],
			["gwall_portal_a",-640.45,50.4,-611.69,87.33,0,1.1],
			["gwall_plain_r_c",-638.4,50.4,-655.64,-92.67,0,1.1],
			["gwall_plain_r_c",-641.47,70.2,-589.71,87.33,0,1.1],
			["gwall_plain_r_a",-638.4,70.2,-655.64,-92.67,0,1.1],
			["gwall_plain_rt_a",-641.47,90,-589.71,87.33,0,1.1],
			["gwall_window_a",-640.45,90,-611.69,87.33,0,1.1],
			["gwall_plain_rt_a",-638.4,90,-655.64,-92.67,0,1.1]]}],
	# The bridge: a three-tier arcade over the open reach, cliff to cliff; the low tier whole but one bay broken, the middle and top tiers partly gone.
	["nahanni/gorge_bridge4","gorge_ruin","",-665.13,-849.02,0.0,{"y":0.0,"off":["--gorge-ruins=0","--ruins=0","--gorge-ruins=old"],"reach":1600.0,
		"items":[["arcade_low_a",-704.57,24.05,-861.27,-17.25,0,1],
			["arcade_low_r_a",-687.38,24.05,-855.93,-17.25,0,1],
			["arcade_low_r_a",-670.19,24.05,-850.59,-17.25,0,1],
			["arcade_low_r_a",-653,24.05,-845.25,-17.25,0,1],
			["arcade_low_r_a",-635.81,24.05,-839.91,-17.25,0,1],
			["arcade_low_r_a",-618.62,24.05,-834.57,-17.25,0,1],
			["arcade_low_end_a",-713.16,24.05,-863.94,-17.25,0,1],
			["arcade_low_end_a",-610.02,24.05,-831.9,162.75,0,1],
			["arcade_mid_a",-704.57,54.05,-861.27,-17.25,0,1],
			["arcade_mid_r_a",-687.38,54.05,-855.93,-17.25,0,1],
			["arcade_mid_r_a",-670.19,54.05,-850.59,-17.25,0,1],
			["arcade_mid_broken_r_a",-653,54.05,-845.25,-17.25,0,1],
			["arcade_mid_end_a",-713.16,54.05,-863.94,-17.25,0,1],
			["arcade_mid_a",-618.62,54.05,-834.57,-17.25,0,1],
			["arcade_mid_end_a",-610.02,54.05,-831.9,162.75,0,1],
			["arcade_top_a",-687.38,76.05,-855.93,-17.25,0,1],
			["arcade_top_broken_r_a",-670.19,76.05,-850.59,-17.25,0,1]]}],
	# The slalom: five fins from alternate cliffs in the lower pinch, each a curtain wall broken off mid-gorge; the third keeps its river arch.
	["nahanni/gorge_slalom4","gorge_ruin","",-1010.60,-1073.68,0.0,{"y":0.0,"off":["--gorge-ruins=0","--ruins=0","--gorge-ruins=old"],"reach":1600.0,
		"items":[["gwall_plain_rf_a",-935.79,22.67,-982.14,80.01,0,1],
			["gwall_edge_f_a",-932.32,22.67,-1001.84,80.01,0,1],
			["gwall_plain_r_c",-937,40.67,-975.25,80.01,0,1],
			["gwall_edge_a",-933.53,40.67,-994.94,80.01,0,1],
			["gwall_plain_r_a",-938.91,58.67,-964.41,80.01,0,1],
			["gwall_edge_a",-935.44,58.67,-984.11,80.01,0,1],
			["gwall_edge_rt_a",-937.18,76.67,-974.26,80.01,0,1],
			["gwall_plain_rf_a",-988.4,22.02,-1053.26,-91.71,0,1],
			["gwall_edge_f_a",-988.99,22.02,-1033.26,-91.71,0,1],
			["gwall_plain_rt_a",-988.04,40.02,-1065.25,-91.71,0,1],
			["gwall_edge_t_a",-988.64,40.02,-1045.26,-91.71,0,1],
			["gwall_plain_rf_a",-1071.08,22.39,-1048.24,26.56,0,1],
			["gwall_river_a",-1053.19,22.39,-1057.18,26.56,0,1],
			["gwall_plain_rf_a",-1017.42,22.39,-1075.07,-153.44,0,1],
			["gwall_plain_r_c",-1073.41,40.39,-1047.08,26.56,0,1],
			["gwall_edge_a",-1055.52,40.39,-1056.02,26.56,0,1],
			["gwall_plain_rt_a",-1092.19,58.39,-1037.69,26.56,0,1],
			["gwall_edge_t_a",-1074.3,58.39,-1046.63,26.56,0,1],
			["gwall_plain_rf_a",-1007,20.05,-1113.11,-178,0,1],
			["gwall_edge_f_a",-1026.99,20.05,-1112.42,-178,0,1],
			["gwall_plain_r_c",-1006,38.05,-1113.15,-178,0,1],
			["gwall_edge_a",-1025.99,38.05,-1112.45,-178,0,1],
			["gwall_plain_r_a",-998,56.05,-1113.43,-178,0,1],
			["gwall_edge_a",-1017.99,56.05,-1112.73,-178,0,1],
			["gwall_plain_rt_a",-982.01,74.05,-1113.98,-178,0,1],
			["gwall_edge_t_a",-1002,74.05,-1113.29,-178,0,1],
			["gwall_plain_rf_a",-1070.03,19.27,-1190.35,-26.17,0,1],
			["gwall_edge_f_a",-1052.08,19.27,-1181.54,-26.17,0,1],
			["gwall_plain_r_c",-1076.31,37.27,-1193.44,-26.17,0,1],
			["gwall_edge_a",-1058.36,37.27,-1184.62,-26.17,0,1],
			["gwall_edge_rt_a",-1064.64,55.27,-1187.71,-26.17,0,1]]}],
	# Round 3, behind --gorge-ruins=old: one road down the gorge from a gate to a
	# chapel in five beats (gate arches, broken bridge, aqueduct, collapse, chapel).
	# The gate: two arches stacked across the slot below the fall, a two-storey frame.
	["nahanni/gorge_gate","gorge_ruin","",-519.92,-625.66,0.0,{"y":0.0,"on":"--gorge-ruins=old","off":["--ruins=0"],"reach":1600.0,
		"items":[["gothic_arch_b",-519.92,34.68,-625.66,89.59,0,1.9],
			["gothic_arch_c",-519.92,74.68,-625.66,89.59,0,2.5]]}],
	# The broken bridge: the great bridge over the reach, its middle gone, its deck fallen on the banks below.
	["nahanni/gorge_bridge","gorge_ruin","",-696.2,-770.91,0.0,{"y":0.0,"on":"--gorge-ruins=old","off":["--ruins=0"],"reach":1600.0,
		"items":[["span_bridge_brokent_a",-698.23,67.52,-770.39,-25.05,0,2],
			["span_lintel_a",-709.21,29.64,-771.11,44.95,0,1],
			["span_lintel_a",-682.77,28.5,-770.99,85.44,0,0.9],
			["span_lintel_a",-695.79,28.13,-771.47,-15.05,0,0.8],
			["gothic_fallen_pier_a",-691.43,28.22,-757.25,-65.19,0,1.6],
			["gothic_fallen_pier_a",-699.79,28.92,-784.26,5.44,0,1.6]]}],
	# The aqueduct: a two-storey viaduct wall to wall, legs to the floor.
	["nahanni/gorge_aqueduct","gorge_ruin","",-648.56,-908.92,0.0,{"y":0.0,"on":"--gorge-ruins=old","off":["--ruins=0"],"reach":1600.0,
		"items":[["aqueduct_two_tier_b",-702.8,54.8,-898.23,11.15,0,1.04,{"feet":[[-5.55,3.56,0],[5.55,-15.32,0]],"brk":false,"seed":31}],
			["aqueduct_two_tier_r_c",-684.72,54.8,-901.79,11.15,0,1.04,{"feet":[[5.55,-16.31,0]],"brk":false,"seed":32}],
			["aqueduct_two_tier_r_a",-666.64,54.8,-905.36,11.15,0,1.04,{"feet":[[5.55,-18.08,0]],"brk":false,"seed":33}],
			["aqueduct_two_tier_r_b",-648.56,54.8,-908.92,11.15,0,1.04,{"feet":[[5.55,-17,0]],"brk":false,"seed":34}],
			["aqueduct_two_tier_r_c",-630.48,54.8,-912.48,11.15,0,1.04,{"feet":[[5.55,-15.8,0]],"brk":false,"seed":35}],
			["aqueduct_two_tier_r_a",-612.4,54.8,-916.05,11.15,0,1.04,{"feet":[[5.55,-10.44,0]],"brk":false,"seed":36}],
			["aqueduct_two_tier_r_b",-594.32,54.8,-919.61,11.15,0,1.04,{"feet":[[5.55,11.76,0]],"brk":false,"seed":37}]]}],
	# The collapse: struts fallen like the treads of a stair, 46 m up down to 9 m by the river, two snapped, one slot.
	["nahanni/gorge_collapse","gorge_ruin","",-998.8,-1028.51,0.0,{"y":0.0,"on":"--gorge-ruins=old","off":["--ruins=0"],"reach":1600.0,
		"items":[["span_col50_tilt_a",-933.29,60.54,-981.71,84.2,-12,1.62],
			["span_col50_snap_tilt_a",-969.99,53.27,-988.36,80.26,-13,1.35],
			["span_seat_a",-959.06,65.53,-1051.99,-99.74,0,1.35],
			["span_col50_tilt_a",-1010.61,50.78,-1001.79,64.84,-12,1.2],
			["span_seat_a",-1009.99,50.15,-1003.12,64.84,0,1.2],
			["span_seat_a",-986.37,62.98,-1053.39,-115.16,0,1.2],
			["span_col50_tilt_a",-1008.64,32.84,-1005.98,64.84,-12,1.01],
			["span_seat_a",-988.23,43.57,-1049.42,-115.16,0,1.01],
			["span_col50_snap_tilt_a",-1033.1,36.5,-1014.31,51.56,-12,1.26],
			["span_seat_a",-1001.15,47.21,-1054.57,-128.44,0,1.26],
			["span_col50_tilt_a",-1059.5,23.82,-1062.58,20.05,-10,0.78],
			["span_seat_a",-1025.7,33.9,-1074.92,-159.95,0,0.78]]}],
	# The chapel: a rose front facing up the gorge on the bench where it turns west, the nave behind.
	["nahanni/gorge_chapel","gorge_ruin","",-967.27,-1315.42,0.0,{"y":0.0,"on":"--gorge-ruins=old","off":["--ruins=0"],"reach":1600.0,
		"items":[["gothic_rose_gable_a",-964,21.19,-1309,0,0,0.9],
			["gothic_vault_a",-969,21.02,-1316,0,0,1.4],
			["gothic_vault_b",-959,21.37,-1316,0,0,1.4],
			["gothic_vault_b",-969,20.87,-1325.5,0,0,1.4],
			["gothic_vault_a",-959,21.42,-1325.5,0,0,1.4],
			["gothic_buttress_a",-976.5,19.45,-1308,90,0,1.4],
			["gothic_buttress_a",-954,22.61,-1308,90,0,1.4],
			["gothic_lancet_wall_a",-964,20.78,-1331.5,0,0,1.1],
			["gothic_wall_a",-974.5,20.72,-1318,90,0,1],
			["gothic_wall_b",-974.5,20.63,-1327,90,0,1],
			["gothic_floor_a",-968.5,20.94,-1302,0,0,1],
			["gothic_floor_a",-959.5,21.19,-1302,0,0,1],
			["gothic_stairs_a",-983,18.46,-1312,90,0,1]]}],
	#
	# The temple-kit ruins, kind `temple_ruin` (scripts/endless/kinds/
	# temple_ruin.gd, layouts in temple_ruin_lay.gd), behind --ruins=temple.
	#
	# The viaduct across the upper valley, where it opens out of the narrows:
	# two tiers striding over the river (lower spans 45 m clear, 38 m tall at
	# the floor; upper 28 m clear, 22 m tall), the side valley's river under a
	# two-bay gap (a stump in its middle), the upper tier broken over the floor.
	["nahanni/viaduct","temple_ruin","viaduct",-16.0,2498.0,-126.87,{"seed":31,"on":"--ruins=temple","reach":3600.0,
		"from":[-360.0,2240.0],"to":[560.0,2930.0],"y1":270.0,"first":1,"last":13,
		"fallen":[2,3],"stumps":[3],"fallen_top":[14,15],
		"clear_line":[60.0,[[-310.0,2278.0],[520.0,2900.0]]]}],
	# The colonnade along the wedge's top and the round temple at its tip: a
	# street of columns 16 m clear between the rows, an arch at its start and
	# beams across, to fly down the inside of, then through the temple's ring
	# (between two columns, under its lintels) and off the cliff over the field.
	["nahanni/wedge_street","temple_ruin","street",91.5,797.5,20.3,{"seed":17,"on":"--ruins=temple",
		"line":[[135.0,915.0],[48.0,680.0]],
		"right":"ACCCCCTCCB-CACCCCCC","left":"ACCCBCCCCCCTACC-CCC","arches":[0,12],"beams":[2,8,16],
		"lintels":[[-1,1,5],[1,5,10],[-1,13,17]],"fallen":[[1,4]],
		"clear_line":[45.0,[[160.0,985.0],[48.0,680.0]]]}],
	["nahanni/wedge_tholos","temple_ruin","tholos",31.0,634.0,0.0,{"seed":23,"on":"--ruins=temple",
		"at":[31.0,634.0],"yaw":219.4,"standing":[0,1,2,4,5],"stumps":[3],
		"bays":{5:"tholos_lintel_l",0:"tholos_lintel",1:"tholos_lintel_r"},"spill":69.4,"drums":4,"clear":45.0}],
	# The aqueduct across the east valley's lower floor and out into the east
	# lake: over the river, low over the shore's rise (a collapse there), then
	# tall over the water, gaps where spans fell, its last piers alone in the
	# lake past a gap.
	["nahanni/lake_aqueduct","temple_ruin","aqueduct",2442.5,-2803.0,-55.62,{"seed":41,"on":"--ruins=temple","reach":3200.0,
		"line":[[2061.0,-2542.0],[2824.0,-3064.0]],"smooth":0,"deck":2.0,"fall":0.004,
		"collapse":[19,22],"missing":{33:1,40:-1,41:1,45:1},
		"clear_line":[45.0,[[2045.0,-2531.0],[2840.0,-3075.0]]]}],
]
