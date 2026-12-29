# Arquitetura Técnica — A Estrada de Pedravale

Versão da engine: **Godot `4.8-stable` (`Forward+`)** | GDScript estritamente tipado | Renderização **3D-para-Pixel realista** (`640x360` padrão / `480x270` configurável, filtro `Nearest`, **zero contornos cartoon / outlines**).

## 1. Mapa de Skills (`awesome-gamedev-agent-skills` e pacotes auxiliares)

Roteamento obrigatório via `router` em toda tarefa Godot 4. As skills abaixo ficam instaladas localmente em `.agents/skills/` (ignoradas pelo Git via `.gitignore` e pela Godot via `.agents/.gdignore`):

| Fase / Escopo | Skills do `awesome-gamedev-agent-skills` | Pacotes auxiliares |
| :--- | :--- | :--- |
| **Core Godot (todas as tarefas)** | `router`, `godot-gdscript`, `godot-nodes-scenes`, `godot-signals-groups`, `godot-gdscript-headless-testing` | `superpowers-antigravity` |
| **Fase 2 — Arquitetura, Dados & Autoloads (`#2`)** | `save-systems`, `dialogue-systems`, `rpg`, `survival-crafting`, `godot-resources`, `game-docs` | — |
| **Fase 3 — `PixelViewport` (`#3`)** | `godot-3d-essentials`, `godot-shaders`, `shader-programming`, `game-visuals`, `camera-systems` | — |
| **Fase 3 — Alden & Combate (`#4`)** | `godot-physics`, `physics-tuning`, `godot-animation`, `input-systems`, `game-feel`, `godot-ui-control`, `game-ui-ux` | — |
| **Fase 3 — Mapas 01/02, IA, Grid & Clímax (`#5`–`#7`)** | `level-design`, `game-ai`, `survival-crafting`, `dialogue-systems`, `godot-audio`, `audio-design`, `performance-optimization` | — |
| **Fase 4+ — Assets & Distribuição** | `create-game-assets`, `godot-export`, `steam-publish`, `itch-publish` | `blender-skills`, `agent-sprite-forge` |

> **Lacunas conhecidas do catálogo (registro honesto):** não há skill dedicada para `GPUParticles3D` na Godot (`godot-shaders` cobre apenas shaders de partícula) nem skill específica de persistência Godot além de `save-systems`.

## 2. Grafo de Cenas (Scene Tree)

```mermaid
flowchart TD
    Root["SceneTree Root"]
    Root --> AL["Autoloads (Ordem Fixa)"]
    AL --> GS["GameState"]
    AL --> IM["InventoryManager"]
    AL --> DM["DialogueManager"]
    AL --> MTM["MapTransitionManager"]

    Root --> Scene["Cena Ativa do Mapa"]
    Scene --> PV["PixelViewport (SubViewportContainer Nearest)"]
    PV --> SVP["SubViewport (640x360 ou 480x270)"]
    SVP --> Cam["Camera3D Ortográfica (-35.264, 45) Pixel Snapped"]
    SVP --> Env["WorldEnvironment + DirectionalLight3D Fria + Chuva"]
    SVP --> Map["Mapa Segmentado (estrada_bosque / pedravale)"]
    Map --> Entities["Entidades (Alden, NPCs, Inimigos)"]
    Map --> Grid["GridSystem 1x1m (Construção e Agricultura)"]
    Map --> Props["Coletáveis, Fogueira, Portais e Construções"]
    PV --> Post["PostProcessOverlay (Grading + Bayer, SEM outlines)"]

    Scene --> UI["CanvasLayer (UI Layer)"]
    UI --> HUD["HUD (HP, Vigor, Vontade, Modo, Objetivo)"]
    UI --> DlgUI["DialogueUI (Consome sinais de DialogueManager)"]
```

## 3. Ordem de Autoloads e Contratos de Sinais Tipados

Ordem registrada em `[autoload]` no `project.godot`:

1. **`GameState`** (`res://scripts/core/game_state.gd`)
   - Estado único de atributos (base + pilha de modificadores por `source`), *flags* morais/narrativas, objetivos, estado persistente de Pedravale (construções, cultivos, escombros coletados, encontros derrotados), atmosfera e save/load atômico versionado.
   - Sinais:
     - `stats_changed(stats: Dictionary)`
     - `flag_changed(flag_name: String, value: Variant)`
     - `objective_updated(objective_id: String, status: String)`
     - `village_state_changed()`
     - `atmosphere_changed(atmosphere_id: String)`
     - `game_saved(path: String)`
     - `game_loaded(path: String)`

2. **`InventoryManager`** (`res://scripts/systems/inventory_manager.gd`)
   - Carrega e expõe `items_db.json`, `buildings_db.json` e `crops_db.json`.
   - Gerencia pilhas de itens, consumo atômico por `resource_type` (`wood`, `stone`, `iron`) e equipamentos (`main_hand`, `off_hand`, etc.) aplicando/removendo modificadores em `GameState` com chave `source = "equip:" + slot`.
   - Sinais:
     - `inventory_changed(item_id: String, new_amount: int)`
     - `equipment_changed(slot: String, item_id: String)`
     - `database_loaded(item_count: int)`

3. **`DialogueManager`** (`res://scripts/systems/dialogue_manager.gd`)
   - Interpretador de grafos JSON desacoplado da UI. Suporta nós lineares (`next`), escolhas (`choices`), filtros declarativos por flag (`if_flag`, sem `eval()`), nós roteadores automáticos (`branch_by_flag`), proteção contra recompensa duplicada em diálogos já concluídos e validador de grafo (`validate_graph` / `validate_all_dialogues`).
   - Sinais:
     - `dialogue_started(dialogue_id: String)`
     - `line_presented(speaker: String, text: String, choices: Array[Dictionary], can_continue: bool, is_end: bool)`
     - `dialogue_event_triggered(event_data: Dictionary)`
     - `dialogue_ended(dialogue_id: String)`

