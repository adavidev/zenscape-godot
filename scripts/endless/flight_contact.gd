extends RefCounted
## The land is real (endless flight, the weighted presets: scripts/
## flight_weight.gd). What the plane's move ran into (SkyPlane `contact`:
## the ground, a tree's crown, a ruin, a face it was turned along, an
## underside, the water) or a body point in the land, a tree or a wall
## though its middle is clear (NearMiss `touching`: a wingtip), graded:
##
## - a crash: going into the surface faster than CRASH_INTO m/s at more than
##   CRASH_ANGLE radians to it (a dive into the ground, nose first into a
##   cliff or a trunk). The study puts the plane back a little behind and
##   above (studies/endless_flight.gd `crash`).
## - a scrape: anything shallower. It keeps SCRAPE_KEEP of its speed (less
##   SCRAPE_COST per m/s it went into the surface, never under SCRAPE_LEAST),
##   its path is turned off the surface and it is shoved out at KICK.x m/s
##   plus KICK.y per m/s into it (SkyPlane `scrape`). For GRACE s after one
##   another touch only crashes.
##
## In the big swell's belt (the sea's surge round the world's edge, scripts/
## endless/endless_sea.gd `surge_room`) a scrape of the water going into it
## slower than ROSE_INTO m/s (level, or climbing and caught) is a wave come
## up under it: graded as any scrape, but marked "rose", and the study keeps
## the line through it (studies/endless_flight.gd `_near_misses`).
##
## In the pirate ship's gun deck (PirateShip `deck_way_off`) no touch crashes:
## it is glanced off the wall, roof or floor it met. So too anywhere on her as
## she sinks.
##
## In a forgiving knife slot (scripts/endless/knife_glance.gd, the study's
## `glance` `zone`) a touch of a jamb's side never crashes: it is glanced off
## (`glance`), the path turned along the slot, a shove of GLANCE_KICK m/s
## toward its middle (not a scrape's KICK, which throws it into the other
## jamb); so is a wingtip's or the nose's touch there (NearMiss `touching`).
## The middle's own touch of its sill or head is graded as anywhere.
##
## A spruce is neither: the plane knocks it down (scripts/endless/
## tree_knock.gd, before the move; a tree touch that still gets here is
## handed to TreeKnock `at_hit` and comes back as "knock").
##
## The wheels' own touches are left to the hand landing: a touch of the land
## no faster along it than LAND_MOST m/s (ManualLanding `land_most`; Brake's
## 13.2 under it) is a landing as ever, and the water ridden that slowly is
## ridden as before. Nothing here acts in `off`.
##
## The surface's normal: the ground's own slope (from the study's
## `plane_ground` either side, NORMAL_STEP m apart) for a ride; a brushed
## face's way out, or the land's slope where that is steep (a cliff); down
## under an underside; up on the water. On a Peak tower, any touch: the rock's
## own way out (PeakTowers `face`), and the hit says "tower". On a burrower's spur
## in a bore, likewise: the rock's own way out (BoreSpurs `face`).

const SkyGlide = preload("res://scripts/sky_glide.gd")

const LAND_MOST := 16.0
const CRASH_ANGLE := 0.42
const CRASH_INTO := 7.0
const SCRAPE_KEEP := 0.88
const SCRAPE_COST := 0.012
const SCRAPE_LEAST := 0.6
const KICK := Vector2(2.2,0.35)
const GRACE := 0.45
const ROSE_INTO := 1.0
const GLANCE_KICK := 0.4
## The middle's touch whose normal's up part is under this is a jamb's side
## (a glance); over it, a sill's or a head's, graded as anywhere.
const GLANCE_SIDE := 0.5
const NORMAL_STEP := 0.6
## A brushed face is the land's slope where that is steeper than this (its
## normal's up part).
const CLIFF := 0.7
## How far past the plane's own reach a touch still counts as on a tower.
const FACE_ROOM := 2.0

var _grace := 0.0
## Counted for the drivers and the numbers.
var scrapes := 0
var crashes := 0
var last_hit := {}

## Ready for a fresh flight.
func reset() -> void:
	_grace = 0.0

