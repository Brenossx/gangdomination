# gangdomination

Resource completo de dominacao de territorios para FiveM, com zonas vivas, NPCs ambientais, recrutamento sincronizado, ondas de defesa, blips inteligentes e persistencia de dono por zona.

## Versao atual

`1.1.0`

Esta versao foca em estabilidade de guerra de territorio, sincronizacao multiplayer e leitura visual do combate no mapa.

- NPCs de onda agora sao rastreados por rede para todos os membros das gangues envolvidas.
- NPC de onda que sumir no host passa a contar como baixa, evitando evento travado.
- Blips de inimigos de onda aparecem somente quando o NPC estiver dentro da zona em ataque.
- NPCs recrutados da sua gangue aparecem como pontinhos azuis quando estiverem na mesma zona que voce.
- Recrutamento usa claim por `citizenid`, impedindo dois jogadores de comandarem o mesmo NPC.
- Ondas recalculam rota com mais frequencia, detectam veiculo preso e usam fallback para aproximar da zona.
- NPCs a pe correm para o alvo ou para o centro da zona quando ainda estao longe.
- Cores automaticas de cabelo foram limitadas a tons naturais/neutros.

## Dependencias

- `ox_lib`
- `ox_target`
- Integracao opcional com `p_ambulancejob` usando `getDeathInfo`, statebags `isDead`/`dead`/`deathType` e evento `p_ambulancejob/onDeathStateChange`.

## Ideia principal

- Cada zona tem um dono inicial em `Config.Zones`.
- Zonas dominadas geram NPCs da gangue dona, usando modelos freemode e roupas por gangue.
- NPCs andando ou conversando ficam sem arma na mao; eles so puxam arma quando entram em combate, onda ou bodyguard.
- Gangues inimigas sao atacadas pelos NPCs da zona.
- Jogador sem gangue so vira alvo se mexer com eles de qualquer modo: mirar, empurrar/provocar perto, socar, atropelar, causar dano ou atirar perto.
- NPCs ambientais podem nascer sozinhos, em grupos de conversa ou como sentinelas pela zona.
- O spawn ambiental tenta evitar rua, agua, telhado, interior e pontos muito acima/abaixo da zona.
- Para iniciar dominacao, a gangue atacante precisa matar `Config.RequiredNpcKills` NPCs defensores.
- Depois disso a zona pisca no mapa e o atacante precisa sobreviver `Config.RequiredWaves` ondas.
- Durante ataque, o blip da zona alterna entre a cor da gangue dona e vermelho.
- Territorios podem usar circulo classico ou area retangular colorida estilo GTA San Andreas.
- As ondas chegam de carro de fora da zona, recalculam rota, desembarcam perto do combate e seguem a pe quando necessario.
- Inimigos de onda recebem bolinhas vermelhas somente dentro da zona em ataque.
- NPCs em combate usam IA nativa simplificada para reduzir travadas e delays estranhos.
- NPCs nao usam armas brancas; retalicao, ondas e bodyguards usam armas de fogo configuradas.
- Se nenhum atacante vivo ficar dentro da zona por `Config.AttackNoAttackerSeconds`, a dominacao falha.
- Quando a gangue atacante fica sem membro vivo na zona, aparece contador no topo da tela.
- Progresso de dominacao, ondas e resultado aparecem em tempo real para membros das gangues envolvidas.
- Membros da mesma gangue dentro da mesma zona aparecem com blip azul e somem ao sair da zona.
- NPCs recrutados da sua gangue tambem aparecem com blip azul para facilitar coordenacao dentro da zona.
- Quando uma guerra de territorio comeca, membros das gangues envolvidas recebem notificacao `ox_lib`; eles tambem veem os NPCs da onda no mapa em tempo real como `Amigo` ou `Inimigo`.
- NPCs das ondas procuram jogadores atacantes dentro da zona, atualizam rota durante a invasao e usam fallback se o veiculo ficar preso.
- Spawns de NPCs priorizam pontos seguros de pedestre/calcada, rejeitam agua, interior, rua e altura fora da zona. Zonas tambem podem definir `spawnPoints = { vector4(x, y, z, heading) }` para pontos manuais finos.
- Roupas de gangue aceitam `variants` por genero para usar conjuntos completos de packs custom sem misturar pecas de estilos diferentes.
- Corpos de NPCs mortos sao removidos automaticamente depois de 10 minutos (`Config.DeadBodyCleanupMs`).
- Se o `p_ambulancejob` marcar o jogador como morto/desmaiado, os NPCs esquecem o jogador e ele deixa de contar como atacante vivo.
- Ao vencer as ondas, a zona muda de dono e o estado fica salvo em `data/zones.json`.
- Jogadores podem recrutar ate `Config.RecruitLimit` NPCs da propria gangue em zonas que ela controla.
- O arquivo `data/zones.json` guarda o estado atual dos donos das zonas e e atualizado em runtime.

