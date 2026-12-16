extends RefCounted
class_name LifeCondition

const SPRINT_MIN := 0.16
const RECOVER_RUN := 0.32
const SPRINT_RATE := 0.105
const REST_RATE := 0.14
const LIGHT_COST := 0.012
const HEAVY_COST := 0.045

var stamina := 1.0
var fatigue := 0.0
var tension := 0.0
var confidence := 0.50
var noise := 0.0
var familiarity := 0.35
var skill := 0.0
var focus := false
var seated_rest := false
var _running := 0.0
var _strain := 0.0
var _protection := 0.0
var _winded := false

func tick(delta: float, moving: bool, sprinting: bool) -> void:
	var rest_quality := 0.0
	if seated_rest and not moving:
		rest_quality = clampf((0.45 + familiarity * 0.55) * (1.0 - noise), 0.0, 1.0)
	_protection = maxf(0.0, _protection - delta)
	_strain = maxf(0.0, _strain - delta * 0.80)
	confidence = maxf(0.0, confidence - delta * (0.09 - skill * 0.02))
	if sprinting:
		_running += delta
		var cost := SPRINT_RATE + minf(_running, 8.0) * 0.012
		stamina = maxf(0.0, stamina - cost * delta)
		fatigue = minf(1.0, fatigue + cost * delta * 0.78)
		if stamina < SPRINT_MIN:
			_winded = true
	else:
		_running = 0.0
		var recovery := (0.65 if moving else 1.0) * (1.20 if _protection > 0.0 else 1.0)
		recovery *= 1.0 + rest_quality * 1.15
		stamina = minf(1.0, stamina + REST_RATE * delta * recovery)
		fatigue = maxf(0.0, fatigue - delta * 0.085 * recovery)
		if stamina >= RECOVER_RUN:
			_winded = false

	var uncertainty := (1.0 - familiarity) * (1.0 - confidence) * (0.37 + noise * 0.63)
	var desired := uncertainty * (1.0 if moving else 0.58)
	if _protection > 0.0:
		desired *= 0.23
	if focus:
		desired *= 0.78
	desired *= 1.0 - rest_quality * 0.65
	var tension_rate := 0.105 if desired > tension else 0.23 * (1.0 + rest_quality * 0.7)
	tension = move_toward(tension, clampf(desired, 0.0, 0.94), delta * tension_rate)

func tap(heavy: bool) -> void:
	_strain = minf(7.0, _strain + (1.55 if heavy else 0.75))
	var cost := HEAVY_COST if heavy else LIGHT_COST
	stamina = maxf(0.0, stamina - cost)
	fatigue = minf(1.0, fatigue + cost * maxf(0.0, (_strain - 2.5) / 3.5))

func confirm(strength: float, safe: bool = false) -> void:
	confidence = maxf(confidence, clampf(strength + skill * 0.07, 0.0, 1.0))
	if safe:
		_protection = 4.0

func surprise(amount: float = 0.13) -> void:
	tension = clampf(tension + amount, 0.0, 0.94)

func can_sprint() -> bool:
	return not _winded and stamina >= SPRINT_MIN

func movement_scale() -> float:
	return 1.0 - fatigue * 0.13

func reliability() -> float:
	return clampf(1.0 - tension * 0.17 - fatigue * 0.12 + skill * 0.06, 0.65, 1.0)
