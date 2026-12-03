class_name RTPrismaticaPostUltGuard
extends RefCounted

## Prismatica (02/12): durante a Coroa Espectral (ULT, 10 s) ela ja nao toma
## dano; ao fim da coroa (natural ou cancelada) ficava exposta no meio da
## horda que a coroa juntou. Agora ganha 2,5 s de invulnerabilidade, com um
## halo prismatico que encolhe e some junto com a protecao.
##
## Guarda so o instante de inicio (relogio time_alive): nova run zera o
## relogio, entao um inicio "no futuro" nunca conta como ativo e nao precisa
## de reset. Multiplayer: o dano no jogador remoto e aplicado pelo proprio
## cliente (`_damage_player`), que consulta esta guarda localmente.

const DURATION := 2.5
const FADE := 0.6

var started_at := -INF


func start(now: float) -> void:
	started_at = now


func clear() -> void:
	started_at = -INF


func remaining(now: float) -> float:
	var elapsed: float = now - started_at
	if elapsed < 0.0 or elapsed >= DURATION:
		return 0.0
	return DURATION - elapsed


func active(now: float) -> bool:
	return remaining(now) > 0.0


## Halo em volta da Prismatica (coordenadas de tela, centro do jogador).
static func draw(game: Node2D, center: Vector2) -> void:
	if game.manifestation_key != "prismatica":
		return
	var guard: RTPrismaticaPostUltGuard = game.prismatica_post_ult_guard
	var left: float = guard.remaining(float(game.time_alive))
	if left <= 0.0:
		return
	var clock: float = float(game.time_alive)
	var fade: float = clampf(left / FADE, 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(clock * 11.0)
	var body: Vector2 = center + Vector2(0.0, -6.0)
	var radius: float = 44.0 + pulse * 4.0
	# Banho de luz: discos concentricos bem transparentes.
	for i in range(3):
		var r: float = radius * (1.0 - float(i) * 0.22)
		game.draw_circle(body, r, Color(0.62, 1.0, 0.98, (0.06 + 0.03 * float(i)) * fade))
	# Anel principal em faixas de cor girando (prisma).
	var segments := 12
	for s in range(segments):
		var a0: float = clock * 2.4 + TAU * float(s) / float(segments)
		var hue: float = fposmod(float(s) / float(segments) + clock * 0.35, 1.0)
		var c: Color = Color.from_hsv(hue, 0.55, 1.0, (0.62 + 0.3 * pulse) * fade)
		game.draw_arc(body, radius, a0, a0 + TAU / float(segments) * 0.78, 6, c, 3.2, true)
	game.draw_arc(body, radius + 6.0, -clock * 1.7, -clock * 1.7 + TAU * 0.68, 28, Color(1.0, 1.0, 1.0, 0.42 * fade), 1.4, true)
	# Estilhacos orbitando.
	for k in range(6):
		var ang: float = clock * 3.1 + TAU * float(k) / 6.0
		var p: Vector2 = body + Vector2.from_angle(ang) * (radius + 2.0)
		var dir: Vector2 = Vector2.from_angle(ang + PI * 0.5)
		var side: Vector2 = dir.orthogonal() * 2.4
		var hue2: float = fposmod(float(k) / 6.0 + clock * 0.2, 1.0)
		game.draw_colored_polygon(PackedVector2Array([p + dir * 7.0, p + side, p - dir * 4.0, p - side]), Color.from_hsv(hue2, 0.4, 1.0, 0.85 * fade))
