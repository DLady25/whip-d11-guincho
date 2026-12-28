# d11_guincho

[![Assista ao trailer](trailer.jpg)](https://github.com/DLady25/whip-d11-guincho/releases/download/v1.1.0/d11-guincho-trailer.mp4)

**[▶ Assista ao trailer](https://github.com/DLady25/whip-d11-guincho/releases/download/v1.1.0/d11-guincho-trailer.mp4)** (56 s)

Guincho de plataforma para servidor de RP no FiveM, no framework **WHIP** (só GTA V Enhanced), com:

*In English: [README.md](README.md).*

- **Cabo de verdade:** um cabo de aço (corda do `whip_rope` com os nossos modelos) sai do guincho, você leva a ponta
  na mão com o gancho, engata no carro e o cabo **enrola** puxando o carro pela rampa. Nada de "carro cola no
  caminhão".
- **Criador no jogo (`/guinchocreator`):** painel com duas abas. **Trabalho** põe e move os pontos (vagas, balcão de
  aluguel, devolução, entregas, informações) com gizmo, sem editar arquivo. **Veículos** calibra cada modelo de
  guincho (plataforma, saída do cabo, trava, entrada e controles) direto no caminhão.
- **Trabalho de guincheiro:** plantão, aluguel com caução, chamados de NPC na beira da via, reparo no local, embarque,
  entrega, pagamento fixo mais distância e balcão de informações com o histórico.
- **Remoção e pátio:** guincho particular, remoção por irregularidade (com foto, onde o celular tem galeria) e remoção pedida pela polícia; o
  carro vai para uma garagem do WHIP criada no ponto de entrega, onde o dono retira.

## O que o pacote precisa

| Item | Observação |
|---|---|
| Servidor e clientes em **GTA V Enhanced**, com OneSync | o Legacy não é suportado |
| `whip_core` | testado na 1.6.4 |
| `whip_rope` 1.1.0 | obrigatório: é o cabo. **O patch que vem junto** é opcional e só faz o cabo enrolar liso (veja "O patch do whip_rope") |
| `d11_lib` | vem junto; funções pequenas de uso comum |
| `d11_cable_props` | vem junto: só os modelos do cabo de aço e do gancho, sem código. **Se você já tem o nosso `d11_atm_cable`, não ligue este**: são os mesmos três modelos e dois resources com o mesmo nome de modelo brigam |
| `d11_flatbed` | vem junto: o guincho de plataforma do padrão público. É o `flatbed` do GTA V com a prancha separada do caminhão e movida por um script pequeno do próprio resource. **Opcional**: se você já tem um guincho de plataforma, ponha o nome dele em `models` e não ligue este |

Não precisa de banco de dados, SQL nem lista de itens para colar: os pontos e o histórico ficam no KVP do resource.

## Instalação

1. Faça backup do servidor.
2. Copie `d11_lib`, `d11_cable_props`, `d11_flatbed` e `d11_guincho` para `resources`.
3. No `server.cfg`, **depois** de `whip_core` e `whip_rope`:

```cfg
ensure d11_lib
ensure d11_cable_props   # tire esta linha se você já tem o d11_atm_cable
ensure d11_flatbed       # tire esta linha se for usar outro guincho de plataforma
ensure d11_guincho
```

4. Dê a permissão de admin do criador para o seu grupo (sem ela, só quem tem `command`):

```cfg
add_ace group.admin d11.guincho allow
```

5. Reinicie o servidor.
6. **Antes de alugar o primeiro guincho, calibre o modelo** (uma vez por modelo): `/guinchocreator` → aba
   **Veículos** → entre num guincho → marque plataforma, saída do cabo, trava, entrada e controles → salvar. Sem
   calibração o cabo não acha a plataforma e o carro não sobe.

   O `d11_flatbed` do pacote **já vem calibrado**: pule este passo se for usar ele.

   **Já vem calibrado** para os guinchos de plataforma do pack ONX `onx_tftowson` e `onx_tftowson2` (Bison 45XD e
   Bison 45XD Crew): se você tem esses veículos, é só pôr o nome deles em `models` e pular este passo. Os veículos
   não vêm no pacote — o que vem são as calibrações que nós medimos.

## Idioma

Todo texto que o jogador vê — prompts, telas, app do celular, mensagens de erro — sai de um arquivo por idioma em
`locales/`. Escolha no `server.cfg`:

```cfg
setr d11_guincho_locale pt   # português do Brasil
setr d11_guincho_locale en   # inglês (padrão do pacote público)
```

Para acrescentar um idioma: copie `locales/en.lua` para `locales/<código>.lua`, troque `TowLocales.en` no topo
por `TowLocales.<código>`, traduza só os valores (mantendo as chaves e a ordem dos `%s` / `%d`), ponha o arquivo
em `shared_scripts` no `fxmanifest.lua` e mude o convar. Chave que faltar cai no inglês.

Os nomes dos pontos são dado, não texto: vêm de `data/points-*.json` e do que você digita no `/guinchocreator`,
então ficam no idioma em que você escreveu.

## Como ele nasce (padrão público)

Sem configurar nada, o guincho nasce em lugar que existe em qualquer servidor, com **carro do próprio GTA**:

- **Veículo:** `d11_flatbed`, que vem no pacote (resource `d11_flatbed`): é o `flatbed` do GTA V com a prancha
  separada do caminhão, que desliza para trás e inclina até a ponta encostar no chão. Já vem calibrado. Se você
  não quiser ligar esse resource, troque `models` para `{'flatbed'}` e calibre uma vez no `/guinchocreator`: o
  trabalho funciona igual, só que a prancha fica parada (o `flatbed` do jogo não tem prancha móvel).
- **Base:** o pátio de apreensão cercado atrás da delegacia de **Davis** (x 400 a 418, y −1623 a −1650; balcão de consulta em 374, −1606): três vagas de
  guincho, balcão de aluguel, balcão de informações, vaga de devolução e o ponto de entrega do pátio.
- **Segunda entrega:** o ferro-velho de **Sandy Shores**.
- **Cabo:** cabo de aço de 22 mm com gancho em J na ponta, do `d11_cable_props`.

Tudo isso é **valor de teste**: mude no jogo pelo `/guinchocreator` (pontos) ou em `shared/job_config.lua` (resto).

## No painel do caminhão

O painel fica na lateral do guincho. Com o cabo engatado num carro:

- **Puxar:** o carro vem para a plataforma em um comando só. Ele anda sempre para frente e vai virando para o
  centro enquanto é puxado, como um carro rebocado; em cima da plataforma termina de se acertar e fica reto na
  trava. Não precisa estar alinhado antes.
- Se o carro estiver **muito de lado e muito perto** da rampa, não há espaço para ele se acertar andando para
  frente. O guincho avisa na hora, antes de mexer no carro: reposicione o caminhão mais alinhado ou mais longe.
  Para referência, com um carro de 2 m de largura: 0,5 m de lado pede uns 0,6 m até o pé da rampa; 1 m de lado,
  1,5 m; 2 m de lado, 3 m.
- **Parar e segurar**, **Travar na plataforma**, **Destravar mantendo cabo** e **Descer pelo cabo** fazem o que o
  nome diz.
- No `d11_flatbed`, o mesmo painel tem **Abaixar prancha**, **Recolher prancha** e **Parar prancha** (o motorista
  também move a prancha com Ctrl esquerdo e Shift esquerdo).

## Configuração

Tudo fica em `shared/job_config.lua`, comentado linha a linha. O que mais se mexe:

| Chave | O que é |
|---|---|
| `models`, `modelLabels` | os guinchos que o balcão aluga, na ordem da tela (com calibração pronta: `onx_tftowson`, `onx_tftowson2`) |
| `rental`, `deposit`, `reward`, `perKm`, `repairReward`, `policeReward`, `privateReward` | dinheiro (valores de teste) |
| `recoveryMinutes` | minutos que o plantão, o guincho alugado e o chamado esperam por quem caiu ou pegou um reinício (0 desliga) |
| `npcIntervalMin/Max`, `npcModels` | ritmo e carros dos chamados de NPC |
| `repairItem` | item do kit de reparo; `nil` repara sem item |
| `returnBay` | tamanho e tolerância da vaga de devolução |
| `yardLabel`, `yardGarage`, `yardName` | o ponto de entrega que vira pátio e o nome da garagem do WHIP nele |
| `cableLook`, `cableHook` | modelos do cabo de aço e do gancho; os dois em `nil` = corda padrão do `whip_rope`, sem gancho |
| `reelCable`, `reelSpeed` | cabo que enrola (pede o patch do `whip_rope`) |
| `scenarios` | os cinco tipos de chamado: texto, dano, se dá para reparar e o loot |
| `laundering` | conversão de valores ao fim do chamado; desligada por padrão |

### Trocar o conjunto inteiro de uma vez

O resource tem dois presets. O padrão é o público; o outro é o do servidor que o escreveu, que vai junto como exemplo
de configuração de verdade (carros em escrow, itens próprios, pátio em MLO):

```cfg
setr d11_guincho_preset vanilla   # padrão: GTA base + WHIP oficial
setr d11_guincho_preset d11       # shared/job_config_d11.lua + data/points-d11.json
```

Cada preset tem a sua semente de pontos: ao trocar, os pontos do arquivo daquele preset entram uma vez e o que havia
antes fica guardado em `points:previous`. Depois disso o `/guinchocreator` manda.

Para o seu próprio conjunto, copie `shared/job_config_d11.lua`, troque a comparação do convar e os valores.

## O patch do whip_rope

- Serve **só para o cabo que enrola** (`reelCable = true`), que usa `SetRopeLength`, export que o `whip_rope` oficial
  1.1.0 ainda não tem.
- Sem o patch o guincho funciona: ele percebe a falta e volta a refazer a corda a cada pedaço, então o cabo
  anda em passos pequenos. Se preferir, ponha `reelCable = false`.
- Ele é feito para a **1.1.0 exatamente**; em outra versão pode não aplicar. **Atualizar o `whip_rope` remove o
  patch.**
- Para aplicar, copie `whip_rope-patch` para a sua pasta `resources` e, de dentro de `resources`, rode (no Windows, no
  Git Bash):

```sh
patch -p1 < whip_rope-patch/whip_rope-d11.patch
```

  e depois copie o conteúdo de `whip_rope-patch/whip_rope-arquivos-novos/` por cima de `whip_rope/` e apague
  `whip_rope-patch` de `resources`.
- O patch é LGPL-3.0, como o `whip_rope`. O resto do pacote é MIT.
- O `whip_core` não precisa de patch nenhum.

## Comandos e teclas

| Comando | Quem usa |
|---|---|
| `/guinchocreator` (ou `/towcreator`) | admin (`d11.guincho` ou `command`): pontos e calibração |
| `/guinchonpc` (ou `/townpc`) | admin: chama um serviço de NPC na hora, para testar (em plantão) |
| `/rampadiag` (ou `/rampdiag`) | qualquer um: mostra no F8 o estado da rampa do guincho mais perto |

| Tecla | O que faz (cada jogador pode trocar nas teclas do FiveM) |
|---|---|
| **Y** / **N** | aceitar / recusar o chamado |
| **G** | GPS até o chamado |
| **H** | expandir o painel do chamado |
| **F6** | abrir o chamado no app do celular |

## Integrações opcionais

Se o resource estiver ligado, o guincho usa; se não estiver, ignora sem erro:

- `whip_phone` ou `qs-smartphone`: app "Guincho" no celular (veja "App no celular", abaixo).
- um MDT e um sistema de garagens próprios do servidor que escreveu isto (`d11_police`, `d11_garages`): apreensão
  registrada e pátio da polícia. Não vêm no pacote e não fazem falta.

## App no celular

O app "Guincho" é opcional: plantão, chamados com GPS, ponto de aluguel, pedido de guincho particular, remoção e "meus
veículos". Nenhum celular é dependência — sem celular o trabalho segue pelo painel do chamado e pelos balcões.

É um app só, que roda em dois celulares:

| Celular | Como aparece | Diferença |
|---|---|---|
| `whip_phone` (o oficial do WHIP) | sozinho, o ícone "Guincho" entra na tela inicial | o `whip_phone` não tem câmera nem galeria, então a **remoção por irregularidade é registrada sem foto**; o resto funciona igual |
| `qs-smartphone` | na loja de apps do celular | completo, com a foto da galeria |

- **F6** no painel do chamado abre o app direto no chamado. Com os dois celulares ligados ele abre o `qs-smartphone`;
  para escolher: `setr d11_guincho_phone whip` (ou `qs`; o padrão é `auto`).
- **Foto da remoção por irregularidade:** só é exigida quando o servidor tem o `qs-smartphone` ligado (é o celular com
  galeria). Só com o `whip_phone`, ou com `setr d11_guincho_phone whip`, a remoção vale sem foto. Com os dois ligados
  e sem essa escolha, o app no `whip_phone` avisa que a remoção deve ser registrada pelo celular que tem galeria.
- O aviso de "seu veículo foi removido" chega no celular de quem carrega um; quem não tem recebe o aviso comum do WHIP.
- O `whip_phone` só abre com um sistema de voz ligado (`whip_voice`): é regra dele, não deste resource.
- Para pôr o app em outro celular: `ui/app/app.js` é o app (`TowApp.mount(elemento, { request, lang })`) e `ui/app/iframe.js`
  e `ui/app/whip.js` são os dois exemplos de como hospedá-lo.

## Ainda não testado

- Dois ou mais jogadores no mesmo guincho.

Se algo falhar, abra uma issue com o log do F8.

## Licença

MIT (`LICENSE`). Material de terceiros está em `NOTICE.md`.
