class_name RTMerchantWorkshopServicesPresentation
extends RefCounted

## Desenho dos servicos da oficina (03/12): barril de orbes, balanca de
## atributos, cofre de emprestimo e a cena do calote.
##
## A cena do calote usa os quadros merchant_punch_N / merchant_grab_N do
## Codex (pedido em .agents/codex_requests/merchant_loan_collection.md). Sem
## eles, o Mercador estatico avanca, gira no soco e uma estrela marca o golpe.

const BRASS := Color(0.85, 0.70, 0.34)
const GLOW := Color(0.52, 0.92, 1.0)
const INK := Color(0.04, 0.05, 0.09)
const PUNCH_FPS := 10.0
const GRAB_FPS := 7.0
const WALK_FPS := 10.0


# ================================================================ mundo
static func draw_world(game: Node2D, camera: Vector2) -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	var t: float = float(game.time_alive)
	var talking: bool = game._dialogue().busy()
	if not talking and not dim.loan.busy():
		_prompt(game, camera, RTMerchantVitalityBarrel.POS, "ORBE DE VIDA · %s" % String(game._format_points(dim.vitality.price())), Color(0.45, 1.0, 0.6), t)
		_prompt(game, camera, RTMerchantStatsBoard.POS, "ATRIBUTOS", Color(1.0, 0.86, 0.36), t)
		var safe_label := "COFRE"
		if dim.loan.has_debt():
			safe_label = "COFRE · DEVE %s" % String(game._format_points(dim.loan.due))
		_prompt(game, camera, RTMerchantLoan.SAFE_POS, safe_label, Color(1.0, 0.42, 0.38) if dim.loan.has_debt() else BRASS, t)
	for orb in dim.vitality.flying:
		var at: Vector2 = dim.vitality.orb_position(orb) - camera
		game.draw_circle(at, 22.0, Color(0.35, 1.0, 0.55, 0.22))
		game.draw_circle(at, 12.0, Color(0.55, 1.0, 0.7, 0.9))
		game.draw_circle(at + Vector2(-3.0, -3.0), 4.0, Color(1.0, 1.0, 1.0, 0.9))
	RTMerchantRareChestPresentation.draw_world(game, camera, talking or dim.loan.busy())
	_draw_beat_fx(game, camera, dim.loan, t)


## Etiqueta flutuante sobre o objeto quando ela esta por perto.
static func _prompt(game: Node2D, camera: Vector2, foot: Vector2, label: String, color: Color, t: float) -> void:
	var dist: float = Vector2(game.player_pos).distance_to(foot)
	if dist > 300.0:
		return
	var alpha: float = clampf((300.0 - dist) / 120.0, 0.0, 1.0)
	var at: Vector2 = foot - camera + Vector2(0.0, -150.0 + sin(t * 2.6) * 4.0)
	var width: float = clampf(float(label.length()) * 9.0 + 28.0, 110.0, 320.0)
	var rect := Rect2(at - Vector2(width * 0.5, 17.0), Vector2(width, 34.0))
	game.draw_rect(rect, Color(INK, 0.86 * alpha), true)
	game.draw_rect(rect, Color(color, 0.9 * alpha), false, 2.0)
	game._draw_centered(label, at + Vector2(0.0, 6.0), 15, Color(color, alpha))
	game.draw_arc(foot - camera, 46.0 + sin(t * 3.0) * 3.0, 0.0, TAU, 32, Color(color, 0.35 * alpha), 2.0, true)


static func _draw_beat_fx(game: Node2D, camera: Vector2, loan: RTMerchantLoan, t: float) -> void:
	var stage := loan.beat_stage()
	if stage == "":
		return
	var player: Vector2 = Vector2(game.player_pos) - camera
	if stage == "punch":
		for hit_time in RTMerchantLoan.BEAT_HITS:
			var k: float = (loan.beat_time - hit_time) / 0.22
			if k < 0.0 or k > 1.0:
				continue
			var center: Vector2 = player + Vector2(-8.0, -54.0)
			var radius: float = 18.0 + 34.0 * k
			var pts := PackedVector2Array()
			for i in range(16):
				var a: float = float(i) * TAU / 16.0
				pts.append(center + Vector2.from_angle(a) * (radius if i % 2 == 0 else radius * 0.45))
			game.draw_colored_polygon(pts, Color(1.0, 0.9, 0.4, 0.9 * (1.0 - k)))
	if stage == "grab" and not loan.seized.is_empty():
		var k: float = clampf((loan.beat_time - RTMerchantLoan.BEAT_GRAB) / (RTMerchantLoan.BEAT_RETURN - RTMerchantLoan.BEAT_GRAB), 0.0, 1.0)
		# Sacola na mao da frente dele (merchant_grab_3..5).
		var sack: Vector2 = RTMerchantDimension.MERCHANT_POS + beat_offset(loan) - camera + Vector2(24.0, -55.0)
		for i in range(loan.seized.size()):
			var item: Dictionary = loan.seized[i]
			var local_k: float = clampf(k * 1.3 - float(i) * 0.3, 0.0, 1.0)
			var at: Vector2 = (player + Vector2(0.0, -60.0)).lerp(sack, ease(local_k, 0.7)) + Vector2(0.0, -sin(local_k * PI) * 70.0)
			var tex: Texture2D = game._card_texture(Dictionary(item.get("card", {})))
			var size: float = 54.0 * (1.0 - local_k * 0.4)
			if tex != null:
				game.draw_texture_rect(tex, Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), false)
			else:
				game.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), Color(BRASS, 0.9), true)


