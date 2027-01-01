# Notas: dúvidas e esclarecimentos

## 2026-12-15: "appleton" a piscar com notificações

**Pedido:** com notificações, a assinatura `appleton` pisca, como o sinal dos outros estilos.

**Feito:** no Navy já piscava o triângulo das 12h e no Zulu o sol da serra; o Surf e o Stencil
não tinham sinal. Agora, nesses dois, `appleton` apaga-se nos segundos ímpares enquanto houver
notificações por ver. Em repouso, `onPartialUpdate` redesenha só essa área; no Stencil volta a
desenhar os ponteiros dentro dela, porque o dos minutos pode passar por cima de `appleton`.
No Surf, se a assinatura estiver desligada nas definições, não há sinal.

`bin/taticonavy.iq` gerado com a chave do OneDrive (ID `bb6ce6da…`).

**Por testar no relógio:** o piscar em repouso (o simulador não tem notificações).
**Para publicar:** "Upload New Version" com `bin/taticonavy.iq`.

## 2026-12-16: avaliação das melhorias ainda possíveis

**Pedido:** avaliar a fundo o que ainda se pode melhorar e anotar aqui.

**Estado:** 4 estilos (Navy, Zulu, Surf, Stencil), só o `instinct3solar45mm`, em
português, espanhol e inglês. O serviço de surf usa a chave Stormglass de cada utilizador.
A última versão (o "appleton" a piscar) está gerada, mas falta testá-la no relógio e
publicá-la (ver a nota de 15/12).

### Por ordem de prioridade

1. **Medir a bateria do piscar.** Com notificações, `onPartialUpdate` corre a cada
   segundo. A Garmin desliga o `onPartialUpdate` se a média passar o orçamento de
   energia. Nesse caso os segundos e o sinal deixam de aparecer sem aviso. Testar em
   repouso com uma notificação por ler durante 1 h. Comparar no Watch Battery
   (%/dia) um dia com notificações por ler e um dia sem. Se custar muito, piscar
   só no 1.º minuto e depois deixar o sinal fixo.
2. **Proteger as gravações do serviço.** O `SurfService.mc` chama `Storage.setValue`
   em 8 sítios sem `try/catch`. Com o armazenamento cheio, o serviço termina com erro.
   O pedido pode ter sido contado (`sgLog` é gravado antes de enviar) sem os dados
   serem guardados. Pouco esforço.
3. **Surf sem chave: o mar pelo Open-Meteo Marine.** Hoje, sem chave Stormglass, o
   Surf não mostra nada (`KEY?`). Quem instala pela loja raramente cria uma chave.
   O Open-Meteo Marine (sem chave, já usado no ATMOS IQ) dá a ondulação, o período e
   a temperatura da água. A Stormglass ficava só para as marés, com 1 pedido por dia
   em vez de 5 a 8, e a quota de 10 por dia deixava de ser um problema. É a melhoria
   que mais alarga o público do Surf. Esforço médio: o parser e o formato da cache
   do ATMOS servem de base.
4. **Marés: diferença entre o MLLW e o zero hidrográfico.** As alturas vêm do MLLW. A
   diferença para as tabelas do Instituto Hidrográfico é de alguns centímetros a
   decímetros. Comparar 3 ou 4 marés de Cascais com a tabela oficial. Se a diferença
   for estável, somar uma correção, ou dizer na descrição que as alturas são aproximadas.
5. **Mais relógios.** Só existe o Instinct 3 Solar 45 mm. O Instinct 3 Solar 50 mm e o
   Instinct 2/2X (176×176 e 176×176 com subecrã) usam o mesmo desenho com outras
   posições. Cada modelo novo precisa das capturas dos 4 estilos no simulador.
6. **Dividir `TaticoNavyView.mc` (1447 linhas).** Os 4 estilos estão no mesmo ficheiro.
   Uma classe ou um módulo por estilo (`NavyStyle`, `ZuluStyle`, `SurfStyle`,
   `StencilStyle`) reduz o risco de partir um estilo ao mexer noutro. Fazer antes do
   5.º estilo, se houver.
7. **Glance de surf ou complicação.** O Instinct 3 tem complicações: expor a próxima
   maré como complicação deixava outras apps e mostradores usá-la. Opcional.

