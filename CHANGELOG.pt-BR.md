# Changelog

*In English: [CHANGELOG.md](CHANGELOG.md).*

## 1.1.0 — 2026-12-28

Primeira versão pública. Testada em jogo no `whip_core` 1.6.4.

**Caminhão e cabo**
- Cabo de aço do `whip_rope` com gancho: leve na mão, engate na frente ou na traseira do carro, e ele enrola. O guincho
  só puxa; o carro sobe a prancha com a física do próprio jogo, também em terreno inclinado.
- Um comando só traz o carro, virando para o centro. Se não há espaço para acertar, o guincho avisa antes de mexer nele.
- O carro fica preso no caminhão enquanto travado, e desce pelo cabo na entrega.
- O `d11_flatbed`, flatbed do GTA V com prancha que desliza e inclina, já vem calibrado. Também vêm as calibrações dos
  guinchos ONX `onx_tftowson` e `onx_tftowson2` (os veículos não vêm).
- Sem o patch do `whip_rope`, o cabo é refeito em passos em vez de enrolar liso.

**Trabalho**
- Plantão, aluguel do guincho com caução, chamados de NPC, reparo no local, entrega, pagamento e balcão de informações.
- Guincho particular, remoção por irregularidade e remoção da polícia, com pátio como garagem do WHIP.
- Depois de uma queda ou de um reinício, o jogador tem `recoveryMinutes` (padrão 15) para voltar ao plantão, ao guincho
  alugado e ao chamado. Vencido o prazo, o aluguel acaba e a caução é devolvida. Carro da rua, sem dono, não volta
  depois de um reinício, e o chamado dele é encerrado com aviso.
- Se a vaga preferida está ocupada, o guincho sai na vaga livre mais perto do mesmo pátio.

**Configuração**
- `/guinchocreator`: pontos com gizmo e calibração de cada modelo de guincho, dentro do jogo.
- Inglês e português do Brasil (`d11_guincho_locale`), um arquivo por idioma.
- Dois presets (`d11_guincho_preset`): o padrão público e o exemplo de um servidor de verdade, cada um com os seus pontos.
- App "Guincho" para `whip_phone` e `qs-smartphone`; nenhum celular é obrigatório.