## Tem quadros de andar (merchant_walk_N)? Sem eles, ele vai aos pulinhos.
static func has_walk() -> bool:
	return not RTMerchantDimensionPresentation.seq("merchant_walk").is_empty()


## Deslocamento do Mercador no chao (anda com quadros, pula sem eles).
static func beat_offset(loan: RTMerchantLoan) -> Vector2:
	return loan.merchant_offset(RTMerchantDimension.MERCHANT_POS, not has_walk())


## Corpo no pulo: {lift, sx, sy}. Agacha antes de sair, estica no ar e
## achata ao pousar; sx negativo = olhando para a esquerda.
static func beat_pose(loan: RTMerchantLoan) -> Dictionary:
	var flip: float = -1.0 if loan.facing_left() else 1.0
	var phase: float = loan.hop_phase()
	if phase < 0.0 or has_walk():
		return {"lift": 0.0, "sx": flip, "sy": 1.0}
	var lift: float = sin(phase * PI) * RTMerchantLoan.HOP_HEIGHT
	var squash: float = 0.0
	if phase < 0.14:
		squash = 1.0 - phase / 0.14
	elif phase > 0.86:
		squash = (phase - 0.86) / 0.14
	var stretch: float = sin(phase * PI) * 0.06
	return {"lift": lift, "sx": flip * (1.0 + squash * 0.1 - stretch * 0.5), "sy": 1.0 - squash * 0.12 + stretch}


## Sombra no chao enquanto ele pula (o corpo sobe, a sombra fica).
static func draw_beat_shadow(game: Node2D, foot: Vector2, loan: RTMerchantLoan) -> void:
	if loan.beat_stage() == "":
		return
	var lift: float = float(beat_pose(loan)["lift"])
	var k: float = 1.0 - clampf(lift / (RTMerchantLoan.HOP_HEIGHT * 1.6), 0.0, 0.6)
	var size := Vector2(78.0, 20.0) * k
	game.draw_texture_rect(RTWorldLighting.light_texture(), Rect2(foot - size * 0.5, size), false, Color(0.0, 0.0, 0.0, 0.42 * k))


## Quadro do Mercador na cena do calote (null = sem arte, usa o fallback).
static func beat_frame(loan: RTMerchantLoan) -> Texture2D:
	match loan.beat_stage():
		"approach", "return":
			if has_walk():
				return RTMerchantDimensionPresentation.seq_frame("merchant_walk", WALK_FPS, maxf(0.0, loan.beat_time))
			# Sem andar: pula parado numa pose em pe (guarda na ida, sacola
			# fechada na volta), nunca no loop de trabalho agachado.
			var pose: Array = RTMerchantDimensionPresentation.seq("merchant_punch" if loan.beat_stage() == "approach" else "merchant_grab")
			if pose.is_empty():
				return null
			return pose[0] if loan.beat_stage() == "approach" else pose[pose.size() - 1]
		"punch":
			return RTMerchantDimensionPresentation.seq_frame("merchant_punch", PUNCH_FPS, maxf(0.0, loan.beat_time - RTMerchantLoan.BEAT_APPROACH))
		"grab":
			# A penhora toca uma vez e fica na sacola fechada (sem repetir).
			var frames: Array = RTMerchantDimensionPresentation.seq("merchant_grab")
			if frames.is_empty():
				return null
			return frames[mini(frames.size() - 1, int(floor(maxf(0.0, loan.beat_time - RTMerchantLoan.BEAT_GRAB) * GRAB_FPS)))]
	return null


## Fallback sem quadros: ele se inclina no soco e balanca ao puxar os itens.
static func beat_lean(loan: RTMerchantLoan) -> float:
	if not RTMerchantDimensionPresentation.seq("merchant_punch").is_empty():
		return 0.0
	match loan.beat_stage():
		"approach":
			return 0.12
		"punch":
			for hit_time in RTMerchantLoan.BEAT_HITS:
				var k: float = (loan.beat_time - hit_time + 0.12) / 0.3
				if k >= 0.0 and k <= 1.0:
					return 0.42 * sin(k * PI)
			return 0.08
		"grab":
			return -0.1 + sin(loan.beat_time * 14.0) * 0.06
	return 0.0


