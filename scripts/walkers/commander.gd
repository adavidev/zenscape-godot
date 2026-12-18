extends RefCounted
## An AI commander for one side of the army (walkers.gd), for battles the
## player watches. Every few seconds it looks at both sides and:
##   - leaves the sappers to dig (walkers.gd's free sappers do) and keeps a
##     reserve of riflemen free, so they man the side's trench line;
##   - pulls a badly hurt walker back home, where it is patched up;
##   - while digging in (DIG_IN s, or until it is clearly stronger) holds;
##     then sends the healthy walkers with the rest of the riflemen walking in
##     behind them, attack-moving on the nearest enemy (else the enemy camp);
##   - falls back to dig in again when the assault has gone badly.

const DIG_IN := 45.0
const RESERVE := 4          # riflemen kept back for the trenches
const HURT := 35.0          # a walker under this goes home
const MENDED := 85.0
const MEND_RATE := 3.0      # hp a second at home
const ORDERS_EVERY := 12.0  # s between fresh assault orders

var army: Node3D
var side := 0
var phase := "dig in"
var t := 0.0
var _tick := 0.0
var _orders_t := 0.0
var waves := 0

func _init(a: Node3D, s: int) -> void:
	army = a
	side = s

func strength(of: int) -> float:
	var n := 0.0
	for u: Dictionary in army.units:
		if u.dead or int(u.side) != of: continue
		if u.kind == "walker": n += 8.0 * float(u.hp) / 100.0
		elif u.kind == "rifle": n += 1.0
	return n

func step(delta: float) -> void:
	t += delta
	_orders_t -= delta
	var home: Vector3 = army.homes[side]
	# Mending at home goes on every frame.
	for u: Dictionary in army.units:
		if u.dead or int(u.side) != side or u.kind != "walker" or not u.get("mending", false): continue
		if (u.pos as Vector3).distance_to(home) < 40.0:
			u.hp = minf(float(u.hp) + MEND_RATE * delta, 100.0)
			if float(u.hp) >= MENDED: u.mending = false
	_tick -= delta
	if _tick > 0.0: return
	_tick = 2.0
	var mine := strength(side)
	var theirs := strength(1 - side)
	for u: Dictionary in army.units:
		if u.dead or int(u.side) != side or u.kind != "walker": continue
		if float(u.hp) < HURT and not u.get("mending", false):
			u.mending = true
			army.order_move(home, false, [u])
	if phase == "dig in":
		if (t > DIG_IN and mine >= theirs * 0.8) or mine > theirs * 1.5:
			phase = "assault"
			waves += 1
			_orders_t = 0.0
			army.say_battle("%s attack (wave %d)" % [name(), waves], _front_of(1 - side))
	elif phase == "assault":
		if mine < theirs * 0.55:
			phase = "dig in"
			t = DIG_IN * 0.4
			# Back to the lines: the riflemen free to man them, walkers home.
			var back: Array = []
			for u: Dictionary in army.units:
				if u.dead or int(u.side) != side: continue
				if u.kind == "rifle":
					u.free = true
					u.mode = "idle"
					u.path = PackedVector3Array()
				elif u.kind == "walker" and not u.get("mending", false): back.append(u)
			army.order_move(home, false, back)
			army.say_battle("%s falls back" % name(), home)
			return
		if _orders_t > 0.0: return
		_orders_t = ORDERS_EVERY
		var goal := _objective()
		var group: Array = []
		var rifles: Array = []
		for u: Dictionary in army.units:
			if u.dead or int(u.side) != side: continue
			if u.kind == "walker" and not u.get("mending", false): group.append(u)
			elif u.kind == "rifle": rifles.append(u)
		rifles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
		for i in rifles.size():
			if i < RESERVE:
				if not rifles[i].free and rifles[i].mode == "idle": rifles[i].free = true
				continue
			group.append(rifles[i])
		# Those already fighting their way in keep going; the idle get the new goal.
		var send := group.filter(func(u: Dictionary) -> bool: return u.mode == "idle" or u.mode == "post" or u.mode == "move" or (u.goal as Vector3).distance_to(goal) > 80.0)
		if not send.is_empty(): army.order_move(goal, true, send)

func name() -> String:
	if army.war: return String(army.names[side])
	return "Navy" if side == 0 else "Rival"

## Where to push: the enemy nearest our home, else the enemy's camp.
func _objective() -> Vector3:
	var home: Vector3 = army.homes[side]
	var best := Vector3.ZERO
	var bd := INF
	for u: Dictionary in army.units:
		if u.dead or int(u.side) == side: continue
		var d := (u.pos as Vector3).distance_to(home)
		if d < bd:
			bd = d
			best = u.pos
	return best if bd < INF else army.homes[1 - side]

func _front_of(s: int) -> Vector3:
	return army.homes[s]
