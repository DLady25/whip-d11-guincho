# Changelog: d11_flatbed

*In English: [CHANGELOG.md](CHANGELOG.md).*

## 1.1.0 (2026-12-27)

- **Desenho novo.** A prancha deixou de ser um osso do caminhão e virou um objeto à parte
  (`d11_flatbed_prancha`), que o script do resource desliza e inclina. O desenho da 1.0.0 (osso `tow_arm`
  girado pelo nativo de braço de guincho) não movia a prancha no Enhanced e foi abandonado.
- Movimento: desliza cerca de 1,6 m para trás e inclina até 13,7 graus apoiada na ponta do chassi; para
  sozinha quando a ponta encosta no chão. 8 segundos o curso inteiro.
- Comando: Ctrl esquerdo abaixa e Shift esquerdo recolhe (motorista); pelo painel lateral do `d11_guincho`
  para quem está a pé.
- A colisão acompanha a prancha (na 1.0.0 ela ficava parada na posição fechada).
- Posição guardada no servidor (state bag `d11bed`): todos os jogadores veem a prancha no mesmo lugar.
- Exports para outros scripts: `bed`, `fraction`, `lowered`, `pose`, `clearance`, `moving`, `move` (cliente)
  e `set` (servidor).

- Corrigida a queda do jogo (`GTA5_Enhanced.exe+B79537`) quando um vidro do caminhão quebrava numa batida: os vidros
  ainda apontavam para o número de geometria que tinham antes de a prancha sair do modelo.

## 1.0.0 (2026-12-27)

- Primeira versão, com a prancha presa a um osso `tow_arm`. Não funcionou em jogo; substituída pela 1.1.0.
