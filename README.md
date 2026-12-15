# Tático Navy

Mostrador monocromático de 176 × 176 px para o Garmin Instinct 3 Solar 45 mm.
O ecrã é 1-bit; fontes, marcas e ícones são recursos pixelizados gerados
por `tools/gen_assets.py`.

## Estilos

- **Navy** — analógico, tema claro, escuro ou automático, sem ponteiros:
  triângulo nas 12h e azimute em graus em todas as posições (000, 030, …,
  330). A hora lê-se no próprio anel: o azimute na posição da hora passa a
  ser a hora, em grande (às 17h20, o 150 passa a **17**; às 5h20, a **5**), e o
  da posição dos minutos passa a ser os minutos, em grande e invertido (o 120
  passa a **20**). Os minutos arredondam à marca de 5 em 5 mais próxima; se
  calharem na posição da hora, vão para a vizinha. Ao centro:
  a data, entre dois campos à escolha, por omissão o próximo evento do calendário
  e os passos do dia. A janela superior fica sem
  dados: as marcas, o 030 e o 060, a hora e os minutos veem-se através dela. O tema automático troca às 06:00 e às 18:00 (hora
  local) e pode ser claro de dia e escuro de noite, ou o inverso.
- **Surf** — digital, tema claro, escuro ou automático, dedicado às condições
  de surf: hora e data (com a temperatura do ar da praia no lugar do mês),
  ondulação (seta, altura com tendência ▲/▼ para as 3 h seguintes, e período),
  gráfico da maré de 12 h com as duas próximas marés, temperatura da água, pôr
  do sol (sem linhas a dividir os campos) e, na janela superior, vento da praia com rajada (ex. `12-18KT`).
  Sem previsão da Stormglass, a janela usa o vento do Garmin Weather. O ecrã é
  fixo: não tem campos configuráveis. Valores em falta aparecem como `--`.
- **Zulu** — digital, tema claro, escuro ou automático, com dois campos (por
  omissão altitude e pressão), DTG em UTC com dia e HHMMZ do mesmo tamanho e lettering stencil, janela com dois dados e serra por
  cima da assinatura.
- **Stencil** — analógico minimalista, tema claro, escuro ou automático: dois
  ponteiros finos (sem marcas), a data numa linha abaixo do centro (dia da
  semana, dia e mês, ex. `SEX 11 DEZ`) e `appleton`, sempre visível; os
  ponteiros passam por cima da data e de `appleton` com um contorno da cor do
  fundo. A subjanela fica sem dados: os ponteiros continuam através dela. Não
  lê sensores nem meteorologia e carrega só as suas três fontes. Data em
  Stardos Stencil Bold; `appleton` em Barlow Condensed SemiBold.

**Notificações:** com notificações por ver no relógio, um sinal pisca de segundo
a segundo: o triângulo das 12h (Navy), o sol da serra (Zulu) e `appleton`
(Surf e Stencil). Para quando a lista de notificações fica vazia.

## Personalizar

As definições estão na app Connect IQ do telemóvel (*Os meus dispositivos* →
Tático Navy → *Definições*) e no próprio relógio (personalizar mostrador). No
telemóvel aparece a lista completa, agrupada por mostrador; no relógio só
aparecem as definições que contam no mostrador escolhido (depois de trocar de
mostrador, volte a abrir o menu). Cada linha do relógio mostra a opção atual;
carregar passa à seguinte.

**Todos os mostradores**

- **Mostrador** — Navy analógico, Zulu digital, Surf ou Stencil analógico.
- **Tema** — automático (claro de dia, escuro de noite), claro, escuro ou
  automático invertido (escuro de dia). O dia vai das 06:00 às 17:59.
- **Mostrar assinatura** — o `appleton` (e, no Zulu, a serra).
- **Unidade: temperatura** — do dispositivo, Celsius ou Fahrenheit. No Surf
  vale para a água e para o ar.
- **Unidade: velocidade** — nós ou km/h (vento no Zulu, no Navy e no Surf).

**Navy**

