# GAME DESIGN DOCUMENT (GDD)
## A Estrada de Pedravale (The Road to Stonevale)

## 1. Visão Geral
- **Gênero:** RPG Isométrico de Alta Fantasia Sombria / Construção de Vila / Sobrevivência e Agricultura Leve
- **Engine:** Godot 4.3+ (GDScript tipado; padronizado em Godot `4.8-stable`, `Forward+`) + Blender 4.x + Antigravity
- **Estilo Visual:** 3D-para-Pixel isométrico realista (sem contornos cartoon)
- **Referências Visuais:** `docs/references/`
- **Plataforma Primária:** PC (Teclado/Mouse e Controle)

### 1.1 Premissa
Duas gerações após a queda do Grande Reino humano, as estradas entre os vales férteis, as montanhas anãs e as matas élficas tornaram-se terra de ninguém. Tribos de **orcs** do leste pararam de guerrear entre si e marcham sob bandeiras de ferro negro. Nos vales antigos, ladrões de túmulos despertaram **esqueletos e mortos-vivos**. No alto dos picos do norte, mineiros anões relatam o despertar de **Vornak, um dragão ancestral**.

Sem um "escolhido" profetizado, a história começa na encruzilhada arruinada de **Pedravale** — um dos últimos pontos onde humanos, anões e elfos ainda se encontram. Ao resgatar uma carroça emboscada na estrada, o guardião andarilho **Alden** assume o peso de segurar a fronteira, reerguer a cidade e unir os povos antes do inverno.

## 2. Pilares de Design
1. **Alta Fantasia Clássica, Madura e Sombria:** Humanos, anões, elfos, magos errantes, orcs, esqueletos, wargs, trolls e dragões tratados com peso dramático e visual realista.
2. **Heroísmo Cotidiano (Aço + Terra):** Combater monstros não basta; sobreviver ao inverno exige plantar trigo e ervas, consertar a forja, erguer paliçadas e acolher sobreviventes.
3. **Mapas Segmentados Densos:** Sem mundo aberto vazio. Cada região é uma cena artesanal com identidade visual, perigos, recursos e narrativa própria.
4. **Narrativa Reativa:** Escolhas em diálogos definem o tom de Alden e impactam diretamente quem vive, quem chega a Pedravale e quais recursos ficam disponíveis para o ato final.

## 3. Core Gameplay Loop
```text
[ EXPLORAR MAPAS ] ──> Combater ameaças, resgatar aliados, coletar recursos e lore
        ▲                                                              │
        │                                                              ▼
[ DEFENDER A VILA ] <── [ RECONSTRUIR & CULTIVAR ] <── [ RETORNAR A PEDRAVALE ]
  Incursões noturnas     Forja, paliçadas, abrigo,      Entregar itens/feridos e
  e preparação de gear   trigo-de-inverno e ervas       avançar diálogos da trama
```

## 4. Personagens Principais (Ato I / Vertical Slice)
- **Alden (Jogador — Guardião Andarilho):** Patrulheiro humano veterano das fronteiras caídas. Espada longa, arco nas costas, capa de lã oliva desgastada e lampião de ferro.
- **Maren (Mercadora Humana):** Ferida na emboscada enquanto levava grãos e remédios a Pedravale. Prática e resiliente; elo emocional com os moradores.
- **Rurik (Guarda e Ferreiro Anão):** Escoltava a carroça quando foi ferido no joelho. Honrado e ranzinza; traz o ofício de forja e pedra para reerguer Pedravale.
- **Garrick (Estalajadeiro de Pedravale):** Líder informal da vila. Assustado e prestes a abandonar a cidade antes da nevasca.
- **Corwin (Mago Errante):** Viajante idoso de manto cinza, chapéu gasto e cajado de carvalho (inspiração direta em Gandalf). Reconhece a marca das flechas negras e conecta a emboscada à guerra maior.

## 5. Roteiro do Vertical Slice (15–20 minutos)
1. **Mapa 01 — Estrada do Bosque:** Entardecer sob chuva fina. Alden segue a estrada lamacenta até uma carroça tombada com flechas de ferro negro. Vence combate curto contra 2 batedores orcs, conversa com Rurik e Maren (`data/dialogue/carroca_intro.json`), recolhe a flecha negra e tábuas e escolta os feridos até o portal da ponte.
2. **Mapa 02 — Chegada a Pedravale:** Vila escura, casas avariadas, poço central e moral baixa. Garrick relata o ataque orc à forja e às paliçadas dois dias antes.
3. **Reconstrução e Sobrevivência:**
   - **Agricultura:** Limpar o canteiro perto do poço e plantar **Trigo-de-Inverno** e **Ervas de Cura**.
   - **Construção:** Usar madeira/pedra/ferro para reerguer a **Forja de Rurik** (acendendo a chaminé e liberando reparo/forja) e um trecho da **Paliçada / Torre de Vigia**.
   - **Defesa:** Conter uma pequena investida noturna de batedores orcs ou lobos nos limites da vila.
