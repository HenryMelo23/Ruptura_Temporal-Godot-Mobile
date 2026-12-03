class_name RTSoftShadowCache
extends RefCounted

## Sombras com blur baratas: as texturas sao geradas uma unica vez (na primeira
## vez que o desenho pede) e ficam em cache. Por quadro, so draw_texture_rect.
## - blob(): mancha eliptica de contato, gaussiana.
## - silhouette(tex): silhueta do sprite ja borrada (reducao Lanczos + ampliacao
##   cubica, tudo nativo do Image), para sombra projetada.

const BLOB_SIZE := Vector2i(128, 64)
const SILHOUETTE_PAD := 0.12      # folga em volta da silhueta para o blur nao cortar
const SILHOUETTE_BLUR := 8        # fator de reducao antes de ampliar (mais = mais borrado)
const GROUND_SQUASH := 0.55       # achatamento vertical do chao na vista de cima

static var _blob: Texture2D
static var _silhouettes: Dictionary = {}


static func blob() -> Texture2D:
	if _blob != null:
		return _blob
	var image := Image.create(BLOB_SIZE.x, BLOB_SIZE.y, false, Image.FORMAT_LA8)
	var half := Vector2(BLOB_SIZE) * 0.5
	for y in range(BLOB_SIZE.y):
		for x in range(BLOB_SIZE.x):
			var d := ((Vector2(x, y) + Vector2(0.5, 0.5) - half) / half).length()
			var a := exp(-d * d * 3.2) * clampf((1.0 - d) * 4.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_blob = ImageTexture.create_from_image(image)
	return _blob


## Silhueta borrada do sprite. A textura devolvida cobre o sprite com
## SILHOUETTE_PAD de folga em cada lado (ver silhouette_rect).
static func silhouette(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key := texture.get_rid()
	if _silhouettes.has(key):
		return _silhouettes[key]
	var result: Texture2D = null
	var source := texture.get_image()
	if source != null:
		if source.is_compressed():
			source.decompress()
		source.convert(Image.FORMAT_RGBA8)
		var size := source.get_size()
		var pad := Vector2i(roundi(size.x * SILHOUETTE_PAD), roundi(size.y * SILHOUETTE_PAD))
		var padded := Image.create(size.x + pad.x * 2, size.y + pad.y * 2, false, Image.FORMAT_RGBA8)
		padded.blit_rect(source, Rect2i(Vector2i.ZERO, size), pad)
		var full := padded.get_size()
		var small := Vector2i(maxi(4, full.x / SILHOUETTE_BLUR), maxi(4, full.y / SILHOUETTE_BLUR))
		padded.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		padded.resize(maxi(8, full.x / 2), maxi(8, full.y / 2), Image.INTERPOLATE_CUBIC)
		result = ImageTexture.create_from_image(padded)
	_silhouettes[key] = result
	return result


## Retangulo (no espaco do sprite desenhado em sprite_rect) que a silhueta cobre.
static func silhouette_rect(sprite_rect: Rect2) -> Rect2:
	var pad := sprite_rect.size * SILHOUETTE_PAD
	return Rect2(sprite_rect.position - pad, sprite_rect.size + pad * 2.0)


## Sombra de um objeto em pe: mancha de contato no pe + silhueta deitada no chao.
## light_dir: direcao (unitaria, no plano do chao) da luz para o objeto; a sombra
## cai para esse lado com `length` vezes a altura do sprite. A vista de cima achata
## o eixo y do chao em GROUND_SQUASH. cast_strength 0 desenha so o contato.
static func draw_standing(canvas: CanvasItem, texture: Texture2D, sprite_rect: Rect2, foot: Vector2, foot_width: float, light_dir: Vector2 = Vector2(0.8, 0.6), length: float = 0.7, cast_strength: float = 1.0) -> void:
	var cast := silhouette(texture) if cast_strength > 0.01 else null
	if cast != null:
		var local := silhouette_rect(Rect2(sprite_rect.position - foot, sprite_rect.size))
		var along := Vector2(light_dir.x, light_dir.y * GROUND_SQUASH) * length
		var across := Vector2(light_dir.y, -light_dir.x * GROUND_SQUASH)
		# Eixo y do sprite (para cima = negativo) vira o chao no sentido da luz.
		canvas.draw_set_transform_matrix(Transform2D(across, -along, foot))
		canvas.draw_texture_rect(cast, local, false, Color(0.0, 0.0, 0.0, 0.9 * cast_strength))
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	var contact := Vector2(foot_width * 1.35, foot_width * 0.5)
	canvas.draw_texture_rect(blob(), Rect2(foot - contact * 0.5 + Vector2(foot_width * 0.06, 0.0), contact), false, Color(0.0, 0.0, 0.0, 0.75))
