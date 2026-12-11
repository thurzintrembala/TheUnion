# Features

Registro de cada feature implementada: o que faz, em qual PR/commit entrou e onde mora no código.
Cada feature nova ganha uma seção aqui no mesmo PR em que é implementada.

---

## 1. Movimento em terceira pessoa, rolamento e cobertura

- **PR:** [#1](https://github.com/thurzintrembala/TheUnion/pull/1)
- **Commits:** `5510e00` (base), `0a32087` e `5ee67f1` (não depender do PlayerModule), `82e88f5` (cobertura colada tem prioridade; alvo bloqueado é ignorado)

| O quê | Onde |
| --- | --- |
| Valores ajustáveis (velocidades, câmera, cobertura, poses, teclas) | `src/shared/MovementConfig.luau` |
| Leitura de teclado/mouse/gamepad em ações nomeadas | `src/client/Input.luau` |
| Câmera por cima do ombro, troca de ombro, zoom ao mirar, colisão | `src/client/CameraController.luau` |
| Máquina de estados: andar/correr, rolamento, correr até a cobertura, cobertura, transpor | `src/client/Locomotion.luau` |
| Raycasts da cobertura: achar, validar, bordas, quinas, transpor, caminho livre | `src/client/CoverQuery.luau` |
| Poses procedurais (agachar, espiar, curvado, rolamento) sobre as animações | `src/client/Pose.luau` |
| Retícula, dica de botão e marcador da cobertura alvo | `src/client/Hud.luau` |
| Validação e replicação do estado (atributos no Character) | `src/server/MovementReplication.luau` |
| Campo de testes com coberturas (só no Studio, sem coberturas marcadas) | `src/server/DevCoverCourse.luau` |

Coberturas são marcadas com a tag `Cover` (CollectionService). Controles no `README.md`.

## 2. Marcador de cobertura em "U" no chão

- **PR:** [#1](https://github.com/thurzintrembala/TheUnion/pull/1)
- **Commit:** `41c2051`

O marcador da cobertura alvo deixou de ser um chevron flutuante. Agora é um "U" laranja
apoiado no chão, junto à face da cobertura: base horizontal e hastes curtas levemente
abertas para fora. O tamanho é em studs, então ele diminui com a distância.

| O quê | Onde |
| --- | --- |
| Desenho do "U" (base + hastes, ângulo de abertura, cor, tamanho) | `src/client/Hud.luau` (`MARKER_*` e `Hud.start`) |
| Posição no chão, logo à frente da face da cobertura | `src/client/Locomotion.luau` (`step`, chamada de `Hud.setTarget`) |

## 3. Modelo humano padrão (avatares pessoais bloqueados)

- **PR:** [#2](https://github.com/thurzintrembala/TheUnion/pull/2) · branch `claude/project-thread-5chvts`

Todo jogador nasce com o mesmo corpo humano R15, sem acessórios, roupas ou pacotes de
corpo do avatar pessoal. O carregamento automático do Roblox é desligado
(`Players.CharacterAutoLoads = false`) e o servidor carrega o personagem com uma
`HumanoidDescription` fixa, também ao renascer. Os bonecos de treino usam o mesmo corpo.

O R15 gerado assim usa juntas `AnimationConstraint` (o padrão novo do Roblox), e não
`Motor6D`. As poses procedurais passaram a ler as juntas pelos dois tipos, então agachar,
espiar e rolar continuam funcionando.

| O quê | Onde |
| --- | --- |
| Cores do corpo, proporções, tempo para renascer | `src/shared/CharacterConfig.luau` |
| Descrição fixa, carregar/renascer o jogador, `createModel` para bonecos | `src/server/StandardCharacter.luau` |
| Inicialização (antes da replicação de movimento) | `src/server/init.server.luau` |
| Juntas do R15 como Motor6D **ou** AnimationConstraint (o R15 novo do Roblox) | `src/client/RigJoints.luau` |
| Poses de cobertura/rolamento passam a funcionar com AnimationConstraint | `src/client/Pose.luau` (`findMotor`, `apply`) |