### Por confirmar

- A versão de 15/12 (piscar) já foi enviada para a loja?
- Interessa o Surf funcionar sem chave (item 3)? Isso muda o texto da loja.

## 2026-12-16: segurança do relógio e dos dados (itens 1 e 2 da avaliação)

**Pedido:** começar as melhorias pelo Tático Navy, com cuidado sobretudo com a segurança do
relógio e dos dados.

**Verificado:**
- Não há segredos no histórico do git. A chave Stormglass só existe nas definições do
  relógio e só sai no cabeçalho `Authorization` dos pedidos HTTPS. Nunca é gravada em
  Storage nem escrita na consola. Só se guarda o `hashCode` da chave recusada.
- O `.gitignore` passou a cobrir também `developer_key*`, `*.pem` e `keystore.properties`.

**Feito:**
1. **Orçamento de energia (piscar).** Novo `TaticoNavyFaceDelegate` (em `TaticoNavyApp.mc`).
   Se a Garmin cortar o `onPartialUpdate` por excesso de energia, o sinal de notificações
   fica fixo. Antes, ficava a piscar só no `onUpdate` de minuto a minuto, e podia ficar
   apagado o minuto inteiro. A consola regista a média e o limite. A medição no relógio
   continua por fazer.
2. **Gravações protegidas.** `storeValue()` (em `SurfService.mc`) substitui os 12
   `Storage.setValue` do serviço e do mostrador. Com a memória cheia, devolve `false` em
   vez de fechar o mostrador. Se não conseguir gravar a contagem diária (`sgLog`), o
   pedido à Stormglass não sai, para a quota não ficar sem controlo.
3. **Menos escritas da posição.** O ecrã acompanha a posição a cada ~50 m, mas a posição
   gravada (só usada pelo serviço do Surf, que ignora menos de ~10 km) só muda a partir de
   ~1 km. A caminhar, isto evita uma escrita na memória do relógio por minuto.

**Testado:** compila a versão normal e as variantes Navy escuro, Stencil claro e Surf. O
Stencil escuro arranca no simulador com 39,4/59,9 KB.
`bin/taticonavy.iq` foi gerado com a chave do OneDrive.

**Por fazer no relógio:** instalar e ver o piscar em repouso com notificações. Na consola,
"Orcamento de energia excedido" quer dizer que o sinal passou a fixo.

**Decidido depois (ver abaixo):** item 3 (Surf sem chave pelo Open-Meteo). A posição da praia
passaria a ir também para o Open-Meteo, além da Stormglass. É uma decisão de
privacidade e muda o texto da loja.

### 16/12: Surf sem chave (Open-Meteo + Stormglass)

**Pedido:** Surf a funcionar sem chave da Stormglass, combinando as fontes para ter as
melhores previsões.

**Feito (`SurfService.mc`, `TaticoNavyView.mc`, `README.md`):**
1. **Mar e vento sempre do Open-Meteo**, com ou sem chave: ondulação, período, direção e
   água do Marine; vento, rajada e ar do Forecast (melhor modelo para o sítio). Sem quota,
   renova-se de 3 em 3 h (antes, de 4 em 4 h e a gastar Stormglass).
2. **Marés:** com chave, os extremos da Stormglass (MLLW), 1 pedido por dia. Sem chave, ou
   com a chave recusada ou sem quota, calculadas do nível do mar hora a hora do Open-Meteo
   (interpolação parabólica; ignora extremos a menos de 3 h ou 0,2 m do anterior). Em
   Portugal continental soma-se o nível médio (+2,0 m acima do zero hidrográfico).
   Noutros sítios, as alturas contam a partir da mais baixa das 48 h. Guarda-se a fonte
   (`"d"` 1 ou 2); com a chave a funcionar outra vez, as marés aproximadas são substituídas.
3. **Privacidade:** a posição sai com 2 casas (~1 km). Sem chave, o serviço só corre com o
   estilo Surf; nos outros estilos não sai nenhum pedido.
4. `KEY?` e `QUOTA` só aparecem com chave e, mesmo assim, as marés do Open-Meteo enchem a
   linha logo que cheguem.