# ================================================================ tabela
static func draw_stats_board(game: Node2D, viewport: Vector2) -> void:
	var board: RTMerchantStatsBoard = game._merchant_dimension().stats_board
	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0.0, 0.0, 0.02, 0.62), true)
	var size := Vector2(minf(viewport.x - 32.0, 1040.0), minf(viewport.y - 32.0, 600.0))
	var panel := Rect2((viewport - size) * 0.5, size)
	var compact: bool = size.y < 520.0
	game.draw_rect(panel, Color(0.07, 0.06, 0.11, 0.97), true)
	game.draw_rect(panel, Color(BRASS, 0.95), false, 3.0)
	game.draw_rect(panel.grow(-6.0), Color(BRASS, 0.3), false, 1.0)
	var header_h: float = 46.0 if compact else 60.0
	var footer_h: float = 40.0 if compact else 50.0
	game._draw_centered("BALANÇA DO BÚSSOLA · SEUS ATRIBUTOS", Vector2(panel.get_center().x, panel.position.y + header_h * 0.62), 20 if compact else 24, Color(1.0, 0.9, 0.62))
	var rows: Array = board.rows()
	var columns: int = 2
	var per_col: int = int(ceil(float(rows.size()) / float(columns)))
	var grid := Rect2(panel.position + Vector2(18.0, header_h), Vector2(panel.size.x - 36.0, panel.size.y - header_h - footer_h))
	var col_w: float = (grid.size.x - 16.0) / float(columns)
	var row_h: float = grid.size.y / float(per_col)
	var label_size: int = 15 if compact else 18
	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var col: int = i / per_col
		var line: int = i % per_col
		var cell := Rect2(grid.position + Vector2(float(col) * (col_w + 16.0), float(line) * row_h), Vector2(col_w, row_h - 6.0))
		_draw_stat_row(game, cell, r, label_size)
	_draw_legend(game, Rect2(panel.position.x, panel.end.y - footer_h, panel.size.x, footer_h), compact)
	board.close_rect = panel


static func _draw_stat_row(game: Node2D, cell: Rect2, r: Dictionary, font_size: int) -> void:
	var color: Color = RTMerchantStatsBoard.tier_color(int(r["tier"]))
	game.draw_rect(cell, Color(1.0, 1.0, 1.0, 0.035), true)
	game.draw_rect(Rect2(cell.position, Vector2(5.0, cell.size.y)), color, true)
	var font: Font = game.menu_ui_font
	var text_y: float = cell.position.y + cell.size.y * 0.5 + float(font_size) * 0.1
	game.draw_string(font, Vector2(cell.position.x + 16.0, text_y), String(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, cell.size.x * 0.55, font_size, Color(0.88, 0.88, 0.94))
	game.draw_string(font, Vector2(cell.position.x + cell.size.x * 0.5, text_y), String(r["text"]), HORIZONTAL_ALIGNMENT_RIGHT, cell.size.x * 0.5 - 14.0, font_size + 4, color)
	var bar := Rect2(cell.position + Vector2(16.0, cell.size.y - 12.0), Vector2(cell.size.x - 30.0, 5.0))
	game.draw_rect(bar, Color(0.0, 0.0, 0.0, 0.6), true)
	game.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(r["progress"]), bar.size.y)), color, true)
	game.draw_line(bar.position + Vector2(bar.size.x * RTMerchantStatsBoard.GREEN_MIN, -3.0), bar.position + Vector2(bar.size.x * RTMerchantStatsBoard.GREEN_MIN, 8.0), Color(1.0, 1.0, 1.0, 0.35), 1.0)


static func _draw_legend(game: Node2D, area: Rect2, compact: bool) -> void:
	var items: Array = [
		[RTMerchantStatsBoard.RED, "BASE OU ABAIXO"],
		[RTMerchantStatsBoard.YELLOW, "MELHORANDO"],
		[RTMerchantStatsBoard.GREEN, "METADE DO TETO OU MAIS"],
	]
	var font_size: int = 13 if compact else 15
	var x: float = area.position.x + 26.0
	var y: float = area.position.y + area.size.y * 0.55
	for item in items:
		var color: Color = RTMerchantStatsBoard.tier_color(int(item[0]))
		game.draw_circle(Vector2(x, y - 5.0), 7.0, color)
		game.draw_string(game.menu_ui_font, Vector2(x + 14.0, y), String(item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.86, 0.86, 0.92))
		x += float(String(item[1]).length()) * float(font_size) * 0.62 + 52.0
	game.draw_string(game.menu_ui_font, Vector2(area.position.x, y), "TOQUE PARA FECHAR", HORIZONTAL_ALIGNMENT_RIGHT, area.size.x - 26.0, font_size, Color(1.0, 0.9, 0.62, 0.85))
