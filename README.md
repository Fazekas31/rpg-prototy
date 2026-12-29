# A Estrada de Pedravale

RPG isométrico **3D-para-Pixel realista** de alta fantasia sombria, desenvolvido em **Godot `4.8-stable` (`Forward+`)** com GDScript estritamente tipado.

## Requisitos
- Godot `4.8-stable` (`Forward+`)
- Node.js / `npx` (para instalação local das skills de agente)
- Blender 4.x (somente a partir da Fase 4 — assets `.glb`)

## Estrutura do Projeto
- `AGENTS.md` — regras de skills, direção de arte realista e arquitetura
- `docs/GDD.md` — Game Design Document completo
- `docs/references/` — referências visuais e paleta extraída
- `scenes/` — cenas (`core/`, `maps/`, `entities/`, `buildings/`, `ui/`)
- `scripts/` — código GDScript tipado (`core/`, `systems/`, `entities/`)
- `shaders/` — shaders de pós-processamento (sem contornos cartoon)
- `assets/` — modelos `.glb` e texturas `Nearest` (`models/`, `textures/`)
- `data/` — bases JSON (`dialogue/`, `items/`, `buildings/`, `crops/`)
- `tests/` — suíte de testes headless (`godot-gdscript-headless-testing`)

## Instalação das Skills Externas (isoladas do Git e da Godot)
As skills abaixo ficam fora do controle de versão (`.gitignore`) e ignoradas pelo editor Godot (`.gdignore`):

```bash
npx skills add gamedev-skills/awesome-gamedev-agent-skills -y
npx skills add arjun988/blender-skills -y
npx skills add 0x0funky/agent-sprite-forge -y
npx skills add roundpilot/superpowers-antigravity -y
```

## Testes Headless
```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/test_runner.gd
```

Para confirmar que o runner falha ruidosamente (`exit 1`) diante de falha:
```bash
godot --headless --path . --script res://tests/test_runner.gd -- --force-fail
```
