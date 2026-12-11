# The Union

Jogo de tiro em terceira pessoa com cobertura, para Roblox. Código em Luau sincronizado
com o Studio pelo Rojo (veja `CLAUDE.md`).

## Começando

```bash
rokit install
rojo serve
```

No Studio, abra o place do jogo e conecte o plugin do Rojo.

## Movimento e cobertura

| Ação | Teclado e mouse | Gamepad |
| --- | --- | --- |
| Andar | W A S D | Analógico esquerdo |
| Correr | Shift (segurar) | L3 |
| Mirar | Botão direito | L2 |
| Trocar ombro da câmera | Q | R3 |
| Rolamento / esquiva | C ou Ctrl | B |
| Cobertura | Espaço | A |
| Soltar o mouse (Studio) | Alt (segurar) | |

Cobertura (Espaço):

- **Fora da cobertura:** aperte para correr até a cobertura mirada (marcador laranja) ou a mais próxima.
- **Na cobertura:** A/D deslizam ao longo dela. Na borda, o personagem para.
- **Tocar Espaço empurrando para a borda:** contorna a quina.
- **Tocar Espaço empurrando contra uma cobertura baixa:** transpõe por cima.
- **Segurar Espaço mirando em outra cobertura:** corre de uma cobertura para a outra.
- **Tocar Espaço ou segurar S:** sai da cobertura.
- **Mirar:** na cobertura baixa o personagem levanta; na alta, mirar na borda espia pela quina.

### Marcando coberturas no mapa

Coberturas são detectadas pela tag `Cover` do CollectionService. Coloque a tag numa Part ou
num Model (todas as Parts dentro dele passam a contar). No Studio: selecione o objeto,
abra **Properties > Tags** e adicione `Cover`.

A altura decide o tipo: se a parede passa da cabeça (mais de ~4,4 studs) ela é alta; senão,
o personagem se agacha. Muretas a partir de ~2,5 studs funcionam bem.

Enquanto o place não tiver nenhuma cobertura marcada, o servidor cria um campo de testes
(`DevCoverCourse`) em tempo de execução, só no Studio, à frente do spawn. Ele não é salvo
no place e some sozinho quando o mapa tiver coberturas marcadas. Desligue em
`MovementConfig.DevCourseInStudio`.

### Ajustes

Velocidades, distâncias da câmera, tempos e poses ficam em
`src/shared/MovementConfig.luau`.

## Combate e inventário

| Ação | Teclado e mouse | Gamepad |
| --- | --- | --- |
| Atirar | Botão esquerdo | R2 |
| Mirar (zoom leve, mais precisão, anda mais devagar) | Botão direito | L2 |
| Recarregar | R | X |
| Fuzil / escopeta / pistola | 1 / 2 / 3 | Y (próxima arma) |
| Inventário | I ou B (no Studio, só B: o Studio consome o I) | Select |

- Rolar dispensa a mira: solte e aperte o botão de mirar de novo.
- Na cobertura, atirar sem mirar é atirar às cegas: a dispersão abre bastante.
- Valores das armas (dano, cadência, pente, dispersão, queda por distância) ficam em
  `src/shared/WeaponConfig.luau`; atributos das peças em `src/shared/Items.luau`.