- **Navy: campo de cima** e **Navy: campo de baixo** — as duas linhas acima e abaixo
  da data. Opções: calendário, passos, bateria, temperatura, chuva, vento,
  altitude, pressão, nascer do sol, pôr do sol, lua, azimute, coordenadas ou
  sem dados. Por omissão: calendário e passos. Os campos sem ícone próprio
  levam a sigla (`TEMP 14°`, `ALT 112m`); um texto comprido passa a letra
  pequena e, se ainda não couber, é cortado.
- O campo **calendário** mostra o próximo evento: a hora e, quando o relógio o
  dá, o título; `SEM EVENTOS` se não houver nenhum. A API do Connect IQ só
  garante a hora (complicação *Calendar Events*): o título aparece quando o
  relógio o põe num dos rótulos da complicação, e não aparece no Instinct 3,
  que só dá o nome genérico ("Next Event Time"), nunca mostrado.
- **Formato das coordenadas**, **Unidade: altitude** e **Unidade: pressão**
  contam quando esses dados estão num dos campos.

**Zulu**

- **Zulu: janela, linha 1/2** — dados da janela superior: temperatura, chuva,
  vento, lua, bateria, altitude, azimute, rumo cardinal ou sem dados.
- **Zulu: campo esquerdo/direito** — altitude, pressão, temperatura, chuva,
  vento, nascer ou pôr do sol, lua, azimute ou sem dados.
- **Zulu: mostrar DTG UTC** e **Zulu: mostrar coordenadas**.
- **Formato das coordenadas** — graus e minutos inteiros (`N38 43`) ou minutos
  decimais (`N3843.5`).
- **Unidade: altitude** (do dispositivo, metros ou pés) e **Unidade: pressão**
  (hPa ou inHg).

**Surf**

O ecrã é fixo. Só se configuram a chave da Stormglass e, opcionalmente, a
posição da praia (só no telemóvel, por serem texto; ver a secção seguinte),
além do tema, da assinatura e das unidades de temperatura e velocidade.

O mostrador não inicia o GPS. As coordenadas usam, por ordem: a atividade em
curso, o último ponto GPS do sistema (permissão de posicionamento), a última
posição guardada pelo mostrador e, por fim, o local da meteorologia vinda do
telemóvel (aproximado). Só sem nenhuma destas fontes aparecem marcadores.
Os mostradores analógicos não têm ponteiro dos segundos.

## Surf: dados da Stormglass

