# Prompt para o developer: Zulu simplificado em Teko

Pedido de 2027-01-01. Prompt pensado para este repositório (Tático Navy, Connect IQ,
Instinct 3 Solar 45 mm). Mock-up de referência: ver o fim do ficheiro.

## Contexto

O estilo **Zulu** (digital) mostra hoje dois campos configuráveis, o DTG em UTC (dia em
xadrez + HHMMZ, em `Stencil34`/`F46`), as coordenadas, a janela com dois dados e a serra
com "appleton". O Antonio quer um Zulu **muito mais limpo**: só a hora e a data, no estilo
do Stencil, com lettering **Teko**.

## Decisão já tomada pelo Antonio

- Simplificar o estilo **Zulu existente**, e não criar um 5.º estilo.
- Lettering: **Teko**, peso 500 (Google Fonts, licença OFL).

## Antes de alterar qualquer coisa

1. Lê `README.md`, `NOTAS.md` e `TaticoNavyView.mc` (`drawZulu`, `drawZuluField`, `drawSun`,
   `blinkOff`, carregamento das fontes em `onLayout`/`loadFonts`).
2. Cria a tag `zulu-completo` no commit atual, para o Zulu antigo ficar recuperável, e
   trabalha num branch novo (`feature/zulu-teko`). Não mexas nos estilos Navy, Surf e Stencil.
3. Mostra o plano (ficheiros e definições afetados, o que sai e o que fica) e **espera a
   confirmação do Antonio** antes de apagar definições ou strings.

## O que o Zulu passa a mostrar

**Só isto:**
- a hora, numa linha recta, centrada horizontalmente, em Teko;
- a data dentro da subjanela (dia da semana, dia, mês).

**Sai do Zulu:** os dois campos, o DTG/HHMMZ, as coordenadas, a serra, o "appleton" e os dados
da janela. Sem segundos, sem ponteiros, sem mais dados. Tema claro, escuro ou automático
continuam como estão, e o fundo da janela é igual ao do mostrador (sem disco nem anel).

**Notificações:** o Zulu perde o sol da serra, que era o sinal. Como não há mais nenhum
elemento, proponho **não haver sinal** neste estilo (fica a hora e a data). Confirma com o
Antonio antes de decidir outra coisa, e ajusta o texto que hoje diz que o Zulu pisca.

## Lettering: Teko

1. Instância estática do peso 500 (a fonte é variável):
   `fonttools varLib.instancer "Teko[wght].ttf" wght=500 -o Teko-Medium.ttf`
   Guarda o `.ttf` em `tools/fonts/` e junta `OFL-Teko.txt`, como já existe para as outras
   fontes.
2. Em `tools/gen_assets.py` acrescenta `ZULU_TTF` e duas fontes geradas com `ink_font`, como
   `stencil_fonts()` já faz:
   - `zutime`: `"0123456789:"`, ~87 px, `tabular` nos algarismos, `ref="0123456789"` (para
     `TEXT_JUSTIFY_VCENTER` centrar a tinta dos algarismos).
   - `zudate`: dia da semana e mês (`UPPER` + `ÁÇ`) a ~11 px e dia do mês (`DIGITS`) a ~26 px.
     Se dois tamanhos numa só fonte não servirem, usa duas fontes (como `stday` e `stsmall`).
3. Regra de tamanho: a hora mais larga possível (ex. 20:08, 22:28, 00:00) tem de caber em
   **≤ 164 px** de largura. Mede com o simulador e ajusta. Em 12 h, "H:MM" é mais estreito.
4. Regista as fontes em `resources/fonts/fonts.xml` com `antialias="false"` e corre
   `python tools/gen_assets.py`. Limpa as fontes que o Zulu deixar de usar (`F46`,
   `Stencil34`...) **só se mais nenhum estilo as usar**. O Navy, o Surf e o Stencil não podem
   perder nenhuma.
5. Atualiza o docstring de `gen_assets.py` e o cabeçalho do `TaticoNavyView.mc`.

## Layout (valores do mock-up: afina no simulador)

- Hora: centro horizontal x = 88; centro vertical da tinta dos algarismos y ≈ 112.
- Janela: usa as posições que o código já usa para a subjanela (centro ≈ (141, 41), raio
  ≈ 29). Dia da semana a y_janela − 16, dia do mês a y_janela + 1, mês a y_janela + 18. Cada
  linha com ≤ 50 px de largura: se exceder, reduz o tamanho.
- A hora não pode tocar na janela nem nos cantos cortados do ecrã.

## Dados

- Formato: `System.getDeviceSettings().is24Hour`. Em 24 h, "HH:MM" com zero à esquerda; em 12 h,
  "H:MM" sem zero, centrado. Reutiliza a lógica que o Surf e o Stencil já têm.
- Data em português, espanhol e inglês, com as strings que o projeto já tem. Se faltar alguma,
  acrescenta-a em `strings.xml` nas 3 línguas. Lembra-te de que `day_of_week` começa no
  domingo.
- `onUpdate` uma vez por minuto. Sem `onPartialUpdate` no Zulu, já que não pisca.

## Definições (`settings.xml`, `properties.xml`, `strings.xml`)

- Propõe remover `ZuluBubble1/2` e `ZuluField1/2` (e `ShowDTG`/`ShowCoordinates`, se só o Zulu
  as usar), e reportar quem lê cada uma antes de apagar.
- **Mostrar assinatura** deixa de contar no Zulu: confirma que o menu do relógio não a mostra
  para este estilo.
- O utilizador que já tenha estas definições guardadas não pode ter erros: valores antigos
  têm de ser ignorados sem falhar.

## Testes e verificação

- Atualiza `test/cases/zulu-dark` e `zulu-light` (e os `test-zulu-*.jungle` se preciso).
- Horas: 00:00, 01:11, 08:08, 10:10, 12:00, 20:08, 22:28, 23:59, em 24 h e 12 h.
- Datas: SEX 01 JAN, DOM 20 DEZ, SÁB 31 DEZ (o acento não pode ser cortado), nas 3 línguas.
- Temas claro e escuro. Capturas do simulador para `store/screenshot-zulu-dark.png` e
  `-light.png` (ver `tools/store_images.py`), e atualiza `store/DESCRICAO.md`.
- Confirma que o ecrã só mostra hora e data, que a memória cabe e que os outros 3 estilos
  compilam e se desenham como antes (capturas antes/depois).

## Documentação e entrega

- Atualiza a descrição do Zulu no `README.md` e acrescenta uma entrada em `NOTAS.md` com
  data, pedido, o que foi feito e o que fica por testar no relógio.
- Commits pequenos e claros. **Não geres** `bin/taticonavy.iq` nem publiques na loja sem o
  Antonio pedir. Não faças push para `main`: abre um pull request.
- Não pões chaves, chaves de developer nem dados pessoais no código (o `.gitignore` já cobre
  `developer_key*` e `*.pem`).

## Referência visual

Mock-up no Instinct 3 Solar: Teko 500, hora ~87 px a 22:28, data na janela 11/26/11 px.
Os tamanhos vêm de um mock-up que emula o ecrã a 1 bit, e o relógio real pode pedir um ou
dois pixels de ajuste.