**Testado no simulador** (sem chave, Carcavelos 38.68/-9.34, armazenamento limpo): marés
`codigo=200` com 16,2/28,5 KB no serviço; 5 min depois, o mar (2,2 m 10 s, vento 8-16 kt N,
ar e água). Preia ▲18:54 2,2 m e baixa ▼00:51 1,0 m. O mostrador fica em 42,9/59,9 KB.
A memória do pedido do mar não foi medida (o monkeydo desliga-se antes do 2.º evento),
mas não houve -402/-403.

**Falta no relógio (ver a revisão abaixo):** ver se as horas das marés batem com a tabela do Instituto
Hidrográfico (diferença esperada até ~10 min) e testar o caminho com chave.

`bin/taticonavy.iq` regenerado com a chave do OneDrive. A definição da chave diz agora "(opcional, marés)".

### 16/12 (revisão): marés sem chave comparadas com as tabelas

**Encontrado:** as marés calculadas do Open-Meteo vinham, em Portugal continental, cerca de
0,4 m abaixo e 33 min antes das tabelas. A nota anterior dizia "~10 min de erro" sem ter
sido medido.

**Medido:** 32 marés de 17 a 20/12/2026 em Cascais e Lagos, comparadas com as tabelas
(tide-forecast.com, em WET). As horas vinham sempre 28 a 38 min cedo, e a série do
Open-Meteo não tem média 0 (Carcavelos: -0,36 m).

**Corrigido (`onLevel`):**
1. Em Portugal continental, a altura soma `2,0 − média da série` (60 h, quase 5 marés),
   em vez de 2,0 fixo.
2. Às horas somam-se 33 min.
3. Preia e baixa-mar passam a alternar: dois extremos seguidos do mesmo tipo (ruído da
   meteorologia) ficam o mais marcado.

Resultado: ±5 min e ±0,1 m das tabelas. No simulador (Carcavelos) dá ▼01:24 1,4 m e
▲07:48 2,7 m, e a tabela dá 01:25 1,44 m e 07:51 2,80 m.

**Leixões fica por confirmar.** A referência do tide-forecast para Leixões não é
coerente: o atraso desce de 85 min para 5 min em 4 dias, o que não acontece numa maré
real. No relógio, convém comparar com a tabela do Instituto Hidrográfico, no Norte em
especial.

`bin/taticonavy.iq` gerado outra vez com a chave do OneDrive.


## 2026-12-17: textos da loja, manual em PDF e preço

**Pedido:** atualizar o site com a evolução das apps, preparar a venda na loja Connect IQ e fazer manuais de utilização para descarregar do aroundwise.pt.

**Feito:** textos da loja revistos em `store/` (descrição PT/EN, novidades, link do manual, secção "Preço"). Manual em PDF: https://aroundwise.pt/uploads/manuais/tatico-navy.pdf (fonte em `appleton-labs-site/manuais/`). Regras de venda da Garmin em `appleton-labs-site/VENDA-APPS-GARMIN.md`: a Garmin fica com 15% do preço sem IVA; a taxa anual (100 USD) e a candidatura a merchant estão por confirmar no portal.

**Decisão sugerida:** o Surf usa o Open-Meteo gratuito (não comercial): para vender, plano comercial, ou o Surf numa app grátis à parte, ou manter grátis. Ficha nova: store/DESCRICAO.md.


## 2026-12-21: há risco de falta de memória?

**Pedido:** ver, em todos os projetos, se há situações em que a memória possa dar erro.

**Resposta:** não se encontrou nenhuma no que foi medido. No simulador: mostrador no estilo Surf com
16,6 a 17,5 KB livres; serviço em 2.º plano com 11,0 KB (marés) e 10,6 KB (mar) livres ao
terminar. O código não mudou.

**Por medir:** os estilos Navy, Zulu e Stencil, o caminho com chave Stormglass, e o relógio.


## 2026-12-31: marés sem chave, os +33 min saíram

**Pedido:** o utilizador via preias-mar diferentes das do próprio Garmin, em dois sítios.