## Comandos

- `/territorios` mostra o dono das zonas.

Recrutar e dispensar ficam no `ox_target`:

- Use target em um NPC aliado da sua gangue para recrutar.
- Use target em um NPC recrutado para dispensar o grupo.
- Se quiser voltar a usar comandos de teste, coloque `Config.Commands.enabled = true`.

NPC recrutado age como bodyguard: recebe arma aleatoria de `Config.Bodyguard.weapons` e segue explicitamente o jogador dono. O recrutamento fica vinculado ao `citizenid` do jogador no servidor e esse dono e sincronizado para os clientes, entao outro membro da mesma gangue nao consegue assumir nem comandar o mesmo NPC. Quando o dono guarda ou puxa arma, o bodyguard acompanha; quando o dono entra ou sai de veiculo, o bodyguard tenta acompanhar usando os assentos livres. Dentro da zona, ele ataca NPCs e jogadores de gangues rivais que estiverem visiveis. O script nao usa grupo nativo compartilhado, evitando conflito quando varios membros da mesma gangue recrutam NPCs.

## Blips e leitura de combate

- Blip da zona: mostra o dono atual e pisca em vermelho durante ataque.
- Bolinha vermelha: NPC inimigo de onda dentro da zona em ataque.
- Bolinha azul: player aliado dentro da mesma zona.
- Bolinha azul em NPC: NPC recrutado da sua gangue dentro da mesma zona.
- Blips de NPC morto ou entidade que deixou de existir sao limpos automaticamente.

## Integracao com gangues

Edite `Config.GetPlayerGang(source)` em `config.lua`.

Por padrao o script tenta:

- `Player(source).state.gang`, aceitando string ou tabela com `name`/`id`.
- `qb-core`, `qbx_core` e `es_extended` quando `Config.Framework = 'auto'`.
- ACE permission no formato `gangdomination.gang.ballas`, `gangdomination.gang.vagos`, etc.

No QBCore/Qbox, o script tambem considera chefe quando `gang.isboss = true`, quando a grade e maior/igual ao `bossGrade` da gangue, ou quando o player estiver no ultimo cargo configurado da gangue.

Exemplo ACE:

```cfg
add_ace identifier.license:SEU_IDENTIFIER gangdomination.gang.ballas allow
```

Se sua base usa ESX, QBCore, VRP ou outro sistema, substitua essa funcao para retornar uma chave existente em `Config.Gangs`, como `ballas`, `vagos` ou `families`.

## Configuracao

- Adicione/remova gangues em `Config.Gangs`.
- Ajuste roupas em `outfits.male` e `outfits.female`.
- Roupas freemode aceitam nomes em `components`: `mascara`, `maos`, `calca`, `sapato`, `acessorio`, `camisa`, `colete`, `adesivo`, `jaqueta`.
- Props aceitam nomes como `chapeu`, `oculos`, `orelha`, `relogio` e `pulseira`.
- Adicione zonas em `Config.Zones`.
- Para ajustar formato do territorio no mapa, edite `area = { width, height, heading }` em cada zona.
- Para voltar ao circulo antigo, use `Config.Blips.territoryStyle = 'radius'`.
- Ajuste quantidade de NPCs, ondas, carros e armas em `Config.Spawn` e `Config.Waves`.
- Ajuste comportamento de combate em `Config.CombatAI`.
- Ajuste rotas das ondas em `Config.Waves.spawnDistance`, `dismountDistance`, `arrivalRadius`, `driveRepathMs`, `stuckFallbackMs`, `fallbackRoadDistance` e `footRunDistance`.
- Ajuste cabelos automaticos em `Config.Appearance.hairColors`, `naturalHairColors` e `dyedHairChance`.

## Arquivos principais

- `config.lua`: gangues, zonas, roupas, spawn, ondas, blips, IA e integracoes de framework.
- `client/main.lua`: spawn de NPCs, recrutamento, blips, combate local e ondas.
- `server/main.lua`: dono das zonas, progresso de dominio, claims de recruta e sincronizacao de ataque.
- `data/zones.json`: persistencia runtime dos donos atuais das zonas.
