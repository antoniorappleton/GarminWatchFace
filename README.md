# Tático Navy

Mostrador monocromático de 176 × 176 px para o Garmin Instinct 3 Solar 45 mm.
O ecrã é 1-bit; fontes, marcas e ícones são recursos pixelizados gerados
por `tools/gen_assets.py`.

## Estilos

- **Navy** — analógico, tema claro, escuro ou automático, sem ponteiros nem
  eixo ao centro: dois triângulos periféricos (maior para os minutos, menor
  para as horas) deslizam ao longo do anel das marcas, círculo nas 12h, horas
  12/24 nas 3, 6 e 9 e azimute em graus nas restantes posições. Ao centro:
  data, próximo evento do calendário (hora e título, como o relógio os dá;
  `SEM EVENTOS` se não houver) e passos do dia. A janela superior fica sem
  dados: as marcas, o 030 e o 060 e os ponteiros veem-se através dela. O tema automático troca às 06:00 e às 18:00 (hora
  local) e pode ser claro de dia e escuro de noite, ou o inverso.
- **Surf** — digital, tema claro, escuro ou automático, dedicado às condições
  de surf: hora e data, ondulação (seta, altura e período), gráfico da maré
  de 12 h com as duas próximas marés, temperatura da água, pôr do sol e vento
  na janela superior. Valores em falta aparecem como `--`.
- **Zulu** — digital, tema claro, escuro ou automático, com campos de altitude
  e pressão, DTG em UTC, janela de azimute e serra por cima da assinatura.

Zulu e Surf permitem escolher os dados da janela superior. Também é
possível ocultar a assinatura e, no Zulu, o DTG e as coordenadas. O formato das
coordenadas pode ser graus/minutos inteiros (`N38 43`) ou minutos decimais
(`N3843.5`). As unidades de temperatura, altitude, pressão e velocidade são
configuráveis.

O mostrador não inicia o GPS. As coordenadas usam, por ordem: a atividade em
curso, o último ponto GPS do sistema (permissão de posicionamento), a última
posição guardada pelo mostrador e, por fim, o local da meteorologia vinda do
telemóvel (aproximado). Só sem nenhuma destas fontes aparecem marcadores.
Os mostradores analógicos não têm ponteiro dos segundos.

## Surf: dados da Stormglass

Ondulação, marés e temperatura da água vêm da [Stormglass](https://stormglass.io)
(API v2). Nas definições do mostrador, na app Connect IQ do telemóvel:

- **Surf: chave da Stormglass** — a chave pessoal (plano gratuito: 10 pedidos
  por dia). Sem chave não se faz nenhum pedido e aparece `KEY?` no lugar das
  próximas marés.
- **Surf: latitude/longitude da praia** — opcionais: posição fixa em graus
  decimais (`38.68` e `-9.34`; aceita vírgula). Vazias, usa a última posição
  conhecida do relógio. Basta, portanto, a chave.

Os pedidos só se fazem com o estilo Surf escolhido.

Um serviço em segundo plano (`source/SurfService.mc`) faz no máximo um pedido
por hora (de 5 em 5 minutos até chegarem os primeiros dados) e no máximo 8 por
24 horas: marés uma vez por dia (de -12 h a +48 h, alturas relativas ao LAT,
próximo do zero hidrográfico das tabelas portuguesas) e o mar de 4 em 4 horas
(ondulação principal e temperatura da água, fonte `sg`). Os dados ficam
guardados no relógio: sem telemóvel mantêm-se os últimos, e um `!` a seguir
ao período indica dados de mar com mais de 8 horas. Com a chave recusada
aparece `KEY?`; com o limite diário atingido, `QUOTA`. Enquanto não houver
marés, a mesma linha diz porquê: `GPS?` (sem posição), `ERRO n` (último erro
de rede ou do servidor) ou `A PEDIR`. Os dados chegam por partes: primeiro as
marés e, uns 5 minutos depois, o mar.

## Recursos gráficos

Para regenerar as fontes:

```powershell
python tools\gen_assets.py
```

O gerador requer Pillow e NumPy. A fonte DejaVu Sans Condensed Bold incluída em
`tools` é usada apenas para produzir os glifos bitmap.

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
de 1.8 m a 12 s, baixa-mar às 20:45 e preia-mar às 02:57. Zulu também está
disponível nos dois temas:

```powershell
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant ZuluLight
.\tools\run_design_simulator.ps1 -DeveloperKey "C:\caminho\para\developer_key" -Variant ZuluDark
```

As variantes de demonstração usam um ID Connect IQ de teste separado. O ID de
produção em `manifest.xml` mantém-se inalterado para não afetar a aplicação
publicada.

Não inclua a chave privada de programador no repositório.
