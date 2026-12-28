# d11_flatbed: flatbed com prancha que mexe

*In English: [README.md](README.md).*

Add-on de veículo para **FiveM Enhanced (gen9)**. É o `flatbed` do GTA V com a prancha separada do caminhão:
a prancha virou um objeto à parte, que um script pequeno desliza para trás e inclina até a ponta encostar no
chão. Com isso o [d11_guincho](../d11_guincho) funciona nele sem precisar de nenhum veículo pago.

**Não é replace.** O modelo se chama `d11_flatbed`; o `flatbed` do jogo (e qualquer flatbed mod que você já
tenha) continua intocado.

Leia o `NOTICE.md`: o modelo é da Rockstar, só o que fizemos nele é nosso.

## Instalar

1. Copie a pasta `d11_flatbed` para os resources do servidor.
2. `ensure d11_flatbed` no `server.cfg`, **antes** do `d11_guincho`.
3. Entre no jogo e chame o veículo: `d11_flatbed`.

Só funciona em servidor **Enhanced** com OneSync. Os arquivos do modelo são gen9 e ficam em `stream_enhanced/`.
Não depende de framework nenhum.

## Usar a prancha

| Quem | Como |
|---|---|
| Motorista, com o caminhão parado | segura **Ctrl esquerdo** para abaixar, **Shift esquerdo** para recolher |
| A pé, com o `d11_guincho` | painel na lateral do caminhão: **Abaixar prancha**, **Recolher prancha**, **Parar prancha** |

O curso inteiro leva 8 segundos: a prancha desliza cerca de 1,6 m para trás e depois inclina até 13,7 graus,
apoiada na ponta do chassi. Abaixando, ela **para sozinha quando a ponta encosta no chão**, então em terreno
irregular ela para antes do fim do curso.

## Como funciona

- `d11_flatbed.yft` é o caminhão sem a prancha. `d11_flatbed_prancha.ydr` é a prancha, com colisão própria.
- Cada jogo cria a sua cópia da prancha e prende no caminhão que está por perto. Ela não é um objeto de rede.
- A posição é um número só, de 0 (recolhida) a 1 (aberta), guardado pelo servidor no caminhão (state bag
  `d11bed`). Todo jogo lê o mesmo número e percorre o mesmo caminho (`client/caminho.lua`), então todos veem a
  prancha no mesmo lugar, seja quem for o dono de rede do caminhão.
- O servidor só aceita o comando do motorista, ou de quem está a pé ao lado do caminhão parado.

## Para outros scripts

Exports do cliente (`exports.d11_flatbed`), todos recebem o veículo:

| Export | Devolve |
|---|---|
| `bed(veh)` | o objeto da prancha, ou `false` |
| `fraction(veh)` | posição de 0 a 1 |
| `lowered(veh)` | `true` quando a ponta está no chão (ou no fim do curso) |
| `pose(veh)` | recuo (y), altura (z) e inclinação em graus da prancha em relação ao caminhão |
| `clearance(veh)` | distância da ponta até o chão, em metros |
| `moving(veh)` | 1 abaixando, -1 recolhendo, 0 parada |
| `move(veh, dir)` | 1 abaixa até o chão, -1 recolhe, 0 para |

Export do servidor: `set(veh, valor)` põe a prancha direto numa posição de 0 a 1.

## Calibrar no d11_guincho

O `d11_guincho` já vem com a calibração deste modelo em `shared/initial-profiles.lua`. Se você mexer no
modelo, recalibre em `/guinchocreator`, aba **Veículos** (a plataforma aparece lá como "prancha solta").

## O que ainda não foi testado

- Dois jogadores perto do caminhão ao mesmo tempo (a prancha foi feita para isso, mas o teste ainda não aconteceu).

## Como o modelo foi feito

Pelos nossos scripts de montagem (não vêm neste pacote), a partir do `flatbed.yft` do jogo:

1. `separa.py` acha, por ilha de malha, quais pedaços são a prancha (chapa, laterais, cabeceira, guincho de
   cima) e tira esses pedaços do caminhão;
2. `prancha_prop.py` e `prancha_ytyp.py` montam a prancha como objeto, com colisão;
3. `caminho.py` gera o caminho do movimento (`client/caminho.lua`) a partir da animação feita à mão no Blender;
4. `monta.sh` roda tudo e copia para `stream_enhanced/`.

Nenhum triângulo é cortado nem recriado, por isso a prancha fica idêntica à do jogo.
