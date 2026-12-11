# The Union (Roblox)

Jogo de tiro em terceira pessoa com cobertura e loot, inspirado no gênero de The Division, para Roblox.

## Como o projeto funciona

- O código Luau vive em `src/` e chega ao Studio pelo Rojo (`rojo serve` + plugin Rojo conectado).
- Só o código é versionado. Mapa, modelos, terreno e assets ficam no place do Studio (`*.rbxl`, fora do Git).
- Versões das ferramentas ficam fixas em `rokit.toml`. Quem clonar roda `rokit install`.

## Mapeamento (default.project.json)

| Pasta | Destino no Studio | Tipo |
| --- | --- | --- |
| `src/server` | ServerScriptService.Server | Script (`init.server.luau`) |
| `src/client` | StarterPlayer.StarterPlayerScripts.Client | LocalScript (`init.client.luau`) |
| `src/shared` | ReplicatedStorage.Shared | ModuleScripts |

Convenção: `*.server.luau` vira Script, `*.client.luau` vira LocalScript, `*.luau` vira ModuleScript, `init.*.luau` transforma a pasta no próprio script.
Os serviços usam `$ignoreUnknownInstances: true`, então o Rojo não apaga o que foi criado direto no Studio.

## Regras para o Claude

- Edite scripts sempre pelos arquivos `.luau` em `src/`. Nunca edite pelo MCP do Studio (`multi_edit`) um script que o Rojo gerencia: a próxima sincronização sobrescreve a mudança.
- Use o MCP do Studio para inspecionar a árvore, dar play, ler o console, tirar prints e montar o mundo 3D (mapa, peças, assets). Depois de mudar o mundo, salve o place.
- `save_place` nunca publica o jogo. Não publique nada no Roblox sem pedido explícito.
- Commit, push e PR estão autorizados pelo Arthur para todo trabalho feito no projeto: não peça aprovação para isso.
- Um commit e um PR por feature, o mais granular possível; PRs dependentes ficam empilhados em ordem.
- Registre cada feature em `features.md` (o que faz, PR e arquivos onde está no código).
- Não faça merge de PR e não crie repositório remoto sem pedido explícito.
