extends RefCounted
## Artes do catalogo sem travar a tela: imagens por caminho carregam em thread
## (o card mostra um arco girando ate ficarem prontas) e, com o catalogo
## aberto, as artes de todas as abas sao pre-carregadas aos poucos (~3 ms por
## quadro), comecando pela aba atual.

static var _cache: Dictionary = {}
static var _pending: Dictionary = {}


static func pending(path: String) -> bool:
	return path != "" and _pending.has(path)


## Imagem por caminho sem travar a tela: a primeira vez pede o carregamento em
## thread e devolve null (o card mostra o placeholder); nos quadros seguintes
## devolve a textura assim que ficar pronta. Antes, abrir Fases ou Arquivo
## carregava as artes grandes da historia todas no mesmo quadro.
static func texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] if _cache[path] is Texture2D else null
	if not ResourceLoader.exists(path):
		_cache[path] = null
		return null
	if not _pending.has(path):
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			_cache[path] = load(path)
			return _cache[path] if _cache[path] is Texture2D else null
		_pending[path] = true
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_LOADED:
			_pending.erase(path)
			_cache[path] = ResourceLoader.load_threaded_get(path)
			return _cache[path] if _cache[path] is Texture2D else null
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_pending.erase(path)
			_cache[path] = null
	return null


## Arco girando no lugar da arte enquanto ela carrega.
static func draw_loading(host: Node, rect: Rect2, accent: Color) -> void:
	var t: float = float(Time.get_ticks_msec()) * 0.001
	var r: float = minf(rect.size.x, rect.size.y) * 0.12
	host.draw_arc(rect.get_center(), r, t * 5.0, t * 5.0 + PI * 1.3, 18, Color(accent, 0.55), 2.0, true)


## Pre-carrega as artes da aba atual e depois das outras, no maximo ~3 ms por
## quadro: rolar ou trocar de aba encontra a arte pronta em vez de carregar
## varias de uma vez (o tranco de 100-200 ms na primeira vez).
static func prefetch(host: Node, tab_count: int, texture_for: Callable) -> void:
	var cache: Dictionary = host.catalog_cache
	if bool(cache.get("prefetch_done", false)):
		return
	if not cache.has("prefetch"):
		var queue: Array = []
		var order: Array = [int(host.catalog_tab)]
		for tab in range(tab_count):
			if tab != int(host.catalog_tab):
				order.append(tab)
		for tab in order:
			for item in host._catalog_public_entries_for_tab(tab):
				if not host._catalog_item_locked(item):
					queue.append(item)
		cache["prefetch"] = queue
		cache["prefetch_at"] = 0
		return
	var queue: Array = cache["prefetch"]
	var at: int = int(cache["prefetch_at"])
	var start := Time.get_ticks_usec()
	while at < queue.size() and Time.get_ticks_usec() - start < 3000:
		texture_for.call(host, queue[at])
		at += 1
	cache["prefetch_at"] = at
	if at >= queue.size():
		cache["prefetch_done"] = true
