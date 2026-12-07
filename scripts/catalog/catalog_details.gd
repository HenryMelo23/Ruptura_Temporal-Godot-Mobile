extends RefCounted

## Ascensao (nivel 10) de cada Espectro, conferida em aura_system.gd
## (ramos "ascended", ascend() e valores do nivel 10). O titulo vem de AuraSystem.
const ASCENSIONS := {
	"Racional": "Na Dilatação o mundo anda a 36% (antes 42%), você fica 45% mais rápida e ataca 34% mais rápido (antes 35% e 28%). O Rebote acelera o mundo só 8% (antes 18%).",
	"Impulsiva": "Não muda a regra: Frenesi e Pânico seguem iguais, com os valores do nível máximo.",
	"Devota": "Ao ascender, ganha 1 carga de Fé extra. Toda janela de dano da Fé rende +18% a mais, e as cargas recarregam em 9,5 s.",
	"Vanguarda": "Anel de fogo de 210 px, Brasa Protetora que reduz 26% do próximo golpe e a primeira queima recupera habilidade.",
	"Insana": "Não muda a regra: o ciclo dos Ecos encurta 1 s por nível, até 15 s.",
	"Voraz": "Ao ascender, ganha +35 de Fome. Fome alta passa a dar até +12% de dano extra, ataques até 16% mais rápidos (antes 12%) e o Teleporte devora inimigos com 3% a mais de vida.",
	"Profetica": "O tiro previsto, guardado ao desviar de um disparo que ela viu chegar, causa +15% de dano a mais.",
	"Sanguinaria": "Não muda a regra: Feridas, Sede e Caçada seguem iguais, com os valores do nível máximo.",
	"Peregrino": "+4% de velocidade permanente e, ao ascender, uma Jornada de 3 s na hora.",
	"Avarento": "Ao ascender, o Cofre rompe por 4 s na hora. No nível 10 o peso do Lastro cai 60%: no máximo 4% mais lenta.",
	"Oportunista": "Ao ascender, o Golpe de Oportunidade já nasce armado; enquanto ele estiver armado, todo o seu dano sobe 8%.",
}


## Os titulos de AuraSystem.ascension_title vem sem acento (HUD); aqui so exibicao.
const ASCENSION_TITLE_ACCENTS := {
	"Ascensao Espectral": "Ascensão Espectral",
	"Voto Inquebravel": "Voto Inquebrável",
	"Caminho Inevitavel": "Caminho Inevitável",
}


## Pagina "Em combate" de um Espectro no Catalogo: gatilho, efeito e custo do
## dossie da escolha de build (fonte unica dos numeros) mais a ascensao.
static func spectrum_reader_text(aura_name: String, accent_hex: String) -> String:
	var dossier: Dictionary = RTBuildChoiceDossier.spectrum(aura_name)
	if dossier.is_empty():
		return ""
	var label := func(tag: String, title: String) -> String:
		return "[color=#%s]%s[/color]  %s" % [accent_hex, tag, title]
	var parts: PackedStringArray = ["[i]%s[/i]" % String(dossier.get("tagline", ""))]
	for row in dossier.get("rows", []):
		parts.append("%s\n%s" % [label.call(String(row.get("label", "")), String(row.get("title", ""))), String(row.get("text", ""))])
	var ascension: String = String(ASCENSIONS.get(aura_name, ""))
	if ascension != "":
		var title: String = AuraSystem.ascension_title(aura_name)
		title = String(ASCENSION_TITLE_ACCENTS.get(title, title))
		parts.append("%s\n%s" % [label.call("ASCENSÃO", "Nível 10 · %s" % title), ascension])
	var note: String = String(dossier.get("note", "")).strip_edges()
	if note != "" and note != RTBuildChoiceDossier.AURA_LEVEL_NOTE:
		parts.append(note)
	parts.append("[color=#7a8f9a]%s[/color]" % RTBuildChoiceDossier.AURA_LEVEL_NOTE)
	return "\n\n".join(parts)


