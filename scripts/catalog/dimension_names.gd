extends RefCounted
## Nomes das dimensoes que o jogador ve. O numero da fase (current_phase,
## fase_N, "d" do RTCatalogLore) e so um codigo interno: o jogo nao segue
## essa ordem, entao o texto visivel nunca deve mostrar "Fase N" como lugar.
## Fonte unica: catalogo, filtros, desafios e resumo da partida leem daqui.

const NAMES: Dictionary = {
	1: "Ruínas Cósmicas",
	2: "Império Ártico",
	3: "Catedral Casu Marzu",
	4: "Sapopeia",
	5: "Colisão de Mundos",
	6: "Pântano de Âmbar",
	7: "Bosque da Brasa Ardente",
	8: "Sertão das Tartarugas",
	9: "Cripta da Tecelã",
	10: "Baile da Revoada",
}
const UNKNOWN := "Dimensão desconhecida"


static func name_for(code: int) -> String:
	return String(NAMES.get(code, UNKNOWN))


## Chave interna "fase_N" -> codigo N (0 quando nao e uma chave de fase).
static func code_from_key(key: String) -> int:
	if not key.begins_with("fase_"):
		return 0
	var suffix := key.trim_prefix("fase_")
	return int(suffix) if suffix.is_valid_int() else 0


## Troca os marcadores {dim_N} de um texto pelo nome da dimensao N.
static func fill(text: String) -> String:
	if text.find("{dim_") < 0:
		return text
	var out := text
	for code in NAMES.keys():
		out = out.replace("{dim_%d}" % int(code), String(NAMES[code]))
	return out