## One frame, after the plane's step and NearMiss `measure`. `game` is the
## endless flight study. Returns {} or one of "scrape" / "crash", each
## {at, normal, what (land, water, tree, stone), into (m/s), angle (rad),
## speed (m/s before)}; or "knock" (TreeKnock `at_hit`) for a tree.
func step(delta: float, game: Node3D, touching: Dictionary) -> Dictionary:
	_grace = maxf(0.0,_grace-delta)
	var plane = game.plane
	var landing = game.hand_landing
	if not bool(landing.flying()): return {}
	var c: Dictionary = plane.contact
	var hit := {}
	if not c.is_empty(): hit = _from_contact(c,game)
	var touched := false
	if hit.is_empty() and not touching.is_empty():
		hit = {"at":touching.at,"normal":touching.normal,"what":touching.what,"velocity":plane.velocity}
		touched = true
	if hit.is_empty(): return {}
	# A tree (weighted) is knocked down, not grazed or crashed into
	# (scripts/endless/tree_knock.gd; this is a touch its own tries missed).
	if str(hit.what) == "tree" and game.get("knock") != null:
		var k: Dictionary = game.knock.at_hit(game,hit.at)
		if not k.is_empty(): return {"knock":k}
	# A spur's rock has a real normal too: none near, nothing here changes.
	var tunnels = game.get("tunnels")
	if tunnels != null and tunnels.spurs != null:
		var off_spur: Vector3 = tunnels.spurs.face(plane.position,float(game.solid_pad))
		if off_spur != Vector3.ZERO:
			hit.normal = off_spur
			hit.what = "stone"
	if tunnels != null and tunnels.plugs != null:
		var off_plug: Vector3 = tunnels.plugs.face(plane.position,float(game.solid_pad))
		if off_plug != Vector3.ZERO:
			hit.normal = off_plug
			hit.what = "stone"
	# A Peak tower's rock has a real normal (PeakTowers `face`): off the towers
	# this is ZERO and nothing here changes.
	var face := Vector3.ZERO
	if str(hit.what) == "stone" and game.get("towers") != null: face = game.towers.face(hit.at,float(game.solid_pad)+FACE_ROOM)
	if face != Vector3.ZERO: hit.normal = face
	var v: Vector3 = hit.velocity
	var n: Vector3 = hit.normal
	var speed := v.length()
	if speed < 0.1: return {}
	var into := -v.dot(n)
	var angle := asin(clampf(into/speed,-1.0,1.0))
	var out := {"at":hit.at,"normal":n,"what":hit.what,"into":into,"angle":angle,"speed":speed}
	# The pirate ship's gun deck: glanced off whatever it touched in there.
	var coast = game.get("coast")
	if coast != null:
		var off: Vector3 = coast.deck_way_off(plane.position,str(hit.what))
		if off != Vector3.ZERO: return glance(game,off,hit.at)
	# A forgiving knife slot's jamb (a side touch of its stone, not its sill
	# or head): glanced off toward its middle, never kicked across the slot.
	var slot: Dictionary = game.glance.zone if game.get("glance") != null else {}
	if not slot.is_empty() and str(hit.what) == "stone" and (touched or absf(n.y) < GLANCE_SIDE):
		var side := ((slot.inv as Transform3D)*(game.plane.position as Vector3)).x
		return glance(game,-(slot.across as Vector3) if side > 0.0 else (slot.across as Vector3),hit.at)
	if face != Vector3.ZERO: out["tower"] = true
	last_hit = out
	if landing.bush:
		# The wheels handle ride contacts, including the first few
		# frames while springing clear. Deflect off obstacles and water.
		if str(hit.what) == "land" and n.y > 0.6: return {}
		if _grace > 0.0 or into <= 0.0: return {}
		_grace = GRACE
		var incidence := clampf(into/speed,0.0,1.0)
		landing.jump_y = NAN
		plane.scrape(n,1.0-0.35*incidence,minf(10.0,2.0+into*0.4),0.55*incidence)
		return {}
	if into > CRASH_INTO and angle > CRASH_ANGLE:
		crashes += 1
		return {"crash":out}
	if _grace > 0.0: return {}
	var keep := clampf(SCRAPE_KEEP-SCRAPE_COST*maxf(into,0.0),SCRAPE_LEAST,1.0)
	plane.scrape(n,keep,KICK.x+KICK.y*maxf(into,0.0))
	_grace = GRACE
	scrapes += 1
	out["keep"] = keep
	if str(hit.what) == "water" and into < ROSE_INTO and _in_swell(game,plane.position): out["rose"] = true
	return {"scrape":out}