static func aura_details(name: String) -> Dictionary:
	match name:
		"Racional":
			return {
				"funcao": "Controle e leitura. Recompensa ficar calma, parar por instantes e usar o tempo contra a fase.", 
				"disparo": "Fique imovel para gerar Analise; use Teleporte para ativar Dilatacao.", 
				"habilidade": "Dilatacao", 
				"desc_hab": "Desacelera o mundo por 11s e cria Rebote por 6s.", 
				"traco": "Controle, leitura e reposicionamento seguro.", 
				"risco": "Perde valor se voce nunca para ou teleporta sem plano."
			}
		"Impulsiva":
			return {
				"funcao": "Ritmo agressivo. Quanto mais abates sem tomar dano, maior a pressao ofensiva.", 
				"disparo": "A cada 5 abates sem dano, ativa Frenesi.", 
				"habilidade": "Frenesi", 
				"desc_hab": "Acelera o ritmo ofensivo e premia sequencias limpas.", 
				"traco": "Explosiva, rapida e focada em limpar ondas.", 
				"risco": "Tomar dano quebra a sequencia e reduz o pico."
			}
		"Devota":
			return {
				"funcao": "Sobrevivencia por fe. Cria margem para errar e abre pequenas janelas de recuperacao.", 
				"disparo": "Comeca com 3 cargas de protecao.", 
				"habilidade": "Fe Restaurada", 
				"desc_hab": "Anula impactos, cura parte da vida perdida e recarrega depois.", 
				"traco": "Defensiva, estavel e boa para sobrevivencia.", 
				"risco": "Gastar cargas em dano fraco deixa voce exposta."
			}
		"Vanguarda":
			return {
				"funcao": "Transforma dano recebido em area perigosa para inimigos.", 
				"disparo": "Sofrer dano acende fogo ao redor de Geovana.", 
				"habilidade": "Incendio Cronal", 
				"desc_hab": "Queimaduras causam dano por vida maxima nos inimigos.", 
				"traco": "Combate de contato, punicao e controle de cerco.", 
				"risco": "Depende de tomar dano; force troca apenas com vida."
			}
		"Insana":
			return {
				"funcao": "Eco e repeticao. Cria copias atrasadas dos disparos e bagunca o campo.", 
				"disparo": "Quando pronta, seus tiros criam ecos atrasados.", 
				"habilidade": "Eco Insano", 
				"desc_hab": "Ecos repetem disparos apos 1s e multiplicam pressao.", 
				"traco": "Caotica, forte em corredores e tiros bem mirados.", 
				"risco": "Mira ruim desperdiça os ecos."
			}
		"Voraz":
			return {
				"funcao": "Fome crescente. Coleta coagulos, cura vida perdida e fortalece o combate com ciclos.", 
				"disparo": "Coagulos alimentam Fome e curam vida perdida.", 
				"habilidade": "Mordida Voraz", 
				"desc_hab": "Fome alta fortalece disparos, recargas e mordidas.", 
				"traco": "Cresce em lutas longas e mapas cheios.", 
				"risco": "Sem coleta, a Fome demora a virar poder."
			}
		"Nula":
			return {
				"funcao": "Precisao e paciencia. Carrega Vazio quando Geovana fica sem atacar.", 
				"disparo": "Ficar sem atacar carrega Nulo.", 
				"habilidade": "Nulificacao", 
				"desc_hab": "O proximo tiro enfraquece alvo robusto e aumenta o dano.", 
				"traco": "Precisao, paciencia e alto valor contra elites.", 
				"risco": "Atirar sem pensar consome a janela carregada."
			}
		"Abissal":
			return {
				"funcao": "Escala com cerco. Quanto mais inimigos perto, mais Profundidade acumula.", 
				"disparo": "Cerco e inimigos proximos carregam Profundidade.", 
				"habilidade": "Mare Negra", 
				"desc_hab": "Com 100%, invoca Mare Negra que puxa e fere alvos.", 
				"traco": "Forte contra hordas e cercos densos.", 
				"risco": "Posicionamento ruim pode prender Geovana no cerco."
			}
		"Profetica":
			return {
				"funcao": "Destino marcado. Escolhe pressagios e recompensa cumprir o alvo correto.", 
				"disparo": "Marca um alvo por tempo limitado.", 
				"habilidade": "Pressagio", 
				"desc_hab": "Acertar o alvo marcado aumenta dano e sequencia.", 
				"traco": "Foco, prioridade e leitura limpa de alvo.", 
				"risco": "Ignorar o alvo marcado desperdiça a recompensa."
			}
		"Sanguinaria":
			return {
				"funcao": "Feridas e sede. Dano repetido no mesmo alvo cria Feridas e alimenta Sede.", 
				"disparo": "Acertos repetidos no mesmo alvo abrem Feridas.", 
				"habilidade": "Carnificina Controlada", 
				"desc_hab": "Feridas alimentam Sede e preparam Carnificina.", 
				"traco": "Foco constante e pico contra alvos resistentes.", 
				"risco": "Trocar muito de alvo derruba Feridas e Sede."
			}
		"Crepuscular":
			return {
				"funcao": "Alterna entre Alvorada defensiva e Ocaso ofensivo. Se carregar a fase ate 100%, ativa Eclipse.", 
				"disparo": "Ocaso carrega com dano direto e abates; Alvorada carrega com cura real e tempo sem dano.", 
				"habilidade": "Eclipse", 
				"desc_hab": "Combina parte da defesa da Alvorada com parte do dano e cadencia do Ocaso.", 
				"traco": "Controle de transicao, leitura de risco e janela perfeita de teleporte.", 
				"risco": "Tomar dano reduz carga; usar TP fora da janela nao acelera o Eclipse."
			}
		"Peregrino":
			return {
				"funcao": "Explora setores diferentes da arena para iniciar Jornada e marcar um Refugio.", 
				"disparo": "Cada setor novo concede Passos; repetir os ultimos setores nao conta.", 
				"habilidade": "Jornada", 
				"desc_hab": "Aumenta velocidade, coleta e regeneracao por vida perdida ate voltar ao Refugio.", 
				"traco": "Mobilidade planejada, rotas e reposicionamento constante.", 
				"risco": "Ficar parado ou pingar entre os mesmos setores perde Passos."
			}
		"Equilibrista":
			return {
				"funcao": "Fica mais forte mantendo a vida entre 35% e 80%.", 
				"disparo": "Dentro da faixa, carrega Equilibrio; fora dela, a barra cai.", 
				"habilidade": "Equilibrio", 
				"desc_hab": "Concede dano e reducao de dano. Overheal acima de 80% vira escudo temporario.", 
				"traco": "Jogo fino de vida, risco controlado e sobrevivencia ativa.", 
				"risco": "Dano que cruza 35% vira Divida e pode matar se ignorada."
			}
		"Avarento":
			return {
				"funcao": "Pontos guardados viram Lastro: defesa e resistencia a impacto em troca de peso.", 
				"disparo": "Quanto mais pontos em relacao ao custo da loja, maior o Lastro.", 
				"habilidade": "Rompimento do Cofre", 
				"desc_hab": "Gastar na loja arma o Cofre; ao voltar a luta ele explode em moedas, suspende o peso e da velocidade e escudo.",
				"traco": "Economia defensiva, timing de compra e explosao curta apos gastar.", 
				"risco": "Guardar muito pesa a movimentacao; fragmentos de TP nao dao pontos."
			}
		"Oportunista":
			return {
				"funcao": "Procura Aberturas durante preparacao, recuperacao, stun ou janela de ataque inimiga.", 
				"disparo": "Acertos diretos em Abertura carregam o proximo Golpe de Oportunidade.", 
				"habilidade": "Golpe de Oportunidade", 
				"desc_hab": "O proximo dano direto recebe bonus, atrasa o inimigo e recupera parte de Q ou E.", 
				"traco": "Precisao, leitura de telegraph e punicao de ataques inimigos.", 
				"risco": "Dano de itens, areas persistentes e aliados nao carregam Aberturas."
			}
	return {
		"funcao": "Estado espectral em leitura.", 
		"disparo": "Gatilho ainda instavel.", 
		"habilidade": "Indefinida", 
		"desc_hab": "A aurea ainda nao estabilizou.", 
		"traco": "Espectro desconhecido.", 
		"risco": "Instavel demais para combate."
	}


