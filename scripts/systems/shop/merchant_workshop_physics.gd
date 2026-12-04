class_name RTMerchantWorkshopPhysics
extends RefCounted

## Fisica leve da oficina do Mercador (so dentro da dimensao).
##
## - Todos os objetos do chao sao pesadissimos e solidos: moveis grandes
##   (maquinas da parede, estantes, cofre, poltrona, balcao, teleportador) e as
##   miudezas (caixas, barril, livros, cabos, bobina, planta, luminaria, placa,
##   sucata, carrinho, balanca e o bichinho). A Geovana desliza pela borda
##   deles; nem ela nem os disparos os tiram do lugar.
## - O Mercador e um corpo solido que cambaleia quando leva um esbarrao.
##
## Tudo e local (colisao do jogador local): nao vai para a rede.

const PLAYER_RADIUS := 22.0
const MERCHANT_RADIUS := 34.0
## Mercador: o corpo dele fica um pouco acima do pe (sprite em pe).
const MERCHANT_BODY_OFFSET := Vector2(0.0, -16.0)
const MERCHANT_WOBBLE_DAMP := 7.0
const MERCHANT_COMPLAIN_COOLDOWN := 6.0

## Miudezas: raio de colisao proprio (o pe delas e menor que a altura sugere).
const SMALL_PROP_RADIUS: Dictionary = {
	"crates": 30.0,
	"crate_fallen": 28.0,
	"barrel": 26.0,
	"books": 18.0,
	"toolbox": 18.0,
	"cables": 18.0,
	"coil": 22.0,
	"plant": 18.0,
	"lamp_floor": 16.0,
	"sign": 20.0,
	"scrap": 24.0,
	"wheelbarrow": 28.0,
	"scales": 20.0,
	"pet": 16.0,
}
## Pecas que nao saem do lugar mas bloqueiam (raio relativo a altura).
const STATIC_RADIUS_SCALE := 0.36
## A luminaria pendurada nao tem pe no chao: nao colide.
const GHOSTS: Array[String] = ["lamp_hanging"]

var bodies: Array[Dictionary] = []
var world_size := Vector2(1500.0, 1050.0)
var merchant_pos := Vector2.ZERO
var merchant_lean := 0.0
var merchant_lean_vel := 0.0
var _complain_cd := 0.0
var _complain_requested := false


## Monta os corpos a partir do cenario fixo (chamado ao entrar na oficina).
func setup(props: Array, extra_statics: Array, world: Vector2, merchant: Vector2) -> void:
	bodies.clear()
	world_size = world
	merchant_pos = merchant
	merchant_lean = 0.0
	merchant_lean_vel = 0.0
	_complain_cd = 0.0
	_complain_requested = false
	for entry in props:
		var name := String(entry[0])
		var height := float(entry[2])
		var radius: float = float(SMALL_PROP_RADIUS.get(name, height * STATIC_RADIUS_SCALE))
		bodies.append({
			"name": name,
			"pos": Vector2(entry[1]),
			"home": Vector2(entry[1]),
			"radius": radius,
			"ghost": GHOSTS.has(name),
			"height": height,
			"flip": bool(entry[3]),
			"tilt": float(entry[4]),
			"shade": float(entry[5]),
		})
	for extra in extra_statics:
		bodies.append({
			"name": String(extra[0]), "pos": Vector2(extra[1]), "home": Vector2(extra[1]),
			"radius": float(extra[2]), "ghost": false, "hidden": true,
			"height": 0.0, "flip": false, "tilt": 0.0, "shade": 1.0,
		})


func is_ready() -> bool:
	return not bodies.is_empty()


## Corpo visivel por nome+posicao inicial (a apresentacao desenha daqui).
func drawable_bodies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for body in bodies:
		if not bool(body.get("hidden", false)):
			out.append(body)
	return out


## Empurra o jogador para fora dos solidos (todos: nada sai do lugar).
func push_player(pos: Vector2, previous: Vector2) -> Vector2:
	var moved: Vector2 = pos - previous
	var out := pos
	for body in bodies:
		if bool(body["ghost"]):
			continue
		var center: Vector2 = body["pos"]
		var min_dist: float = float(body["radius"]) + PLAYER_RADIUS
		var delta: Vector2 = out - center
		var dist: float = delta.length()
		if dist >= min_dist:
			continue
		var normal: Vector2 = delta / dist if dist > 0.01 else Vector2.UP
		out = center + normal * min_dist
	# Mercador: solido e cambaleia com o esbarrao.
	var m_center: Vector2 = merchant_pos + MERCHANT_BODY_OFFSET
	var m_delta: Vector2 = out - m_center
	var m_dist: float = m_delta.length()
	var m_min: float = MERCHANT_RADIUS + PLAYER_RADIUS
	if m_dist < m_min:
		var m_normal: Vector2 = m_delta / m_dist if m_dist > 0.01 else Vector2.DOWN
		out = m_center + m_normal * m_min
		bump_merchant(-m_normal, clampf(moved.length() * 60.0, 80.0, 360.0))
	return out


## Esbarrao no Mercador: ele inclina para o lado do empurrao.
func bump_merchant(direction: Vector2, strength: float) -> void:
	merchant_lean_vel += signf(direction.x if absf(direction.x) > 0.05 else 1.0) * strength * 0.012
	if _complain_cd <= 0.0 and strength >= 120.0:
		_complain_requested = true
		_complain_cd = MERCHANT_COMPLAIN_COOLDOWN


## Retorna true uma vez quando ele merece reclamar do esbarrao.
func consume_complaint() -> bool:
	var asked := _complain_requested
	_complain_requested = false
	return asked


func update(delta: float) -> void:
	if delta <= 0.0 or bodies.is_empty():
		return
	_complain_cd = maxf(0.0, _complain_cd - delta)
	# O Mercador volta a ficar de pe.
	merchant_lean_vel += -merchant_lean * 40.0 * delta
	merchant_lean_vel *= exp(-MERCHANT_WOBBLE_DAMP * delta)
	merchant_lean = clampf(merchant_lean + merchant_lean_vel * delta, -0.35, 0.35)
