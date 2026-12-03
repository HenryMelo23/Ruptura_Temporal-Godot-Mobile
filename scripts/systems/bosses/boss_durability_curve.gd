class_name RTBossDurabilityCurve
extends RefCounted

## Curva de durabilidade dos chefes por tempo de run (2026-12-03).
##
## Problema medido: quem chama o chefe antes dos 8 min (build de ~9 cartas) levava
## de 6 min (fase 1) a mais de 30 min (fase 6) para matar o chefe so com ataque
## basico + Q. A tabela BOSS_HP_DURABILITY_BY_PHASE (6x a 10x) foi feita para as
## builds de run longa, e a armadura base (~55%) corta mais da metade do dano.
##
## Solucao: um fator de vida que comeca baixo e sobe ate 1.0 com o relogio da run,
## mais um alivio pequeno de armadura. Runs longas (25 min ou mais) ficam com a
## mesma durabilidade de antes; a fase 5 / UMBRA tem regras proprias e fica fora.
##
## MULTIPLAYER (validacao adiada): o fator multiplica a vida calculada na
## autoridade, junto do coeficiente de grupo (RTBossPartyScaling). Os clientes
## recebem boss_hp/boss_hp_max pelo snapshot como antes.

const MODEL := "boss_durability_curve_v1_early_relief"
## Fator de vida enquanto a run tem ate EARLY_FULL_MIN minutos.
const EARLY_HP_FACTOR := 0.4
const EARLY_FULL_MIN := 8.0
## A partir daqui o fator e 1.0 (durabilidade original da tabela).
const RAMP_END_MIN := 25.0
## Pontos de armadura tirados de todos os chefes (exceto UMBRA).
const ARMOR_RELIEF := 0.05
const EXEMPT_PHASES: Array[int] = [5]


static func hp_factor(run_seconds: float, phase: int) -> float:
	if phase in EXEMPT_PHASES:
		return 1.0
	var minutes: float = maxf(0.0, run_seconds) / 60.0
	if minutes <= EARLY_FULL_MIN:
		return EARLY_HP_FACTOR
	var ramp: float = clampf((minutes - EARLY_FULL_MIN) / (RAMP_END_MIN - EARLY_FULL_MIN), 0.0, 1.0)
	return lerpf(EARLY_HP_FACTOR, 1.0, ramp)


static func armor_relief(phase: int) -> float:
	return 0.0 if phase in EXEMPT_PHASES else ARMOR_RELIEF