static func manifestation_details(host: Node, key: String) -> Dictionary:
	match key:
		"eletrica":
			return {
				"funcao": "Mais facil de entender e jogar. Boa para primeira partida, fase cheia e troca rapida de alvo.", 
				"disparo": "ATK: tiro eletrico reto. A passiva marca Sobrecarga apenas enquanto Eletrica esta ativa; a cada 4 tiros, sai um disparo mais forte que explode em area pequena.", 
				"habilidade": "Q - Onda Cinetica", 
				"desc_hab": "Empurra inimigos proximos, causa dano em area e abre espaco quando a tela fecha.", 
				"traco": "E - Bobina de Tesla: recarga de 25s. Cria uma zona eletrica; inimigos dentro do raio tomam choque a cada 0,4s e ficam levemente atordoados.", 
				"risco": "E drena vida depois de 2 minutos. TP: vira eletricidade por 3s e causa 0,5% da vida maxima a cada 300ms nos alvos atravessados; so entao recarrega."
			}
		"lacerante":
			return {
				"funcao": "Cacadora de alto risco e recompensa. Eliminar qualquer inimigo incomum concede 50% mais pontos.", 
				"disparo": "ATK: sequencia de 3 laminas espaciais. A cada 20 Coagulos, o alcance do corte aumenta +5px.", 
				"habilidade": "Q - Circulo Lacerante", 
				"desc_hab": "A lamina gira 5 voltas em 1,5s. Cada volta causa dano e cura 0,25% da vida perdida por alvo atingido. Ganha +1 volta a cada 10 Coagulos.", 
				"traco": "REFORCO (3s): arma o proximo ATK. Se executar um alvo, gera +1 Coagulo. Cada Coagulo concede +0,30% dano e +0,25% velocidade de ataque.", 
				"risco": "TP: possui 2 cargas. Apos a primeira, ha 800ms para usar a segunda. Ao atravessar ate 3 alvos, fica invulneravel e aplica 10 cortes em 3s; a recarga de 2s inicia depois dos cortes.", 
				"info_rows": [
					{"label": "ATK", "text": "3 laminas com +15px base. +5px de alcance a cada 20 Coagulos. Corpos grandes recebem dano maior."}, 
					{"label": "Q", "text": "5 voltas em 1,5s, cada uma com dano e cura. +1 volta a cada 10 Coagulos."}, 
					{"label": "REFORCO", "text": "Recarga de 3s. Arma o proximo ATK; executar um alvo com ele gera +1 Coagulo."}, 
					{"label": "PASSIVAS", "text": "Incomuns valem +50% pontos. Cada Coagulo concede +0,30% dano e +0,25% velocidade de ataque."}, 
					{"label": "E / TP", "text": "TP tem 2 cargas e janela de 800ms. Carnificina e TP ganham +2 cortes a cada 20 Coagulos."}
				]
			}
		"prismatica":
			return {
				"funcao": "Tecnica de mira. Recompensa angulo, ricochete e preparo antes de apertar os botoes.", 
				"disparo": "ATK: feixe rapido e fino, sem limite fixo de alcance. A mira automatica so ataca dentro de 420 px. PASSIVA: todo +45 px de alcance adicional vira +3% de critico nos acertos depois de ricochetear.",
				"habilidade": "Q - Prisma de Refracao", 
				"desc_hab": "Coloca um prisma na posicao da Geovana. Tiros que atravessam o prisma se dividem em 5 feixes.", 
				"traco": "E - Coroa Espectral: Geovana fica invulneravel; linhas de luz giram e causam dano. Aperte E novamente para cancelar.", 
				"risco": "TP: cria no destino um prisma maior, atravessavel por disparos. A recarga comeca quando o prisma termina."
			}
		"parasitica":
			return {
				"funcao": "Infestacao que vira bola de neve. Larvas sao o recurso: alimentam a Simbiose e o Verme-Rei.",
				"disparo": "ATK - Verme: cada acerto implanta 1 larva (max. 5) e renova a marca por 8s. Com 5 larvas o alvo vira Hospedeiro Maduro.",
				"habilidade": "Q - Simbiose Predatoria",
				"desc_hab": "Um verme se prende a Geovana por 9s (recarga 8s). Acertar infestados gera Fome (max. 12): +3% dano, +2% vel. de ataque e +0,5% movimento por acumulo. A cada 4 acertos (3 com Fome maxima) o simbionte morde: 55% do dano, +1 larva e cura 1,5% (2%). Abates infestados dao +2 Fome e +1,2s (ate 18s).",
				"traco": "E - Verme-Rei: consome 1-5 larvas do melhor hospedeiro e cria uma criatura por 14s +1s por larva (recarga 75s). Morde implantando larvas; com 5 larvas devora o hospedeiro (300% do dano, executa abaixo de 20%/25%; chefes perdem 6% da vida atual). Cada Devorar o deixa Alimentado: +8% dano, +4% vel. de ataque, +0,8s. Com 5 larvas nasce Rei Perfeito.",
				"risco": "TP: deixa 3 ovos na origem; os vermes perseguem e atordoam por 1,8s. Chefes usando habilidade resistem ao atordoamento."
			}
		"gravitante":
			return {
				"funcao": "Controle automatico. Ajuda quando a tela esta cheia porque parte do dano segue os alvos sozinho.", 
				"disparo": "ATK: orbe gravitante. Ao acertar, cria uma orbita no alvo e causa pequenos ticks de dano.", 
				"habilidade": "Q - Colisao Gravitacional", 
				"desc_hab": "Colide todos os alvos marcados pelos ATKs, causa dano e empurra inimigos nao marcados que estiverem proximos.", 
				"traco": "E - Nucleo Gravitante: prende e gira inimigos e chefes, causando dano crescente perto da borda antes do colapso.", 
				"risco": "TP: a origem libera uma onda de 230px que empurra inimigos comuns e elites, mas nao move chefes."
			}
		"acorrentada":
			return {
				"funcao": "Corpo a corpo de embalo. Recompensa correr antes de bater e apertar o Reforco na hora certa.",
				"disparo": "ATK: chicotadas de corrente (250 px) em combo esquerda, direita e arco que volta com tudo; correndo com Impulso alto, gira 360 graus. TP vira Pulo: 75% da distancia, recarga menor, passa por cima de paredes, objetos e inimigos pequenos e escapa de tudo no chao enquanto esta no ar (inimigo grande barra). PASSIVA Impulso: correr acumula dano, ate 1 s na velocidade maxima (+60% na velocidade base, mais com velocidade extra).",
				"habilidade": "Q - Agarrao",
				"desc_hab": "Lanca a corrente: puxa inimigos pequenos e leva Geovana ate inimigos grandes, chefes e paredes. Cada uso da +22% de dano por 3 s e +35% de velocidade por 1,5 s.",
				"traco": "E - Correntes em Brasa: 9 s de correntes incandescentes (queimacao), +10 de armadura e o Q vira Absorcao, que drena a vida em volta e cura. Fora da ult, +25% de velocidade de ataque.",
				"risco": "REFORCO - Parry: apara golpes marcados por seta no chao (amarela = da tempo, vermelha = tarde). Um pouco cedo, ela fica atordoada; cedo demais, ganha um pouco de armadura. Nao apara ultimates de chefe."
			}
	return {
		"funcao": "Forma em leitura.", 
		"disparo": "Sinal incompleto.", 
		"habilidade": "Indefinida", 
		"desc_hab": "Eco ainda nao dominado.", 
		"traco": "Aguardando dominio.", 
		"risco": "Instavel demais para combate."
	}