4. **`MapTransitionManager`** (`res://scripts/systems/map_transition_manager.gd`)
   - Registro de mapas segmentados (`estrada_bosque`, `pedravale`). Preserva estado via autoloads, grava auto-save opcional em fronteira segura e coordena `pending_spawn_id`.
   - Sinais:
     - `transition_started(from_map: String, to_map: String, spawn_id: String)`
     - `transition_completed(map_id: String, spawn_id: String)`
     - `transition_failed(map_id: String, reason: String)`

## 4. Esquema de Dados JSON e Save Atômico Versionado

### Bases em `data/`
- `data/items/items_db.json` — itens, sementes (`crop_id`), recursos (`resource_type`: `wood`/`stone`/`iron`), consumíveis e equipamentos (`slot`, `modifiers`).
- `data/buildings/buildings_db.json` — estruturas construíveis no `GridSystem` (`cost`, `grid_size`, `scene_path`, `benefits`, `unique`, `morale_bonus`, `build_zone`).
- `data/crops/crops_db.json` — cultivos (`seed_item_id`, `harvest_item_id`, `harvest_amount`, `stage_duration_sec`, `requires_water`, `stages`, `stage_labels`).
- `data/dialogue/*.json` — grafos narrativos (`carroca_intro.json`, `garrick_pedravale.json`, `corwin_chegada.json`).

### Save em disco (`user://save_pedravale.json`)
Seguindo `save-systems`:
- **Somente dados puros** (IDs, números, flags, dicionários/arrays simples — nenhum `Node`, `Resource` ou `var_to_str`).
- **Versão inteira obrigatória (`version: 1`)**: saves com `version > SAVE_VERSION` são recusados com `ERR_FILE_UNRECOGNIZED`; saves antigos passam por `_migrate_save(data)` passo a passo.
- **Escrita atômica segura contra queda:** grava `save_pedravale.json.tmp`, fecha, move o save anterior para `save_pedravale.json.bak` e renomeia `.tmp` → destino.
- **Leitura defensiva:** tenta o arquivo principal e, se corrompido ou ausente, cai para `.bak` usando `JSON.new().parse(...)` (evitando logs espúrios de `JSON.parse_string()`). Todo campo inteiro é convertido com `int(...)` porque JSON desserializa números como `float`.

### Fórmulas de RPG (`rpg`)
- **Dano com defesa por razão (nunca gera imunidade):**
  `dano = maxi(1, roundi(raw_damage * 100.0 / (100.0 + maxf(0.0, defense))))`
- **Pilha de modificadores:** `base + soma(flat)`, depois `*(1 + soma(pct))`, depois `*(produto(1 + more))`. Remoção sempre por `source` (ex.: `"equip:main_hand"`), e redução de `max_hp`/`max_stamina`/`max_morale` apenas faz *clamp* sem curar gratuitamente ao reequipar.

## 5. Economia do Vertical Slice (Zero *Soft-Lock*)

Custos totais obrigatórios para concluir o Vertical Slice:
- `forja_rurik` (`3x3`): **6 madeira, 10 pedra, 4 ferro**
- `palicada_madeira` (`2x1`): **4 madeira, 0 pedra, 0 ferro**
- **Custo total:** **10 madeira, 10 pedra, 4 ferro**

| Fonte | `noble` | `pragmatic` | `grim` |
| :--- | :---: | :---: | :---: |
| `carroca_intro.json` (Maren) | 6 mad / 0 ped / 0 fer + sementes | 6 mad / 0 ped / 0 fer + sementes | 6 mad / 0 ped / 0 fer + sementes |
| `garrick_pedravale.json` | 4 mad / 4 ped / 0 fer (`+10` Vontade) | 6 mad / 4 ped / 0 fer | 4 mad / 4 ped / 0 fer (`-5` Vontade, `rurik_respect_grim`) |
| `rubble_forge_west` (Pedravale) | 0 mad / 3 ped / 2 fer | 0 mad / 3 ped / 2 fer | 0 mad / 3 ped / 2 fer |
| `rubble_forge_east` (Pedravale) | 0 mad / 3 ped / 2 fer | 0 mad / 3 ped / 2 fer | 0 mad / 3 ped / 2 fer |
| **Total disponível** | **10 / 10 / 4** | **12 / 10 / 4** | **10 / 10 / 4** |
| **Sobra após Forja + Paliçada** | **0 / 0 / 0** | **2 / 0 / 0** | **0 / 0 / 0** |

Sementes iniciais entregues em `carroca_intro.json`: `3x item_trigo_semente` e `2x item_erva_prata`.

## 6. Pipeline de Verificação Headless

Toda alteração de scripts, cenas ou dados deve passar pelos 4 portões abaixo:

```bash
godot --headless --path . --import
godot --headless --path . --script .agents/skills/godot-gdscript/assets/check_scripts_compile.gd
python3 .agents/skills/godot-nodes-scenes/scripts/check_godot_project.py . --json
godot --headless --path . --script res://tests/test_runner.gd
```

Nenhum `SCRIPT ERROR`, `ERROR:` ou `Parse Error:` é aceito; o `test_runner.gd` também deve continuar saindo com código `1` quando acionado com `-- --force-fail`.
