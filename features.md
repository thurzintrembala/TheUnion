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

## 4. Inventário e equipamentos

- **PR:** [#3](https://github.com/thurzintrembala/TheUnion/pull/3) · branch `claude/project-thread-5chvts-inventario`

Inventário autoritativo no servidor, com 7 peças vestíveis (máscara/capacete, colete,
mochila, luvas, coldre, calças, botas), duas armas principais e uma secundária. Existe um
único conjunto ("Vigília") e três armas (fuzil, escopeta, pistola), que todo jogador recebe
já equipados. Itens desequipados vão para a mochila. Menu na tecla **I** (Select no gamepad).

| O quê | Onde |
| --- | --- |
| Slots, nomes dos slots, tecla do menu, capacidade da mochila | `src/shared/InventoryConfig.luau` |
| Catálogo de itens (conjunto Vigília + 3 armas) e equipamento inicial | `src/shared/Items.luau` |
| Estado no servidor, equipar/desequipar/trocar, validação do remote, `onChanged` | `src/server/Inventory.luau` |
| Leitura do estado no cliente (JSON no atributo `TU_Inventory`) e pedidos | `src/client/InventoryState.luau` |
| Menu (equipamento, armas, mochila) | `src/client/InventoryMenu.luau` |
| Construtores de UI reutilizados por menu/HUD/miras | `src/client/Ui.luau` |
| `Input.bind` (teclas extras por sistema) | `src/client/Input.luau` |
| `CameraController.setCursorFree` (cursor livre com menu aberto) | `src/client/CameraController.luau` |

## 5. Equipamentos visíveis no personagem

- **PR:** [#4](https://github.com/thurzintrembala/TheUnion/pull/4) · branch `claude/project-thread-5chvts-visual-equipamentos`

Cada peça equipada aparece no corpo: meia-máscara e faixa na cabeça, colete com placas e
bolsos, mochila com faixa laranja, luvas, coldre na coxa direita, calças com joelheiras e
botas. São Parts simples soldadas ao R15 (sem malhas ou texturas externas), sem colisão,
sem massa e fora de raycasts, então tiros e coberturas acertam o corpo. Desequipar no
menu tira a peça na hora.

| O quê | Onde |
| --- | --- |
| Formato, cor e posição de cada peça por slot (`VISUALS`), `GearVisuals.apply` | `src/server/GearVisuals.luau` |
| Inicialização | `src/server/init.server.luau` |

## 6. Stats: vida, escudo, crítico e dano

- **PR:** [#5](https://github.com/thurzintrembala/TheUnion/pull/5) · branch `claude/project-thread-5chvts-stats`

Cada peça vestível soma atributos ao personagem (as armas terão efeitos próprios). O escudo
é a principal defesa: o dano consome o escudo primeiro e só depois a vida. Com o conjunto
Vigília completo o personagem fica com **33.000 de escudo e 3.000 de vida**, 20% de chance
de crítico e +55% de dano crítico. A regeneração automática de vida do Roblox é desligada.
O menu de inventário mostra o que cada peça soma e o total em "Atributos".

| O quê | Onde |
| --- | --- |
| Lista de stats, valores base, nomes, formatação, atributos usados | `src/shared/StatsConfig.luau` |
| Stats de cada peça do conjunto (campo `stats`) | `src/shared/Items.luau` |
| Escudo/vida de qualquer modelo: `apply` (escudo antes da vida), `setMax`, `restore` | `src/server/Damageable.luau` |
| Soma por jogador, atributos `TU_Stat_*`, vida/escudo máximos no personagem | `src/server/PlayerStats.luau` |
| Stats no menu (por item e total) | `src/client/StatsPanel.luau` |

## 7. Armas e combate: fuzil, escopeta e pistola

- **PR:** [#6](https://github.com/thurzintrembala/TheUnion/pull/6) · branch `claude/project-thread-5chvts-combate`

Três armas: fuzil de assalto (automático, 30 balas), escopeta (9 projéteis por disparo,
7 cartuchos) e pistola (semiautomática, reserva infinita). Personagens são "esponjas de
bala": o dano é alto e o escudo dos alvos também. Mirar dá um zoom leve (FOV por arma),
diminui a dispersão e a velocidade. Rolar dispensa a mira até o botão ser apertado de
novo. Atirar da cobertura sem mirar é atirar às cegas, com dispersão bem maior; atirar
interrompe a corrida e vira o personagem para a mira. O coice sobe a câmera e ela volta
sozinha quando o jogador para de atirar. A arma na mão aparece na mão direita; as outras
ficam nas costas e no coldre.

Limitação conhecida: a pose dos braços é procedural e aproximada. A arma aponta para onde
a câmera olha, mas a mão esquerda ainda não chega ao guarda-mão (fica perto da mão direita).
Ajustes em `WeaponPose.luau` (`RIGHT_YAW`, `WRIST_YAW`, `LEFT_YAW`, `LEFT_ELBOW`).

O cliente faz o raycast (câmera -> ponto mirado -> arma -> alvo, então coberturas no meio
bloqueiam) e o servidor valida arma, cadência, pente, origem, distância e linha de visão,
calcula o dano (queda por distância, cabeça, crítico e stats) e aplica com `Damageable`.
Só bonecos/NPCs recebem dano por enquanto (sem PvP).

| O quê | Onde |
| --- | --- |
| Números de cada arma (dano, rpm, pente, recarga, dispersão, alcance, queda, coice, zoom) | `src/shared/WeaponConfig.luau` |
| Teclas, remotes, atributos, tolerâncias da validação | `src/shared/CombatConfig.luau` |
| Arma ativa, munição, recarga, validação dos acertos e cálculo do dano | `src/server/Combat.luau` |
| Modelos das armas em Parts, arma na mão / nas costas / no coldre | `src/server/WeaponVisuals.luau` |
| Disparo, dispersão, recarga, troca, coice, eventos `onShot`/`onHitConfirm` | `src/client/CombatClient.luau` |
| Traçantes, clarão do cano e impacto | `src/client/WeaponEffects.luau` |
| Braços segurando a arma (baixa / mirando, acompanha a câmera; Motor6D ou AnimationConstraint) | `src/client/WeaponPose.luau` |
| Rolar dispensa a mira; atirar cancela a corrida; consultas de estado | `src/client/Locomotion.luau` (`aimBlocked`, `firing`, `Locomotion.get*`) |
| Zoom da mira por arma, coice que volta sozinho, inclinação da câmera | `src/client/CameraController.luau` (`setAimFieldOfView`, `addRecoil`, `getPitch`) |
| Câmera de mira um pouco mais afastada (a cabeça não tapa a mira) | `src/shared/MovementConfig.luau` (`AimShoulderOffset`, `AimDistance`) |
| Controles | `README.md` |

## 8. Miras por arma e marcadores de acerto

- **PR:** [#7](https://github.com/thurzintrembala/TheUnion/pull/7) · branch `claude/project-thread-5chvts-miras`

Cada classe de arma tem a sua mira, e a abertura acompanha a dispersão real (mirar fecha,
andar e atirar às cegas da cobertura abrem, cada disparo do fuzil e da pistola abre um
pouco). A mira fica vermelha sobre um alvo e apagada durante a recarga.

- **Fuzil:** traços à esquerda, à direita e embaixo (sem ponto central e sem o de cima).
- **Escopeta:** um círculo do tamanho do cone de dispersão.
- **Pistola:** duas linhas verticais separadas que abrem levemente em cima.

Marcadores de acerto: um "x" no ponto exato de cada projétil que acertou (na escopeta, um
por bago dentro do círculo), traços diagonais em volta da mira (amarelos no crítico, azuis
ao quebrar o escudo, vermelhos ao abater) e números de dano subindo do alvo.

| O quê | Onde |
| --- | --- |
| Desenho das três miras, abertura pela dispersão, cor sobre alvo | `src/client/Crosshair.luau` |
| "x" por projétil, traços em volta da mira, números de dano | `src/client/HitMarkers.luau` |
| Eventos usados (`onShot`, `onHitConfirm`, `getSpread`) | `src/client/CombatClient.luau` |

## 9. Campo de tiro com bonecos-alvo

- **PR:** [#8](https://github.com/thurzintrembala/TheUnion/pull/8) · branch `claude/project-thread-5chvts-campo-de-tiro`

Circuito de tiro criado em tempo de execução no Studio (não é salvo no place), ao lado do
campo de coberturas, a uns 70 studs do spawn na direção +X. Tem uma linha de tiro com três
coberturas baixas e uma alta (para atirar mirando, às cegas e espiando pela quina), e
12 bonecos parados em 20, 40 e 65 studs, alguns atrás de muretas. Os bonecos não atiram
nem se movem.

| Tipo | Escudo | Vida | Visual |
| --- | --- | --- | --- |
| Recruta | 45.000 | 6.000 | sem equipamento |
| Soldado | 110.000 | 12.000 | sem equipamento |
| Veterano | 220.000 | 24.000 | conjunto completo |
| Elite | 400.000 | 40.000 | conjunto completo |

Sem levar dano por 6 s, o boneco volta a ficar cheio; abatido, volta em 3 s. O placar ao
lado da linha de tiro (e o Output) mostra o **TTK**: tempo do primeiro acerto até o abate,
com o tipo de boneco e as armas usadas. Cada boneco tem barra de escudo (segmentada) sobre a
barra de vida, os números atuais e o TTK ao ser abatido.

| O quê | Onde |
| --- | --- |
| Tipos de boneco (escudo, vida, visual), tempos, posição do campo, liga/desliga | `src/shared/RangeConfig.luau` |
| Montagem do circuito, bonecos, reinício, placar de TTK | `src/server/DevShootingRange.luau` |
| Barras de escudo/vida e TTK sobre os bonecos | `src/client/TargetBars.luau` |
| Inicialização (depois do campo de coberturas) | `src/server/init.server.luau` |

## 10. HUD de combate

- **PR:** [#9](https://github.com/thurzintrembala/TheUnion/pull/9) · branch `claude/project-thread-5chvts-hud`

HUD no estilo dos looter-shooters táticos, feito só com Frames (sem imagens externas):

- **Canto inferior esquerdo:** nome do jogador, escudo (barra azul-clara segmentada em 6)
  por cima da vida (barra vermelha fina), com os valores ao lado.
- **Canto inferior direito:** munição da arma na mão (pente grande, reserva ao lado, ∞ na
  pistola; o pente fica vermelho com 25% ou menos), nome da arma, barra de recarga e um
  mini menu com a silhueta das três armas equipadas e a tecla de cada uma. A arma na mão
  fica destacada em laranja; as outras ficam apagadas, com a munição de cada uma.

As silhuetas são desenhadas a partir dos mesmos blocos do modelo 3D, que saíram de
`WeaponVisuals` para um módulo compartilhado.

| O quê | Onde |
| --- | --- |
| Painel de escudo/vida, painel de munição, mini menu das armas, silhuetas | `src/client/CombatHud.luau` |
| Blocos de cada arma (modelo 3D e silhueta) | `src/shared/WeaponShapes.luau` |
| Modelo 3D passa a ler os blocos de `WeaponShapes` | `src/server/WeaponVisuals.luau` |

## 11. Marcador de cobertura: trocar de cobertura, contornar quina, sem contorno

- **PR:** [#11](https://github.com/thurzintrembala/TheUnion/pull/11) · branch `claude/project-thread-5chvts-marcador`

Polimento do marcador em "U" (feature 2):

- **Trocar de cobertura:** encostado numa cobertura, o raio da câmera ignorava as outras
  porque batia primeiro na própria parede. Agora ele atravessa a cobertura atual (até
  ~3,5 studs do personagem) e o teste de caminho sai um pouco afastado da parede, então o
  marcador aparece na cobertura mirada e "segurar Espaço" leva até ela.
- **Contornar quina:** na borda, empurrando para fora, o marcador aparece no ponto onde o
  personagem vai parar do outro lado da quina.
- **Sem contorno preto:** as linhas do "U" não têm mais o `UIStroke`.

| O quê | Onde |
| --- | --- |
| Raio da câmera que atravessa a cobertura atual (`skipRadius`) | `src/client/CoverQuery.luau` (`fromCamera`) |
| Alvo na cobertura (origem do caminho afastada da parede) e marcador da quina | `src/client/Locomotion.luau` (`refreshTarget`, `step`, `cornerTarget`) |
| Linhas do "U" sem contorno | `src/client/Hud.luau` (`Hud.start`) |

## 12. Recuo leve e abertura da mira a cada disparo

- **PR:** [#12](https://github.com/thurzintrembala/TheUnion/pull/12) · branch `claude/project-thread-5chvts-recuo`

Cada disparo abre um pouco a mira (imprecisão) e ela começa a fechar logo em seguida, de
forma exponencial e suave. Nas armas automáticas a mira "pulsa" a cada tiro, abrindo antes
de fechar tudo. A abertura desenhada é a mesma dispersão usada nos projéteis, e a mira é
atualizada no mesmo quadro do disparo (logo depois do combate), então fica sincronizada.
O recuo da câmera ficou mais leve e continua voltando sozinho ao parar de atirar.

| O quê | Onde |
| --- | --- |
| Abertura por disparo, velocidade de fechamento, recuo de cada arma | `src/shared/WeaponConfig.luau` (`bloomPerShot`, `bloomMax`, `bloomRecovery`, `recoil`) |
| Fechamento exponencial da abertura (`bloom`) | `src/client/CombatClient.luau` (`step`) |
| Mira suavizada (abre rápido, fecha junto) e atualizada depois do combate | `src/client/Crosshair.luau` (`shownRadius`, `BindToRenderStep`) |

## 13. HUD presa ao ombro, pequena e minimalista

- **PR:** [#13](https://github.com/thurzintrembala/TheUnion/pull/13) · branch `claude/project-thread-5chvts-hud-ombro`

A HUD de combate saiu dos cantos da tela e passou a acompanhar o personagem: fica ao lado
do ombro em que a câmera está (troca de lado junto com o ombro, tecla Q), na altura do
peito, abaixo da mira, seguindo o movimento com suavização. Ficou com ~130 × 46 px:

- escudo (barra fina segmentada) por cima da vida (linha vermelha);
- munição do pente e da reserva (∞ na pistola), barra de recarga;
- silhuetas pequenas das três armas, com a da mão em laranja.

Sem nome do jogador e sem números de escudo/vida, para ficar limpa.

| O quê | Onde |
| --- | --- |
| Layout compacto, posição presa ao ombro (`SIDE_OFFSET`, `UP_OFFSET`, `GAP`, `FOLLOW`) | `src/client/CombatHud.luau` (`placePanel`, `build`) |

## 14. Informações dos inimigos só na mira, sem poluir a tela

- **PR:** [#14](https://github.com/thurzintrembala/TheUnion/pull/14) · branch `claude/project-thread-5chvts-info-inimigos`

As barras sobre os bonecos (feature 9) ficaram menores e só aparecem quando importam:

- **Na mira:** o alvo sob a mira mostra nome, escudo segmentado sobre a vida e os valores.
  Ao tirar a mira, começa a esmaecer quase na hora e some em menos de 0,8 s.
- **Vizinhos fora de foco:** com um alvo na mira, os outros visíveis perto dele na tela
  aparecem esmaecidos (30%) e menores, só com as barras.
- **Atrás de parede:** sem linha de visão da câmera (cabeça e tronco), nada aparece. Se o
  alvo observado some atrás de uma parede, a informação vai ficando transparente e some em
  ~0,6 s (sempre menos de 1 s).
- Ao abater, o TTK continua aparecendo por alguns segundos no alvo que estava na mira.

| O quê | Onde |
| --- | --- |
| Foco pela mira, linha de visão, vizinhos, transições (`LINGER`, `NEIGHBOR_*`, `FADE_*`) | `src/client/TargetBars.luau` (`step`, `focusedTarget`, `hasLineOfSight`) |

## 15. Marcador de cobertura fluido, com linha de ligação

- **PR:** [#15](https://github.com/thurzintrembala/TheUnion/pull/15) · branch `claude/project-thread-5chvts-marcador-fluido`

O marcador em "U" não salta mais entre posições exatas: ele corre suavemente pela
cobertura sugerida conforme o mouse se move.

- O alvo é recalculado 30 vezes por segundo (antes 10) e o marcador desliza até ele com
  suavização exponencial. Saltos grandes (outra cobertura longe) e o primeiro aparecimento
  vão direto, sem atravessar o mapa.
- Perdas breves do alvo (até 0,12 s) não fazem o marcador piscar; ele aparece e some com
  um fade curto.
- Uma linha de 1 px, laranja e translúcida, sai do centro do personagem e liga na base do
  marcador, mais apagada perto do personagem. É só um detalhe visual.

| O quê | Onde |
| --- | --- |
| Suavização, fade e linha de ligação (`GLIDE`, `SNAP_DISTANCE`, `FADE`, `LOST_GRACE`, `LINK_*`) | `src/client/Hud.luau` (`render`, `drawLink`, `setTarget`) |
| Frequência de atualização do alvo e da quina, origem da linha | `src/client/Locomotion.luau` (`step`) |

## 16. Inventário abre também com B (tecla I bloqueada no Studio)

- **PR:** [#16](https://github.com/thurzintrembala/TheUnion/pull/16) · branch `claude/project-thread-azyrxb-inventario-tecla`

O inventário não abria no play do Studio: o Roblox Studio consome as teclas I e O antes
de chegarem ao jogo (o `InputBegan` nem dispara; outras letras chegam normalmente). O
código do menu estava correto. Agora B também abre e fecha o menu, junto com I (que segue
valendo no cliente do Roblox) e o botão Select do gamepad. A dica do menu mostra as duas teclas.

| O quê | Onde |
| --- | --- |
| Teclas do menu (`ToggleKeys`) | `src/shared/InventoryConfig.luau` |
| Texto de ajuda do menu | `src/client/InventoryMenu.luau` (`start`) |

## 17. Peso na movimentação

- **PR:** [#17](https://github.com/thurzintrembala/TheUnion/pull/17) · branch `claude/project-thread-8lmtqu-peso-movimento`

O personagem deixou de mudar de velocidade na hora. Agora acelera e freia com aceleração
constante: do repouso ao trote em ~0,33 s, do trote à corrida em ~0,55 s, e para em ~0,3 s
ao soltar o direcional. Inverter a direção precisa frear até parar antes de voltar
(~0,65 s), e trocar de direção correndo faz uma curva em vez de um giro seco. O corpo vira
mais devagar (mais ainda correndo). Ao sair do rolamento ou de uma transposição, mantém o
embalo. Na cobertura, o deslize lateral também acelera e para de forma suave.

| O quê | Onde |
| --- | --- |
| Acelerações e giro (`Acceleration`, `SprintAcceleration`, `Deceleration`, `CoverAcceleration`, `TurnSpeed`) | `src/shared/MovementConfig.luau` (`Movement`) |
| Velocidade com peso (`moveVel`), embalo ao voltar a andar, deslize na cobertura (`coverSlide`) | `src/client/Locomotion.luau` (`updateDefault`, `setState`, `updateCover`) |

## 18. Agachado de verdade atrás da cobertura baixa

- **PR:** [#18](https://github.com/thurzintrembala/TheUnion/pull/18) · branch `claude/project-thread-8lmtqu-pose-cobertura`

Na cobertura baixa o personagem deixava cabeça e ombros acima da mureta. Agora ele faz um
agachamento fundo (quadril mais baixo, joelhos mais dobrados, pés no chão) e curva o tronco
para a frente pela cintura, com a cabeça compensando parte da curvatura. Numa mureta de
3 studs, o topo da cabeça fica ~0,1 stud abaixo da borda. Ao mirar, ele sobe só o
necessário (`AimCrouch`) para atirar por cima. Os braços da arma compensam a inclinação do
tronco, então a arma continua apontando para a mira.

| O quê | Onde |
| --- | --- |
| Agachamento e curvatura (`CrouchDrop`, `HipBend`, `KneeBend`, `CrouchHunch`, `CrouchHeadUp`, `AimCrouch`) | `src/shared/MovementConfig.luau` (`Pose`) |
| Juntas da cintura e do pescoço, `Pose.getTorsoPitch` | `src/client/Pose.luau` (`updateRig`) |
| Braços compensam a inclinação do tronco | `src/client/WeaponPose.luau` (`update`) |

## 19. Tiros da cobertura saem para onde a mira aponta

- **PR:** [#19](https://github.com/thurzintrembala/TheUnion/pull/19) · branch `claude/project-thread-8lmtqu-tiros-cobertura`

Na cobertura, a origem do disparo ficava sempre no centro do corpo, atrás da parede. Ao
espiar pela quina (ou com a câmera vendo por cima da mureta), o raio da arma batia na
própria cobertura e o tiro não ia para onde a mira apontava. Agora, só na cobertura:

- o raio da câmera atravessa a cobertura colada ao personagem (até 4 studs) para achar o
  ponto mirado;
- a origem do disparo é a primeira de uma lista (corpo, deslocada para o lado do ombro da
  câmera, para cima, ou as duas) cujo raio até o ponto mirado não bate na própria
  cobertura. Uma origem só vale se não houver parede entre ela e o corpo, então não dá para
  atirar através da cobertura, e fica dentro da tolerância do servidor.

| O quê | Onde |
| --- | --- |
| Origens candidatas (`ORIGIN_OFFSETS`), raio "da própria cobertura" (`SELF_COVER_RADIUS`) | `src/client/CombatClient.luau` |
| Escolha da origem e raio da câmera que atravessa a cobertura | `src/client/CombatClient.luau` (`fire`) |

## 20. Contornar a quina sem sair da cobertura

- **PR:** [#20](https://github.com/thurzintrembala/TheUnion/pull/20) · branch `claude/project-thread-8lmtqu-trocar-lado-cobertura`

Ao contornar a quina (trocar de face), o personagem chegava na nova face e saía da
cobertura na hora. Eram duas causas:

- **Tecla segurada:** a direção que levava ao longo da parede passa a apontar para longe
  da nova face e contava como "segurar para trás". Agora sair segurando para trás só vale
  depois que essa direção é solta uma vez desde a entrada na cobertura.
- **Ponta da face:** num muro fino o ponto escolhido ficava colado na quina e o personagem
  chegava um pouco além da face, perdendo o contato. O ponto agora fica até 1 stud depois
  da quina, sem passar do meio da face; e, se o contato falha por pouco, ele procura a face
  logo ao lado (até 1,2 stud) e puxa o personagem de volta antes de desistir.

| O quê | Onde |
| --- | --- |
| Ponto afastado da quina (varredura da face lateral) | `src/client/CoverQuery.luau` (`aroundCorner`) |
| Sair só depois de soltar a direção (`exitArmed`), puxar de volta para a face (`nudge`) | `src/client/Locomotion.luau` (`enterCover`, `updateCover`) |

## 21. Rolamento em mergulho, mais longo e mais lento

- **PR:** [#21](https://github.com/thurzintrembala/TheUnion/pull/21) · branch `claude/project-thread-8lmtqu-rolamento`

O rolamento virou um mergulho: o personagem salta baixo para a frente com o corpo indo
para a horizontal e as pernas esticadas, cai rolando encolhido e levanta ainda agachado.
Alcança ~13–14 studs (antes 8,5) e dura 0,85 s (antes 0,55 s), com recarga de 1,15 s.
Sai em impulso e desacelera até levantar; ao terminar, mantém o embalo (feature 17).

| O quê | Onde |
| --- | --- |
| Duração, distância, recarga, fases (`DiveEnd`, `RollEnd`, `DiveLift`) | `src/shared/MovementConfig.luau` (`Roll`) |
| Pose em três fases (mergulho, cambalhota, levantar) | `src/client/Pose.luau` (`updateRig`) |
| Velocidade ao longo do rolamento | `src/client/Locomotion.luau` (`updateRoll`) |

## 22. Transpor obstáculos mais altos, com animação nova

- **PR:** [#22](https://github.com/thurzintrembala/TheUnion/pull/22) · branch `claude/project-thread-8lmtqu-transpor`

Antes só dava para transpor coberturas baixas, num arco simples. Agora, encostado numa
cobertura e empurrando contra ela, Espaço transpõe qualquer obstáculo de até **6,2 studs**
(o personagem tem ~5,2) e até 4 studs de espessura. Acima disso (muros de 8) segue sem
transpor. A dica "[Espaço] Transpor" só aparece quando dá.

- **Até 3,6 studs, salto apoiado (0,6 s):** tronco à frente, mão no topo, pernas encolhidas
  passando de lado e aterrissagem agachada.
- **De 3,6 a 6,2 studs, escalada (1,1 s):** braços esticados ao topo, pernas empurrando a
  parede, corpo curvado passando agachado por cima e queda amortecida do outro lado.

A trajetória é uma curva suave (Catmull-Rom) por pontos-chave colados à parede, ao topo e
à borda de lá. Durante a transposição o corpo fica num grupo de colisão que não colide com o
cenário (sem tremer nem ser empurrado). Os outros jogadores veem a mesma animação (início e
altura replicados). O campo de testes ganhou dois muros para isso (4,5 e 6 studs).

| O quê | Onde |
| --- | --- |
| Altura máxima, limite salto/escalada, durações, grupo de colisão | `src/shared/MovementConfig.luau` (`Cover.VaultMaxHeight`, `MantleHeight`, `VaultDuration`, `MantleDuration`, `VaultCollisionGroup`, atributos `VaultStart`/`VaultHeight`) |
| Plano da transposição (altura, espessura, topo livre, aterrissagem), duração | `src/client/CoverQuery.luau` (`planVault`, `vaultDuration`) |
| Trajetória por pontos-chave, colisão desligada, dica, replicação | `src/client/Locomotion.luau` (`vaultKeys`, `samplePath`, `updateVault`, `startVault`, `hintText`) |
| Pose do salto e da escalada | `src/client/Pose.luau` (`updateRig`, `getVaultReach`) |
| Braços esticados ao topo | `src/client/WeaponPose.luau` (`REACH_UP`) |
| Grupo de colisão, atributos de início e altura | `src/server/MovementReplication.luau` |
| Muros de teste `VaultWall_Mid` (4,5) e `VaultWall_Tall` (6) | `src/server/DevCoverCourse.luau` |

## 23. Caixa de munição

- **PR:** [#23](https://github.com/thurzintrembala/TheUnion/pull/23) · branch `claude/project-thread-8lmtqu-caixa-municao`

Caixa que repõe o estoque (reserva) de munição de todas as armas equipadas: chegue perto
e segure **E** (X no gamepad) por 0,5 s. O pente não muda; depois é só recarregar. Uso
ilimitado, com 1 s de intervalo por jogador. Qualquer Part ou Model com a tag
`TU_AmmoCrate` vira uma caixa, então dá para colocá-las no mapa direto no Studio. Os campos
de teste ganharam uma caixa cada (perto do início e ao lado da linha de tiro), feita de
Parts: caixa verde-oliva com faixa amarela e cartuchos na tampa.

| O quê | Onde |
| --- | --- |
| Tag, textos, tecla, tempo de segurar, distância, intervalo | `src/shared/CombatConfig.luau` (`AmmoCrate`) |
| Prompt nas caixas marcadas, modelo da caixa (`AmmoCrate.build`) | `src/server/AmmoCrate.luau` |
| Repor a reserva no servidor (`Combat.refillReserve`) | `src/server/Combat.luau` |
| Inicialização | `src/server/init.server.luau` |
| Caixas nos campos de teste | `src/server/DevCoverCourse.luau`, `src/server/DevShootingRange.luau` |

## 24. Escopeta: recarga cartucho a cartucho e cartuchos acima da mira

- **PR:** [#24](https://github.com/thurzintrembala/TheUnion/pull/24) · branch `claude/project-thread-8lmtqu-recarga-escopeta`

A escopeta (bombeamento) recarrega um cartucho por vez: 0,3 s para começar e 0,48 s por
cartucho (pente vazio em ~3,7 s). Atirar com pelo menos um cartucho no pente interrompe a
recarga, e é só apertar R de novo para continuar de onde parou. O servidor recebe um pedido
por cartucho e confere o ritmo.

Acima da mira aparece uma silhueta por cartucho do pente (casco vermelho com base de
latão). A cada disparo um cartucho fica transparente (só o contorno) e a cada cartucho
colocado ele volta a se preencher de cor, com um pequeno pulo. O indicador sobe e desce
junto com a abertura da mira.

| O quê | Onde |
| --- | --- |
| `shellReload`, `reloadStart`, `shellTime`, `roundIndicator` da escopeta | `src/shared/WeaponConfig.luau` |
| Recarga cartucho a cartucho, interromper atirando (`loadShell`, `nextShellAt`) | `src/client/CombatClient.luau` (`reload`, `step`) |
| Um cartucho por pedido, no ritmo da arma (`lastShell`) | `src/server/Combat.luau` (`onReload`) |
| Silhuetas dos cartuchos, animações de apagar/preencher | `src/client/RoundIndicator.luau` |
| Raio desenhado da mira (`getShownRadius`) | `src/client/Crosshair.luau` |
| Inicialização | `src/client/init.client.luau` |

## 25. Novos atributos (stats)

- **PR:** [#25](https://github.com/thurzintrembala/TheUnion/pull/25) · branch `claude/project-thread-8lmtqu-novos-stats`

Nove atributos novos, já com efeito no jogo. O conjunto Vigília não ganhou nenhum deles
(continua igual); eles ficam prontos para itens futuros (campo `stats` em `Items.luau`).
O painel "Atributos" do inventário mostra todos, numa lista compacta e rolável.

| Atributo | Efeito | Limite |
| --- | --- | --- |
| Regeneração de escudo | escudo por segundo, após 3 s sem levar dano | — |
| Regeneração de vida | vida por segundo, após 3 s sem levar dano | — |
| Dano ao escudo | +% de dano em alvos que ainda têm escudo | — |
| Dano à vida | +% de dano em alvos sem escudo | — |
| Cadência | +% de disparos por minuto (cliente e validação do servidor) | 60% |
| Velocidade de recarga | recarga mais rápida, também a cartucho a cartucho | 100% |
| Precisão | −% de dispersão | 70% |
| Estabilidade | −% de coice da câmera | 80% |
| Velocidade de movimento | +% em andar, correr, mirar andando e na cobertura | 35% |

| O quê | Onde |
| --- | --- |
| Lista, valores base, nomes, limites (`Max`), `RegenDelay`, formato "/s", `StatsConfig.read` | `src/shared/StatsConfig.luau` |
| Limites na soma, regeneração de vida e escudo | `src/server/PlayerStats.luau` (`compute`, `regen`) |
| Cadência, recarga e dano ao escudo/vida no servidor | `src/server/Combat.luau` (`onFire`, `onReload`) |
| Cadência, recarga, precisão e estabilidade no cliente | `src/client/CombatClient.luau` (`getSpread`, `reloadFactor`, `shotInterval`, `fire`) |
| Velocidade de movimento (`speedFactor`) | `src/client/Locomotion.luau` |
| Painel compacto e rolável | `src/client/StatsPanel.luau` |

## 26. Direção fluida ao trocar de direção (sem deslizar de lado)

- **PR:** [#26](https://github.com/thurzintrembala/TheUnion/pull/26) · branch `claude/project-thread-j64h0d-direcao-fluida`

Ao passar de uma direção para outra (ex.: A e depois W + A), a velocidade virava antes do
corpo e o personagem deslizava de lado enquanto a animação ainda girava. Agora, sem mirar,
o movimento segue um **rumo**: o rumo gira suavemente até a direção pedida e a velocidade
vai sempre para onde o corpo olha, então direção e animação ficam juntas (diferença medida
de 0° a <1° durante as curvas). Curvas fechadas perdem um pouco de velocidade; inverter a
direção (mais de 135°) continua freando antes de virar, e parado o corpo gira no lugar mais
rápido. Mirando ou atirando nada muda: o corpo olha para a mira e anda em qualquer direção.

| O quê | Onde |
| --- | --- |
| Giro mínimo, perda de velocidade na curva, ângulo/velocidade de inversão (`MinTurnRate`, `TurnSlowdown`, `ReverseAngle`, `ReverseSpeed`) | `src/shared/MovementConfig.luau` (`Movement`) |
| Movimento por rumo (sem mirar) e strafe (mirando) | `src/client/Locomotion.luau` (`updateDefault`) |

## 27. Cartuchos da escopeta em contorno ao redor da mira

- **PR:** [#27](https://github.com/thurzintrembala/TheUnion/pull/27) · branch `claude/project-thread-j64h0d-cartuchos-contorno`

Os cartuchos da escopeta (feature 24) deixaram de ser uma linha reta acima da mira. Agora
formam um arco colado à parte de cima do círculo, cada cartucho apontando para fora como
num tambor. O arco acompanha a abertura da mira (fica sempre a 5 px da borda) e o espaço
entre os cartuchos é fixo em pixels; com a mira muito fechada o arco é limitado a 200°. O
"pulo" ao entrar um cartucho agora é para fora, na direção do raio.

| O quê | Onde |
| --- | --- |
| Arco ao redor da mira, orientação radial, pulo para fora (`OUTSIDE`, `MAX_ARC`, `POP`, `POP_DECAY`) | `src/client/RoundIndicator.luau` (`layout`, `setLoaded`) |

## 28. Raridade das armas, rolagens e menu de testes

- **PR:** [#28](https://github.com/thurzintrembala/TheUnion/pull/28) · branch `claude/project-thread-j64h0d-raridade`

Cada arma que o jogador tem passou a ser uma cópia única, com uma **rolagem** sorteada ao
cair: raridade, dano e stats. Gradiente: branco (Comum), verde (Incomum), azul (Rara),
roxo (Épica), laranja (Lendária) e vermelho (Única).

| Raridade | Slots de stat | Dano (sobre a base da classe) | Teto dos stats | Efeito |
| --- | --- | --- | --- | --- |
| Branca | 0 | 76,5–85% | 60% | — |
| Verde | 1 | 82,8–92% | 70% | — |
| Azul | 2 | 90–100% | 85% | — |
| Roxa | 2 | 95,4–106% | 92% | sorteado (qualquer modelo) |
| Laranja | 2 | 100,8–112% | 100% | do modelo |
| Vermelha | 3 fixos do modelo | 103,5–115% | faixa do modelo | mecânica do modelo |

- **Stats globais:** toda arma tem dano (rolado pela raridade) e capacidade do pente (do
  modelo; a bancada vai mexer nela).
- **Stats sorteados:** lista comum a todos os tipos de arma, sem repetir na mesma arma:
  chance e dano crítico, dano na cabeça, dano ao escudo/vida, cadência, recarga, precisão
  e estabilidade. Cada valor cai entre o mínimo e o máximo da raridade.
- **Valem só com a arma na mão:** somam aos stats do personagem enquanto ela é a ativa
  (cliente e servidor usam a mesma conta, respeitando os limites de `StatsConfig.Max`).
- **Vermelhas:** os modelos vermelhos terão sempre os mesmos stats (`fixedStats` no item),
  só os valores variam. Só uma vermelha pode ficar equipada: equipar outra é recusado,
  trocar uma pela outra no mesmo slot funciona.
- Modelos comuns sorteiam entre branco e roxo pelos pesos (40/30/20/10). Laranjas e
  vermelhas serão modelos próprios (`rarity` fixa no item). As armas iniciais são azuis.
- **Inventário:** nome e faixa na cor da raridade, raridade na legenda, dano, pente e stats
  de cada cópia; a mochila ordena das mais raras para as comuns.
- **Menu temporário de testes** (só no Studio, `InventoryConfig.DevGiveEverywhere` liga fora
  dele): no topo do inventário, escolha Fuzil/Escopeta/Pistola e clique numa cor para gerar
  uma arma daquela raridade; "Limpar mochila" apaga o que não está equipado.

| O quê | Onde |
| --- | --- |
| Raridades: nome, cor, slots, faixa de dano, teto dos stats, pesos, única | `src/shared/Rarity.luau` |
| Lista de stats, sorteio, `resolve` (números finais + stats na mão), `combine`, `addModifier` | `src/shared/WeaponRolls.luau` |
| Campos `rarity`, `effect`, `fixedStats` do item, `StarterRarity` | `src/shared/Items.luau` |
| Nome do stat "Capacidade do pente" (só arma) | `src/shared/StatsConfig.luau` |
| Rolagens no inventário (`rolls`), `getEquippedWeapon`, `getRoll`, `setRoll`, regra da vermelha, `devGive`/`devClear` | `src/server/Inventory.luau` |
| Liga/desliga do menu de testes (`devGiveAllowed`) | `src/shared/InventoryConfig.luau` |
| Arma resolvida e stats da mão no servidor (dano, cadência, recarga; munição por cópia) | `src/server/Combat.luau` (`weaponIn`, `statsWith`, `reconcile`) |
| Rolagens no cliente | `src/client/InventoryState.luau` |
| Arma resolvida e stats da mão no cliente (`stat`) | `src/client/CombatClient.luau` |
| Linhas na cor da raridade, ordem da mochila, `getWindow` | `src/client/InventoryMenu.luau` |
| Texto das armas (dano, pente, stats) | `src/client/StatsPanel.luau` (`describeWeapon`) |
| Menu temporário de testes | `src/client/DevLootPanel.luau` |

## 29. Infraestrutura de efeitos e mecânicas (roxas, laranjas, vermelhas)

- **PR:** [#29](https://github.com/thurzintrembala/TheUnion/pull/29) · branch `claude/project-thread-j64h0d-efeitos`

Sistema para criar efeitos passivos e mecânicas de arma sem mexer no combate. Nenhum efeito
concreto foi criado ainda: há só o modelo comentado `TalentDefs/_Modelo.luau`.

- **Um arquivo por efeito** em `src/shared/TalentDefs/<Id>.luau`, carregado sozinho
  (arquivos que começam com "_" são ignorados).
- **Roxa:** `rarity = "Purple"` coloca o efeito no sorteio de qualquer arma roxa (com
  `classes` opcional para limitar a tipos de arma e `weight` para o peso).
- **Laranja / vermelha:** `rarity = "Orange"`/`"Red"`; o modelo de arma em `Items.luau`
  aponta para ele com `effect = "<Id>"` (vermelhas também com `fixedStats`).
- **Estático (`modify`):** ajusta os números da arma e os stats da mão; cliente e servidor
  veem igual (roda dentro de `WeaponRolls.resolve`).
- **Dinâmico (`hooks`, no servidor):** `onFire`, `modifyDamage` (multiplicador por
  projétil, recebe alvo, distância, cabeça, crítico e escudo do alvo), `onHit`, `onKill`,
  `onReload` (pente cheio ou cada cartucho), `onEquip`/`onUnequip` (arma entra/sai da mão).
  Cada hook recebe um contexto com jogador, slot, arma, rolagem, um `state` livre por
  jogador (acúmulos, recargas internas; zera ao renascer) e `addBuff(stat, valor, duração,
  tag)`. Por padrão só a arma na mão age; `whileHolstered = true` faz agir guardada.
- **Buffs temporários** somam nos stats do combate no servidor e vão para o cliente
  (atributo `TU_Buffs`), então cadência, precisão, recarga e estabilidade também valem na
  mira e no disparo locais. Erros num efeito aparecem no Output sem quebrar o combate.
- O inventário mostra "◆ Nome: descrição" do efeito de cada arma.

Testado no Studio com um efeito temporário (não incluído no PR): +5 no pente, dano ×2,
buff de cadência por 3 s ao acertar e buffs ao entrar/sair da mão, todos funcionando.

| O quê | Onde |
| --- | --- |
| Tipos (`Talent`, `Context`, `HitInfo`, `Hooks`), registro, sorteio das roxas | `src/shared/Talents.luau` |
| Modelo comentado para copiar | `src/shared/TalentDefs/_Modelo.luau` |
| Sorteio do efeito das roxas e `modify` na resolução da arma | `src/shared/WeaponRolls.luau` (`roll`, `resolve`) |
| Hooks, estado por jogador, buffs, `damageMultiplier` | `src/server/TalentRuntime.luau` |
| Chamadas dos hooks e buffs nos stats do combate | `src/server/Combat.luau` (`setActive`, `statsWith`, `onFire`, `onReload`) |
| Atributo dos buffs (`BuffsAttribute`) | `src/shared/CombatConfig.luau` |
| Buffs no cliente | `src/client/CombatClient.luau` (`readBuffs`, `stat`) |
| Efeito no texto da arma | `src/client/StatsPanel.luau` (`describeWeapon`) |
| Inicialização | `src/server/init.server.luau` |

## 30. Bancada de modificação de armas

- **PR:** [#30](https://github.com/thurzintrembala/TheUnion/pull/30) · branch `claude/project-thread-j64h0d-bancada`

Bancada onde se colocam peças nas armas. Cada arma tem quatro encaixes (cano, pente, mira
e coronha) e cada peça dá um bônus em troca de uma penalidade. Trocar é grátis e todas as
peças estão liberadas por enquanto. As peças ficam guardadas na própria cópia da arma
(campo `mods` da rolagem), então valem em qualquer slot e somam como os stats da arma
(valem com ela na mão).

| Encaixe | Peças (bônus / penalidade) |
| --- | --- |
| Cano | Compensador (+15% estabilidade / −6% precisão) · Cano longo (+25% alcance / −5% cadência) · Supressor (+10% dano na cabeça / −10% alcance) |
| Pente | Pente estendido (+50% munição / −20% recarga) · Saque rápido (+25% recarga / −20% munição) · Tambor (+100% munição / −45% recarga) |
| Mira | Ponto vermelho (+8% precisão / −4% estabilidade) · Luneta 4x (+15% cabeça / −8% cadência) · Mira reflexa (+4% crítico / −8% precisão) |
| Coronha | Coronha tática (+12% estabilidade / −5% recarga) · Coronha leve (+10% recarga / −8% estabilidade) · Coronha pesada (+10% precisão / −6% cadência) |

- **Usar:** chegue perto da bancada e segure **E**. O menu mostra as armas (equipadas e da
  mochila), os números da arma escolhida e os encaixes. Passar o mouse numa peça mostra a
  diferença (verde melhora, vermelho piora); clicar coloca, clicar de novo ou em "Tirar
  peça" tira. Fecha com E, no botão ou ao se afastar.
- **Novos stats só de arma:** capacidade do pente (`MagSize`) e alcance (`Range`, também
  estica as distâncias de queda do dano). Penalidades têm piso (`WeaponRolls.Min`) para
  nenhuma arma ficar inutilizável.
- Pente menor depois de trocar a peça: o excedente volta para a reserva.
- Qualquer Part/Model com a tag `TU_Workbench` vira bancada; o campo de coberturas ganhou
  uma ao lado da caixa de munição. O servidor só aceita trocas a até 14 studs de uma bancada.

Testado no Studio: menu abre pelo prompt, prévia do Tambor (30→60 / 2,75→4,00 s), pente
estendido colocado (pente 45) e recarga até 45 no combate.

| O quê | Onde |
| --- | --- |
| Encaixes, catálogo de peças, configuração da bancada | `src/shared/WeaponMods.luau` |
| Peças somadas na arma, `MagSize`/`Range`, pisos (`Min`) | `src/shared/WeaponRolls.luau` (`resolve`, `combine`) |
| Nomes "Alcance" | `src/shared/StatsConfig.luau` |
| Prompt, validação da troca (`setMod`), modelo da bancada (`Workbench.build`) | `src/server/Workbench.luau` |
| `getItemId` | `src/server/Inventory.luau` |
| Bancada no campo de coberturas | `src/server/DevCoverCourse.luau` |
| Menu da bancada | `src/client/WorkbenchMenu.luau` |
| Outro menu em tela cheia bloqueia tiro/HUD (`setExternalOpen`) | `src/client/InventoryMenu.luau` |
| Pisos dos stats no cliente | `src/client/CombatClient.luau` (`stat`) |
| Inicialização | `src/server/init.server.luau`, `src/client/init.client.luau` |

## 31. Raridade, rolagens e módulo de bancada nos equipamentos

- **PR:** [#31](https://github.com/thurzintrembala/TheUnion/pull/31) · branch `claude/project-thread-j64h0d-equipamentos`

O sistema das armas (features 28 a 30) passou a valer também para as peças vestíveis:

- **Raridade e rolagem por cópia:** mesmo gradiente e mesmos slots de stat das armas. Os
  atributos base da peça (o "núcleo", ex.: escudo do colete) são multiplicados pela faixa
  da raridade (azul = 90–100% da base, vermelho até 115%). Os stats sorteados vêm de uma
  lista própria de equipamento, sem repetir: chance e dano crítico, dano na cabeça, dano
  de arma, dano ao escudo/vida, vida, regeneração de escudo e de vida.
- **Só um equipamento vermelho vestido** (separado da regra da arma vermelha).
- **Efeitos de equipamento:** um efeito com `target = "Gear"` entra no sorteio dos
  equipamentos roxos (laranjas/vermelhos apontam pelo modelo) e seus hooks valem sempre
  que a peça está vestida. No `modify`, a arma vem nil e `stats` são os da peça.
- **Um módulo por peça na bancada**, com bônus e penalidade: Placa extra (+2.000 escudo /
  −3% velocidade), Kit de precisão (+4% crítico / −1.500 escudo), Munição perfurante (+8%
  dano crítico / −200 vida), Bateria de escudo (+400/s regeneração de escudo / −1.000
  escudo), Injetor médico (+60/s regeneração de vida / −3% dano de arma), Óculos de caça
  (+8% dano na cabeça / −150 vida). A bancada lista armas e equipamentos; para a peça,
  mostra os atributos com a prévia do módulo.
- O conjunto inicial vem azul, então o escudo inicial fica entre ~29.700 e 33.000.
- O menu de testes do inventário ganhou "Peça" (sorteia uma peça do conjunto a cada clique).

Testado no Studio: peças vermelha/roxa geradas, escudo total recalculado (31.159 → 32.935
com o colete vermelho), segundo equipamento vermelho recusado, módulo Placa extra colocado
no colete e prévia do Kit de precisão na bancada.

| O quê | Onde |
| --- | --- |
| Lista de stats de equipamento, sorteio, `resolve` (atributos da peça) | `src/shared/GearRolls.luau` |
| Módulos de equipamento | `src/shared/GearMods.luau` |
| Efeitos de equipamento (`target`), sorteio por tipo | `src/shared/Talents.luau` |
| Rolagens de equipamento, uma vermelha por tipo, `getEquippedEntry`, `devGive` de peças | `src/server/Inventory.luau` |
| Atributos do personagem a partir das rolagens | `src/server/PlayerStats.luau` (`compute`) |
| Hooks de efeitos de equipamento | `src/server/TalentRuntime.luau` (`activeTalents`, `contextFor`) |
| Validação do módulo | `src/server/Workbench.luau` (`onAction`) |
| Equipamentos na bancada (lista, atributos, encaixe único) | `src/client/WorkbenchMenu.luau` (`slotDefs`, `renderStats`) |
| Texto das peças (atributos, módulo, efeito) | `src/client/StatsPanel.luau` (`describe`) |
| "Peça" no menu de testes | `src/client/DevLootPanel.luau` |
| Campos `rarity`/`effect`/`fixedStats` valem para equipamentos | `src/shared/Items.luau` |
