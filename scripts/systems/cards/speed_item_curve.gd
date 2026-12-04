class_name RTSpeedItemCurve
extends RefCounted

## Curvas dos itens de velocidade de movimento (03/12).
## Pedido: o buff estava alto logo na 1a copia. Agora cada item comeca baixo e
## o bonus alto so vem com mais copias; o total temporario somado tem teto.
## Tabela = bonus por numero de copias (indice 0 = 1 copia). Depois da ultima
## entrada fica no ultimo valor. Copias fracionarias (Cinzas = meia copia)
## interpolam entre as entradas.

## Ultimo Impulso (pico logo apos o abate, some em 0,6 s). Era 30% +15%/copia, ate 105%.
const IMPULSO := [0.18, 0.28, 0.40, 0.54, 0.70, 0.85]
## Botas de Veludo (fora de combate). Era 30% x copias, sem teto.
const BOTAS := [0.12, 0.22, 0.34, 0.48, 0.60]
## Veu Entropico (5 s abaixo de 25% de vida). Era 40% fixo.
const VEU := [0.25, 0.32, 0.40]
## Espectro Eletrico: % por orbe e orbes maximos (3 + N por copia extra).
## Era 12% por orbe, 3 + 3 por copia (36/72/108/144%).
const ESPECTRO_PER_STACK := 0.08
const ESPECTRO_STACKS_PER_COPY := 2
## Speed Boost (comum, base): continua 1,065^copias, mas para em +60%.
const SPEED_BOOST_CAP := 0.60
## Teto de todos os bonus temporarios somados em _new_common_speed_multiplier
## (Rastro, Folego, Ressonancia e os itens acima). Antes nao havia teto.
const TOTAL_CAP := 0.90


static func sample(curve: Array, copies: float) -> float:
	if copies <= 0.0 or curve.is_empty():
		return 0.0
	var x: float = clampf(copies - 1.0, 0.0, float(curve.size() - 1))
	var i: int = int(floor(x))
	if i >= curve.size() - 1:
		return float(curve[-1])
	return lerpf(float(curve[i]), float(curve[i + 1]), x - float(i))


static func cap_total(mult: float) -> float:
	return minf(mult, 1.0 + TOTAL_CAP)
