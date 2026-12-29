# Regras do Projeto — A Estrada de Pedravale (Godot 4)

## 1. Roteamento Obrigatório de Skills
- Para QUALQUER tarefa na Godot 4 (código, cenas, shaders, sistemas, testes), carregue primeiro a skill `router` do pacote `awesome-gamedev-agent-skills` e siga a skill indicada.
- Para criação de modelos 3D, personagens, cenários modulares, rigging e exportação `.glb`, utilize as skills do pacote `blender-skills` (tendo `docs/references/` como referência visual).
- Para ícones de inventário, retratos de diálogo e elementos 2D em pixel art realista, utilize `agent-sprite-forge`.
- Para planejamento de features, quebra em tarefas e revisão de escopo, siga o fluxo estruturado do `superpowers-antigravity` antes de editar múltiplos arquivos.

## 2. Direção de Arte (Regra de Ouro — Realista, Zero Cartoon)
- **Estilo:** 3D-para-Pixel isométrico de alta fantasia sombria e realista (inspiração: *O Senhor dos Anéis* maduro/melancólico).
- **Proibição Absoluta:** NUNCA usar estética cartoon, chibi, proporções estilizadas, cel-shading ou contornos pretos pesados (`Depth Edge Detection` / outlines DESLIGADOS).
- **Proporções:** Anatomia adulta realista (exceto anões, que devem ser robustos e críveis, nunca caricatos). Escala de personagens pequena/realista em relação às árvores, rochas e construções.
- **Câmera:** 3D Ortográfica fixa em `X: -35.264°`, `Y: 45°`, com *Pixel Snapping* para eliminar tremedeira (*jitter*).
- **Renderização:** `SubViewport` em baixa resolução (`640x360` padrão ou `480x270` para pixel mais marcado) escalado com filtro `Nearest` (nunca Linear).
- **Iluminação e Paleta:** Luz direcional fria/nublada, sombras suaves realistas, névoa discreta, *dithering* Bayer sutil e paleta terrosa dessaturada (lama úmida, ardósia, musgo escuro, madeira gasta, ferro oxidado), contrastando apenas com luzes quentes pontuais (lampião, fogueira, forja).
- **Animações:** Malhas 3D com animação travada em 8–12 FPS (*stepped*) para gerar leitura de pixel art artesanal mantendo iluminação real.

## 3. Arquitetura e Escopo
- **Engine:** Godot 4.3+ (padronizado em `4.8-stable`, `Forward+`) com GDScript estritamente tipado.
- **Mapas:** Segmentados (cenas independentes conectadas por portais/transições), nunca mundo aberto contínuo.
- **Módulos Desacoplados:**
  1. `Core/PixelViewport`: câmera ortográfica, `SubViewport` Nearest, *pixel snapping* e shader de pós-processamento realista.
  2. `Systems/GridSystem`: grade 3D unificada (`1x1m`) compartilhada entre construção de vila e agricultura.
  3. `Systems/RPG`: movimentação em 8 direções, combate direcional, atributos (HP, Vigor, Vontade), inventário e equipamentos.
  4. `Systems/Narrative`: motor de diálogos ramificados via JSON com *flags* morais e eventos de quest.
  5. `Systems/MapTransition`: troca de mapas preservando inventário, *flags* e estado construído de Pedravale.

## 4. Qualidade e Testes
- Sempre execute `godot-gdscript-headless-testing` após criar ou alterar scripts para garantir zero erros de compilação e execução.
- Trabalhe em entregas incrementais e jogáveis; não reescreva vários sistemas complexos de uma só vez.
