extends RefCounted

## Respingo do Devorar Hospedeiro em comum (Verme-Rei, 2026-12-03).
## O Rei era a ultimate mais fraca contra grupos (nao limpava 14 comuns em 30 s,
## as outras limpavam). Ao devorar um comum, quem estiver a DEVOUR_SPLASH_RADIUS
## leva dano e ganha 1 larva, e o Rei pula de hospedeiro em hospedeiro no grupo.
## Roda onde o Rei roda (autoridade); o evento visual e "splash".

const RADIUS := 170.0
const DAMAGE := 2.2


static func apply(ctl, center: Vector2, skip_uid: int, fed_mult: float) -> void:
	var core = ctl.core
	var hits: Array = []
	for enemy in core.enemies:
		if int(enemy.get("uid", -1)) == skip_uid or float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		if Vector2(enemy.get("pos", Vector2.INF)).distance_to(center) <= RADIUS:
			hits.append(ctl.enemy_ref(enemy))
	for r in hits:
		ctl._damage_ref(r, float(core.player_damage) * DAMAGE * fed_mult, "parasite_devour", "skill_e")
		if ctl.ref_alive(r):
			ctl.add_larva(r)
	if not hits.is_empty():
		ctl._push_event("splash", center)
