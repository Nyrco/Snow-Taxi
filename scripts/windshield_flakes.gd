extends RefCounted
## Flocons isolés qui se posent sur le pare-brise et essuie-glaces modernes (montage en tandem).
## Les flocons sont dessinés par snow_cover.gdshader : chaque case de la vitre reçoit un flocon
## à une « heure neige » (clock) donnée, qui avance vite en roulant et lentement à l'arrêt.
## Le flocon fond ensuite petit à petit. Chaque balai note, pour chaque angle qu'il parcourt,
## l'heure neige de son dernier passage (wipe_tex) : les flocons posés avant disparaissent d'un coup.

## Géométrie dans le plan du pare-brise (mètres, x vers la droite, y vers le haut, origine au centre
## de la vitre de 1,66 x 0,8 m). Les balais (r_in..r_out) ne partent pas du pivot : zone balayée en arc.
const WIPERS := [
	{"pivot": Vector2(-0.5, -0.3), "r_in": 0.13, "r_out": 0.74, "a0": 0.1, "a1": 1.95},   # conducteur
	{"pivot": Vector2(0.17, -0.3), "r_in": 0.11, "r_out": 0.66, "a0": 0.03, "a1": 1.95},  # passager
]
const BINS := 64
const SWEEP_SPEED := 3.0     # rad de phase par seconde : un aller-retour en ~2,1 s

var clock := 0.0             # heure neige
var density := 0.2           # part des cases qui reçoivent un flocon
var melt := 0.0              # 0..1 : le chauffage fait fondre plus vite
var sweep := 0.0             # 0 = balais au repos, 1 = en haut de course
var reach := 1.0             # course déjà parcourue depuis la mise en marche : la couche de neige
                             # n'est dégagée que là où le balai est déjà passé
var _was_on := false
var _phase := 0.0
var _image: Image
var texture: ImageTexture

func _init() -> void:
	_image = Image.create(BINS, WIPERS.size(), false, Image.FORMAT_RF)
	_image.fill(Color(-1.0, 0, 0))
	texture = ImageTexture.create_from_image(_image)

## Angle courant (rad) du balai i dans le plan de la vitre.
func angle(i: int) -> float:
	var w: Dictionary = WIPERS[i]
	return lerpf(w.a0, w.a1, sweep)

func update(delta: float, speed: float, wipers_on: bool, engine_on: bool, heater := 0, snowing := true) -> void:
	var v := absf(speed)
	if snowing:
		clock += delta * (0.12 + v / 12.0)
	var target := (0.16 + 0.5 * clampf(v / 15.0, 0.0, 1.0)) if snowing else 0.0
	density = move_toward(density, target, delta * 0.08)
	melt = move_toward(melt, heater / 3.0 if engine_on else 0.0, delta * 0.2)
	var prev := sweep
	var on := wipers_on and engine_on
	if on and not _was_on:
		reach = sweep
	_was_on = on
	if on:
		_phase += delta * SWEEP_SPEED
		sweep = 0.5 - 0.5 * cos(_phase)
	else:
		_phase = 0.0
		sweep = move_toward(sweep, 0.0, delta * 1.2)
	reach = maxf(reach, sweep)
	if sweep != prev:
		_mark(prev, sweep)

## Les angles parcourus entre prev et now viennent d'être balayés.
func _mark(prev: float, now: float) -> void:
	var lo := int(floor(minf(prev, now) * (BINS - 1)))
	var hi := int(ceil(maxf(prev, now) * (BINS - 1)))
	for b in range(clampi(lo, 0, BINS - 1), clampi(hi, 0, BINS - 1) + 1):
		for i in WIPERS.size():
			_image.set_pixel(b, i, Color(clock, 0, 0))
	texture.update(_image)

## Heure neige du dernier passage du balai i à la fraction de course t (pour les tests).
func wiped_at(i: int, t: float) -> float:
	return _image.get_pixel(int(round(clampf(t, 0.0, 1.0) * (BINS - 1))), i).r

func apply(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("flake_clock", clock)
	mat.set_shader_parameter("flake_density", density)
	mat.set_shader_parameter("flake_melt", melt)
	mat.set_shader_parameter("wipe_reach", reach)

## Paramètres fixes (géométrie des balais) : une fois à la création.
func setup(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("use_flakes", true)
	mat.set_shader_parameter("wipe_tex", texture)
	for i in WIPERS.size():
		var w: Dictionary = WIPERS[i]
		var tag := "a" if i == 0 else "b"
		mat.set_shader_parameter("pivot_" + tag, w.pivot)
		mat.set_shader_parameter("blade_" + tag, Vector4(w.r_in, w.r_out, w.a0, w.a1))