## Over the big swell's belt at `p`.
func _in_swell(game: Node3D, p: Vector3) -> bool:
	var look = game.get("look")
	return look != null and look.water != null and float(look.water.surge_room(p.x,p.z)) > 0.0

## A forgiving knife slot's jamb glanced off (KnifeGlance), `normal` across
## toward the slot's middle, at `at`: a scrape (its speed kept as a scrape's
## for how fast it went into the jamb), the path turned along the slot (none
## of it left going into the jamb) and a small shove toward the middle; in
## the GRACE after a scrape, only the path turned. Returns {} or {"scrape"}.
func glance(game: Node3D, normal: Vector3, at: Vector3) -> Dictionary:
	var plane = game.plane
	var v: Vector3 = plane.velocity
	var speed := v.length()
	var into := maxf(-v.dot(normal),0.0)
	if _grace > 0.0:
		plane.scrape(normal,1.0,0.0,0.0)
		return {}
	var keep := clampf(SCRAPE_KEEP-SCRAPE_COST*into,SCRAPE_LEAST,1.0)
	plane.scrape(normal,keep,GLANCE_KICK,0.0)
	_grace = GRACE
	if game.hand_landing.bush: return {}
	scrapes += 1
	return {"scrape":{"at":at,"normal":normal,"what":"stone","into":into,"angle":asin(clampf(into/maxf(speed,0.1),-1.0,1.0)),"speed":speed,"keep":keep,"glance":true}}

## The contact the plane's move made, as a hit, or {} where it is the
## landing's (a slow touch of the land, slow on the water).
func _from_contact(c: Dictionary, game: Node3D) -> Dictionary:
	var plane = game.plane
	var v: Vector3 = c.velocity
	var flat := Vector2(v.x,v.z).length()
	var p: Vector3 = plane.position
	var kind := str(c.kind)
	match kind:
		"water":
			if flat <= LAND_MOST: return {}
			return {"at":p+Vector3.DOWN*SkyGlide.SKIM,"normal":Vector3.UP,"what":"water","velocity":v}
		"under":
			return {"at":p,"normal":Vector3.DOWN,"what":"stone","velocity":v}
		"brush":
			var n: Vector3 = c.get("normal",Vector3.ZERO)
			var slope := _slope(game,p)
			if slope.y < CLIFF or n == Vector3.ZERO: n = slope
			# What it was turned off: just inside the face it was put back out of.
			var at := p-n*0.8
			return {"at":at,"normal":n,"what":_what(game,at),"velocity":v}
	# A ride onto what is under it: the land's own touch if slow enough.
	var what := _what(game,p)
	if what == "land" and flat <= LAND_MOST and not is_nan(float(game.floor_at(Vector2(p.x,p.z)))): return {}
	return {"at":p+Vector3.DOWN*SkyGlide.SKIM,"normal":_slope(game,p),"what":what,"velocity":v}

## The normal of the top under `p` (the study's `plane_ground`), from its
## heights NORMAL_STEP m either side.
func _slope(game: Node3D, p: Vector3) -> Vector3:
	var e := NORMAL_STEP
	var dx := _top(game,p+Vector3(e,0,0))-_top(game,p-Vector3(e,0,0))
	var dz := _top(game,p+Vector3(0,0,e))-_top(game,p-Vector3(0,0,e))
	if is_nan(dx) or is_nan(dz) or is_inf(dx) or is_inf(dz): return Vector3.UP
	return Vector3(-dx/(2.0*e),1.0,-dz/(2.0*e)).normalized()

func _top(game: Node3D, p: Vector3) -> float:
	var under: Variant = game.plane_ground(p)
	if under is Vector2: return (under as Vector2).x
	if under == null: return NAN
	return float(under)

## What stands at `p`: a tree, stone (an arch, a rock shape, a hall, a
## bore's rock) or the land.
func _what(game: Node3D, p: Vector3) -> String:
	var h: float = game.field.height(p.x,p.z)
	var under: Variant = game.plane_ground(p)
	var top := float((under as Vector2).x) if under is Vector2 else (float(under) if under != null else h)
	if game.trees != null and float(game.trees.top_at(p)) > h+0.5 and absf(float(game.trees.top_at(p))-top) < 1.0: return "tree"
	if top > h+0.5 or bool(game.arches.inside(p)) or bool(game.halls.inside(p)): return "stone"
	if game.get("rocks") != null and bool(game.rocks.inside(p)): return "stone"
	return "land"
