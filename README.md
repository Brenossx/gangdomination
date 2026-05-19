# gangdomination

Resource de dominacao de territorios para FiveM.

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
- NPCs ambientais podem nascer sozinhos ou em grupos de 2, 3 e 4 conversando.
- O spawn ambiental tenta evitar rua, telhado e pontos muito acima/abaixo da zona.
- Para iniciar dominacao, a gangue atacante precisa matar `Config.RequiredNpcKills` NPCs defensores.
- Depois disso a zona pisca no mapa e o atacante precisa sobreviver `Config.RequiredWaves` ondas.
- Durante ataque, o blip alterna entre a cor da gangue dona e vermelho.
- Territorios usam area retangular colorida estilo GTA San Andreas por padrao, mantendo o icone central colorido.
- As ondas chegam de carro de fora da zona e desembarcam perto do combate.
- Inimigos em combate recebem bolinhas vermelhas no minimapa.
- NPCs em combate usam IA nativa simplificada para reduzir travadas e delays estranhos.
- NPCs nao usam armas brancas; retalicao, ondas e bodyguards usam armas de fogo configuradas.
- Se nenhum atacante vivo ficar dentro da zona por `Config.AttackNoAttackerSeconds`, a dominacao falha.
- Quando a gangue atacante fica sem membro vivo na zona, aparece contador no topo da tela.
- Se o `p_ambulancejob` marcar o jogador como morto/desmaiado, os NPCs esquecem o jogador e ele deixa de contar como atacante vivo.
- Ao vencer as ondas, a zona muda de dono e o estado fica salvo em `data/zones.json`.
- Jogadores podem recrutar ate `Config.RecruitLimit` NPCs da propria gangue em zonas que ela controla.

## Comandos

- `/territorios` mostra o dono das zonas.

Recrutar e dispensar ficam no `ox_target`:

- Use target em um NPC aliado da sua gangue para recrutar.
- Use target em um NPC recrutado para dispensar o grupo.
- Se quiser voltar a usar comandos de teste, coloque `Config.Commands.enabled = true`.

NPC recrutado age como bodyguard: recebe arma aleatoria de `Config.Bodyguard.weapons`, entra no grupo nativo do jogador, segue/protege por relationship do GTA e entra no carro quando houver assento livre.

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