4. **Gancho Final (Chegada de Corwin):** Com a forja acesa, Corwin entra pelo portão sul, examina a flecha de ferro negro junto à fogueira e revela que os orcs estão varrendo as estradas para encobrir o despertar dos mortos nos Túmulos Antigos e o fogo nas montanhas — enviando Alden à Mata dos Batedores atrás dos elfos.

## 6. Progressão de Mapas Segmentados
| Mapa | Nome | Função | Inimigos | Aliados / NPCs |
| :--- | :--- | :--- | :--- | :--- |
| **01** | **Estrada do Bosque** | Introdução / Combate | Batedores Orcs, Lobos | Maren, Rurik |
| **02** | **Pedravale (Hub)** | Base / Construção / Fazenda | Investidas noturnas pontuais | Garrick, Corwin, Aldeões |
| **03** | **Mata dos Batedores** | Floresta / Exploração | Orcs, Wargs, Aranhas Sombrias | Patrulha Élfica |
| **04** | **Túmulos do Vale Velho** | Ruínas / Cripta | Esqueletos, Mortos-Vivos, Necromante | Relíquias / Sobreviventes |
| **05** | **Portões da Montanha** | Cerco / Salões Anões | Orcs de Elite, Trolls de Caverna | Ferreiros e Guerreiros Anões |
| **06** | **Pico das Cinzas Vermelhas** | Arena / Clímax | Cultistas, Dragão Vornak | Reforços reunidos em Pedravale |

## 7. Mecânicas Principais
- **Câmera e Movimentação:** Ortográfica fixa (`X: -35.264°`, `Y: 45°`) com *pixel snapping*; controle em 8 direções (WASD / controle).
- **RPG e Combate:** Ataques direcionais leves/pesados, bloqueio, esquiva e arco; atributos `HP`, `Vigor (Stamina)` e `Vontade (Morale)`; slots para Mão Principal, Secundária (Escudo/Lampião), Armadura, Capa e Amuleto.
- **Grid Unificado (`1x1m`):** Mesmo sistema para construir estruturas (Forja, Paliçada, Torre de Vigia, Abrigo) e arar/plantar/regar cultivos (Semente -> Broto -> Crescimento -> Colheita).
- **Narrativa:** Diálogos lidos de arquivos JSON com registro de *flags* morais (`alden_tone`), entrega de itens e desbloqueio de objetivos.

## 8. Pipeline Visual 3D-para-Pixel Realista
- **Renderização Base:** Cena 3D renderizada em `SubViewport` (`640x360` padrão ou `480x270` configurável) dentro de `SubViewportContainer` com `Texture Filter: Nearest`.
- **Pós-Processamento:**
  - *Color Grading* dessaturado (ardósia, lama, musgo escuro, cinza frio).
  - *Dithering* ordenado (Bayer) sutil nas sombras e transições de luz.
  - Quantização leve de cor sem perder legibilidade dos materiais.
  - **Sem contornos pretos (`Depth Edge Detection` desativado)** para evitar aspecto cartoon.
- **Materiais e Iluminação:** Texturas realistas foscas de baixa resolução (`32x32` a `128x128` filtradas em *Nearest*), luz direcional fria nublada, sombras suaves, partículas discretas de chuva/fumaça e luzes pontuais quentes (`OmniLight3D`) no lampião, fogueira e forja.
- **Animação:** Modelos 3D *low-poly* realistas com animações travadas em `10 FPS` (*stepped*) no `AnimationPlayer`.

## 9. Esquema Inicial de Dados

### `data/items/items_db.json`
```json
{
  "item_trigo_semente": {
    "name": "Sementes de Trigo-de-Inverno",
    "type": "seed",
    "description": "Cresce mesmo sob o frio da fronteira. Essencial para alimentar Pedravale.",
    "stack_size": 20,
    "crop_id": "wheat_winter"
  },
  "item_erva_prata": {
    "name": "Raiz de Prata",
    "type": "seed",
    "description": "Erva medicinal usada para preparar bálsamos aos feridos da caravana.",
    "stack_size": 20,
    "crop_id": "silver_herb"
  },
  "flecha_ferro_negro": {
    "name": "Flecha de Ferro Negro",
    "type": "quest_item",
    "description": "Forjada nos fornos de guerra do leste. Carrega a marca de tribos orcs unificadas.",
    "stack_size": 1
  },
  "tabua_carroca": {
    "name": "Madeira Recuperada",
    "type": "resource",
    "description": "Tábuas aproveitáveis para reparos rápidos em Pedravale.",
    "stack_size": 50
  }
}
```

### `data/buildings/buildings_db.json`
```json
{
  "forja_rurik": {
    "name": "Forja de Pedra e Ferro",
    "cost": { "wood": 6, "stone": 10, "iron": 4 },
    "grid_size": [3, 3],
    "scene_path": "res://scenes/buildings/forge_rurik.tscn",
    "benefits": ["repairs_weapons", "smelt_iron", "unlock_tier2_weapons"]
  },
  "palicada_madeira": {
    "name": "Paliçada Defensiva",
    "cost": { "wood": 4, "stone": 0, "iron": 0 },
    "grid_size": [2, 1],
    "scene_path": "res://scenes/buildings/palisade_wall.tscn",
    "benefits": ["blocks_enemies", "village_defense"]
  }
}
```
