![Encaixe: cada janela no lugar certo, com um arraste ou um atalho](docs/capa.png)

# Encaixe

App para macOS que organiza as janelas na tela. Arraste uma janela até a área desejada ou use um atalho do teclado.

## Recursos

- **11 mosaicos prontos**: de duas metades a quatro colunas, bons também para monitores ultrawide
- **Encaixe ao arrastar**: solte a janela sobre uma área do mosaico ou em uma borda da tela
- **Atalhos que você pode trocar** para metades, cantos, terços, maximizar, centralizar e restaurar
- **Mais de um monitor**: mande a janela para a tela ao lado
- **Espaço entre janelas** ajustável, de 0 a 40 px
- **Discreto**: funciona em segundo plano, com ou sem ícone na barra de menus

![Um atalho e a janela vai para o lugar](docs/atalhos.png)

## Atalhos principais

| Atalho | Ação |
|---|---|
| ⌃⌥ ← → ↑ ↓ | Metades da tela |
| ⌃⌥ U I J K | Cantos |
| ⌃⌥ D F G | Terços |
| ⌃⌥ E T | Dois terços |
| ⌃⌥ ↩ | Maximizar |
| ⌃⌥ C | Centralizar |
| ⌃⌥ ⌫ | Restaurar |
| ⌃⌥⌘ ← → | Mover para outra tela |

## Como instalar

Ainda não há um instalador pronto para baixar. Para compilar, você precisa do macOS 14 ou mais novo e do Xcode.

```bash
git clone https://github.com/galvaodeoliveirab/Encaixe.git
cd Encaixe
./build.sh --install
```

Na primeira vez, autorize o Encaixe em **Ajustes > Privacidade e Segurança > Acessibilidade**. É essa permissão que deixa o app mover as janelas.

## Tecnologias

Swift · SwiftUI · AppKit · API de Acessibilidade · Swift Package Manager