Ondulação, marés, temperatura da água e do ar e vento da praia vêm da [Stormglass](https://stormglass.io)
(API v2). Nas definições do mostrador, na app Connect IQ do telemóvel:

- **Surf: chave da Stormglass** — a chave pessoal (plano gratuito: 10 pedidos
  por dia). Sem chave não se faz nenhum pedido e aparece `KEY?` no lugar das
  próximas marés.
- **Surf: latitude/longitude da praia** — opcionais: posição fixa em graus
  decimais (`38.68` e `-9.34`; aceita vírgula). Vazias, usa a última posição
  conhecida do relógio. Basta, portanto, a chave.

Com a chave preenchida, os pedidos fazem-se em qualquer estilo (Navy, Zulu ou
Surf), para que ao mudar para o Surf os dados já lá estejam; com outro mostrador
de outra app ativo, a Garmin não corre o serviço. O mostrador gasta no máximo
8 pedidos por dia UTC (a quota da Stormglass recomeça à meia-noite UTC), e
normalmente 5: as marés uma vez por dia (cada pedido traz 48 h) e o mar de
6 em 6 h (cada pedido traz 12 h). Trocar de mostrador ou mudar outras
definições não gasta pedidos, porque os dados guardados continuam a servir.
Depois de uma chave recusada, só se volta a tentar com uma chave diferente.
O simulador e outra instalação do mostrador com a mesma chave gastam da mesma
quota.

Um serviço em segundo plano (`source/SurfService.mc`) faz no máximo um pedido
por hora (de 5 em 5 minutos até chegarem os primeiros dados) e no máximo 8 por
24 horas: marés uma vez por dia (de -12 h a +48 h, alturas relativas ao MLLW,
o datum da API mais próximo do zero hidrográfico das tabelas portuguesas) e o mar de 4 em 4 horas
(fonte `sg`). A Stormglass conta pedidos, não parâmetros: cada pedido do mar
traz, num só pedido, a previsão hora a hora das 12 h seguintes de ondulação
principal, temperatura da água e do ar, vento e rajada, e o mostrador mostra
sempre a hora atual. Se a resposta não couber na memória do serviço em segundo
plano, os pedidos seguintes passam a 6 h. Os dados ficam
guardados no relógio e mostram-se sempre os últimos, mesmo sem telemóvel ou
depois de mudar de posição (até o serviço os renovar); um `!` a seguir
ao período indica dados de mar com mais de 8 horas. Com a chave recusada
aparece `KEY?`; com o limite diário atingido, `QUOTA`. Enquanto não houver
marés, a mesma linha diz porquê: `GPS?` (sem posição), `ERRO n` (último erro
de rede ou do servidor) ou `A PEDIR`. Os dados chegam por partes: primeiro as
marés e, uns 5 minutos depois, o mar. Ao arrancar o mostrador ou mudar as
definições, o primeiro pedido sai logo (ou assim que passarem os 5 minutos
mínimos da Garmin entre eventos). Sem ligação ao telemóvel, o pedido não conta
para o limite e volta a tentar-se no evento seguinte.

## Recursos gráficos

Para regenerar as fontes:

```powershell
python tools\gen_assets.py
```

O gerador requer Pillow e NumPy. A fonte DejaVu Sans Condensed Bold incluída em
`tools` é usada apenas para produzir os glifos bitmap.

As fontes do Stencil vêm de `tools/fonts` (Google Fonts, licença SIL Open Font
License 1.1; o texto de cada licença está ao lado, em `OFL-*.txt`): Stardos
Stencil Bold (dia, dia da semana e mês) e Barlow Condensed SemiBold
(`appleton`); os ponteiros são desenhados. Para usar o Black Ops One, também
incluído, basta mudar `STENCIL_TTF` em `tools/gen_assets.py`.

## Loja Connect IQ

`store/` tem as imagens da loja: ícone de 500 × 500 (`icon-500.png`), destaque
de 1440 × 720 (`hero-1440x720.jpg`) e um ecrã de 500 × 500 por variante. São
geradas por `tools/store_images.py` a partir de capturas do simulador das
variantes de demonstração.

## Compilação

Abra o projeto no VS Code com a extensão Monkey C e escolha
`instinct3solar45mm`. `test.jungle` compila a variante de demonstração com
valores fixos da folha de produção; `monkey.jungle` compila a aplicação normal.
Para abrir qualquer variante de referência no simulador:

```powershell
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant NavyLight
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant NavyDark
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant Surf
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant SurfLight
```

Estas builds usam dados fixos; Navy (claro e escuro) mostra 10:07 de segunda,
16 de novembro, com reunião às 14:30 e 8 432 passos, e
Surf (escuro e claro) mostra segunda, 16 de novembro, às 16:33, com ondulação
de 1.9 m a subir e 12 s, vento de NO a 12-18 KT, ar a 19°, baixa-mar às 20:45 e preia-mar às 02:57. Zulu também está
disponível nos dois temas, e o Stencil (sexta, 11 de dezembro, 21:10) também:

```powershell
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant ZuluLight
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant ZuluDark
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant StencilDark
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant StencilLight
```

As variantes de demonstração usam um ID Connect IQ de teste separado. O ID de
produção em `manifest.xml` tem de se manter: a loja não reutiliza IDs, nem de
apps apagadas, e todas as versões têm de ser assinadas com a mesma chave.

Para gerar o pacote da loja:

```powershell
monkeyc -e -r -f monkey.jungle -y C:\caminho\para\developer_key -o bin\TaticoNavy.iq
```

Não inclua a chave privada de programador no repositório.

## Publicação atual — 6 de dezembro de 2026

A app da loja usa o ID `bb6ce6da46614968a877731dcc30a18d`, assinada com a chave
partilhada no OneDrive: `OneDrive\ProgramingCourse\GarminKey\developer_key`.
Usar este ID e esta chave em todas as atualizações, em qualquer computador
("Upload New Version" na página desta app).

Publicações anteriores, já sem uso: `8652d79c…` (6 de dezembro, ID ocupado), `fc2b4fe6…` (2 de dezembro, chave só no outro
computador, em `C:\Users\Antonio.Appleton\Tools\garmin-key`), `b9ee178f…`,
`47573a5a…` e anteriores.
