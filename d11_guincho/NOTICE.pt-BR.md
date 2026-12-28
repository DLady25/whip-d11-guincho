# Material de terceiros no d11_guincho

A licença MIT do `LICENSE` cobre o nosso código. Ela **não** cobre o que está listado aqui.

*In English: [NOTICE.md](NOTICE.md).*

## O que é nosso

**Este pacote é um script de guincho.** O que fizemos é o serviço inteiro: o cabo que sai do guincho, puxa o carro e
o trava na plataforma; o trabalho de guincheiro com chamados, aluguel, caução, entrega e pagamento; o criador no
jogo; e as telas. **Não criamos nenhum veículo do zero** e nenhum veículo de terceiro vai junto.

Vai junto **um** veículo: o resource `d11_flatbed`. Ele não é um carro novo — é o `flatbed` **do GTA V** com a prancha
separada do chassi e um osso acrescentado por nós, para o jogo poder mover essa prancha. O modelo continua sendo da
Rockstar; o que é nosso ali é a separação, o osso e a geometria do movimento. Leia o `NOTICE.md` do `d11_flatbed`.

Também é nosso o que foi medido por nós: as calibrações de plataforma dos guinchos (`shared/initial-profiles.lua`),
as coordenadas do padrão público (`data/points-vanilla.json`, medidas no mapa do jogo: pátio de apreensão de Davis e
ferro-velho de Sandy Shores) e os modelos de cabo de aço e gancho (`d11_cable_props`).

### Calibrações prontas que vão junto

A plataforma de cada modelo de guincho precisa ser calibrada uma vez (`/guinchocreator`, aba Veículos). Para poupar
esse trabalho, o pacote já traz a nossa calibração medida de dois guinchos de plataforma do pack **ONX**
(`onx_tftowson` e `onx_tftowson2`, Bison 45XD e Bison 45XD Crew): se você tem esses veículos, o guincho funciona neles
sem calibrar nada. **Os veículos ONX não vão no pacote** — são pagos e protegidos por escrow; o que vai são números
que nós medimos.

## Do Grand Theft Auto V (Rockstar Games / Take-Two Interactive)

Só para uso com o GTA V no FiveM, com uma cópia legítima do jogo. Sem ligação com a Rockstar Games nem aprovação dela.

- Os modelos do jogo usados pelo script (os carros dos chamados, os props dos prompts) são chamados pelo nome e **não
  vão no pacote**.

## Nossos modelos

O cabo de aço (`d11_cable_seg`, `d11_cable_seg_ns`) e o gancho (`d11_cable_hook`), em `d11_cable_props`, são nossos,
feitos para o GTA V Enhanced, e estão sob a mesma licença MIT do resto.

## Do WHIP (whipfx.net)

- O patch em `whip_rope-patch/` é uma modificação do `whip_rope` e segue a licença dele, **LGPL-3.0**, não a MIT.
- Os ícones de controle e os prompts são carregados do `whip_core` em tempo de execução; não vão no pacote.

## Fontes

As telas usam **Barlow** (Copyright 2017 The Barlow Project Authors) e **DM Sans** (Copyright 2014 The DM Sans Project
Authors), as duas sob a SIL Open Font License 1.1. Os textos da licença estão em `ui/OFL-Barlow.txt` e
`ui/OFL-DMSans.txt`.

## Fotos dos guinchos

A tela de aluguel mostra uma foto por modelo quando existe `ui/vehicles/<modelo>.webp`. As fotos dos guinchos de
terceiros **não vão no pacote**: sem o arquivo, a tela cai no desenho de caminhão e funciona igual. Para pôr as suas,
jogue os `.webp` nessa pasta e acrescente o nome no mapa `photos` de `ui/rental.js`.