**Medido:** 7 dias (31/12 a 6/1) de tabelas de 9 portos (tide-forecast.com, WET, MLLW: Viana,
Leixões, Aveiro, Figueira, Peniche, Cascais, Sines, Lagos, Faro) contra o nível do mar do
Open-Meteo. Sem nenhum acerto das horas: ±5 min em Viana, Figueira, Peniche, Cascais, Sines e
Lagos; Aveiro -10 min, Faro -15 min; amplitude a ±6 %. Os +33 min de 16/12 punham a maré ~30 min
atrasada: pedidos outra vez, os dias 17-20/12 já batem com as tabelas (o Open-Meteo mudou os
dados). Leixões não serve de referência: o tide-forecast dá 2,45 m de amplitude (Viana, a
50 km, 1,52 m) e horas que saltam ±69 min.

**Corrigido (`onLevel`):** sem o atraso; a altura continua acima do zero hidrográfico
(2,0 − média da série). O ATMOS IQ passou a usar o mesmo zero (as duas apps dão agora as
mesmas horas e alturas). `bin/taticonavy.iq` gerado com a chave do OneDrive.

**Risco:** se o Open-Meteo voltar a mudar, as horas mudam com ele. A solução de fundo é a
previsão astronómica com as constantes harmónicas dos portos (como as tabelas e o Garmin).

## 2027-01-01: Zulu simplificado em Teko

**Pedido:** o Zulu muito mais limpo, só hora e data, em Teko 500 (ver
`docs/PROMPT_ZULU_TEKO.md`). O Antonio decidiu manter o `appleton` em baixo como sinal de
notificações (pisca, como no Surf e no Stencil); sai só a serra com o sol.

**Feito** (branch `feature/zulu-teko`; o Zulu antigo fica na tag `zulu-completo`, 3b71b27):
- Hora ao centro (centro da tinta em y = 112) em `zutime` (Teko 500, 84 px, algarismos de
  largura fixa): "00:00" ocupa 162 px (limite 164), de x = 7 a 169; os cantos do ecrã, nessa
  altura, só cortam fora de 3–173. Em 12 h, "H:MM" sem zero.
- Data na janela, sem disco: dia da semana e mês em `zusmall` (11 px), dia em `zuday` (26 px).
  O nome mais largo tem 17 px (limite 50). A caixa de `zusmall` começa no topo do acento: com
  `yoffset` negativo o relógio cortava o "Á" de "SÁB".
- Língua da data escolhida na vista (`systemLanguage`): espanhol, inglês ou, nas outras,
  português. Pastas `resources-spa`/`resources-eng` parciais davam ~50 avisos de strings em
  falta; por isso as três versões estão no `strings.xml` base (`ZuluDays*`, `ZuluMonths*`).
- Saíram: as definições `ZuluBubble1/2`, `ZuluField1/2`, `ShowDTG`, `ShowCoordinates` (menu
  do relógio, telemóvel, propriedades e strings, e `FieldCardinal`); as fontes `F46`,
  `Stencil34` e `F17` (só o Zulu as usava); a subjanela com dados, a serra e os dados 13–15
  (rumo cardinal, dia UTC, HHMMZ). Os valores antigos guardados no relógio já não se leem.
  No menu do relógio, formato das coordenadas e unidades deixam de aparecer no Zulu.
- Memória no simulador: 39,3 kB de 59,9 (antes 42,0). `.iq` de 85 KB (antes 92 KB).
- Navy, Surf e Stencil (claro e escuro): capturas do simulador antes (tag `zulu-completo`) e
  depois iguais à vista; as fontes destes estilos saem do gerador sem nenhuma diferença.

**Testado no simulador:** 24 h e 12 h (00:00, 8:08, 10:10, 12:00, 22:28, 23:59); datas SEX 01
JAN, DOM 20 DEZ, SÁB 31 DEZ em PT, ES (DOM 20 DIC, VIE 01 ENE) e EN (SAT 31 DEC); temas claro
e escuro. As larguras de todas as horas da lista e de todos os nomes foram medidas nas fontes.

**Por testar no relógio:** o `appleton` a piscar com notificações (o simulador não as tem) e
a leitura do Teko no ecrã real (pode pedir 1–2 px de ajuste).

`bin/taticonavy.iq` (cópia de `bin/zulu-teko/taticonavy.iq`, 85 KB) gerado a pedido do Antonio, com a chave do OneDrive
(ID `bb6ce6da…`). Para publicar: "Upload New Version" com esse ficheiro e as novidades de
`store/DESCRICAO.md`.
