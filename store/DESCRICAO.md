# Tático Navy: textos para a loja Connect IQ

Copiar cada bloco para o campo correspondente na página da app em
https://apps.garmin.com/developer ("Upload New Version"; ID `bb6ce6da46614968a877731dcc30a18d`,
assinar com a chave do OneDrive, ver o README). Escrito a 17/12/2026, com o Surf sem chave e o
Stencil analógico. Limite: 4000 caracteres por campo, só texto simples, sem "•" (a loja trata-o
como emoji e recusa o texto).

Manual de utilização em PDF: https://aroundwise.pt/uploads/manuais/tatico-navy.pdf
(fonte em `appleton-labs-site/manuais/tatico-navy.html`).

---

## Nome

Tático Navy

## Descrição curta (Português)

Quatro mostradores monocromáticos para o Instinct 3 Solar: Navy, Surf, Zulu e Stencil.

## Descrição (Português)

Tático Navy: quatro mostradores desenhados ao píxel para o ecrã de 1 bit do Instinct 3 Solar 45 mm. Cada um tem tema claro, escuro ou automático.

NAVY
Analógico sem ponteiros. A hora e os minutos leem-se no próprio anel de azimutes: na posição da hora, o azimute dá lugar à hora (às 17h20, o 150 passa a 17); na dos minutos, aos minutos, invertidos. Ao centro, a data e dois campos à escolha (por omissão, o próximo evento do calendário e os passos).

SURF
Para quem vive com o mar: ondulação com seta, altura, tendência para as 3 horas seguintes e período; gráfico da maré de 12 horas com as duas próximas marés; temperatura da água e do ar, pôr do sol e o vento da praia com rajada. Funciona sem chave nem conta. Opcional: posição fixa da praia e chave da Stormglass para marés astronómicas.

ZULU
Digital, com lettering stencil: DTG em UTC, dois campos à escolha (por omissão altitude e pressão) e uma janela com dois dados.

STENCIL
Analógico e minimalista: dois ponteiros finos, a data e a assinatura appleton. Não lê sensores nem meteorologia.

TAMBÉM
- Temas: automático (claro de dia, escuro de noite), claro, escuro ou automático invertido.
- Notificações: um sinal pisca enquanto houver notificações por ver.
- Campos à escolha: calendário, passos, bateria, temperatura, chuva, vento, altitude, pressão, nascer e pôr do sol, lua, azimute, coordenadas.
- Unidades de temperatura, velocidade, altitude, pressão e formato das coordenadas.
- Personalização no telemóvel (app Connect IQ) ou no próprio relógio.

PRIVACIDADE
Só o Surf pede dados à Internet, com a posição arredondada a cerca de 1 km, para o Open-Meteo (e para a Stormglass, se puser uma chave). Navy, Zulu e Stencil não enviam nada. Sem contas, publicidade nem estatísticas.

IMPORTANTE
As marés e o mar são previsões de modelo e não substituem as tabelas oficiais do Instituto Hidrográfico nem a observação no local.

Manual de utilização (PDF): aroundwise.pt/uploads/manuais/tatico-navy.pdf

Dados do Surf: Open-Meteo.com (CC BY 4.0); marés opcionais: Stormglass.

## Description (English)

Tático Navy: four watch faces drawn pixel by pixel for the 1-bit screen of the Instinct 3 Solar 45 mm. Each one has a light, dark or automatic theme.

NAVY
Analogue without hands. Hours and minutes are read on the bearing ring itself: at the hour position the bearing becomes the hour (at 17:20, 150 becomes 17); at the minute position it becomes the minutes, inverted. In the centre, the date and two fields of your choice (by default the next calendar event and steps).

SURF
For people who live by the sea: swell with arrow, height, trend for the next 3 hours and period; a 12-hour tide chart with the next two tides; water and air temperature, sunset and beach wind with gusts. Works with no key or account. Optional: a fixed beach position and a Stormglass key for astronomical tides.

ZULU
Digital, with stencil lettering: UTC date-time group (DTG), two fields of your choice (altitude and pressure by default) and a window with two values.

STENCIL
Minimal analogue: two thin hands, the date and the appleton signature. Reads no sensors or weather.

ALSO
- Themes: automatic (light by day, dark by night), light, dark or inverted automatic.
- Notifications: a mark blinks while there are unread notifications.
- Fields of your choice: calendar, steps, battery, temperature, rain, wind, altitude, pressure, sunrise and sunset, moon, bearing, coordinates.
- Units for temperature, speed, altitude, pressure and coordinate format.
- Set it up on the phone (Connect IQ app) or on the watch.

PRIVACY
Only Surf requests data, with your position rounded to about 1 km, from Open-Meteo (and Stormglass, if you add a key). Navy, Zulu and Stencil send nothing. No accounts, ads or analytics.

IMPORTANT
Tides and sea data are model forecasts and do not replace official tide tables or what you see on the spot.

User manual (PDF, Portuguese): aroundwise.pt/uploads/manuais/tatico-navy.pdf

Surf data: Open-Meteo.com (CC BY 4.0); optional tides: Stormglass.

## Novidades desta versão / What's new

PT: Surf sem chave: o mar e o vento vêm do Open-Meteo e as marés, sem chave, são calculadas e
acertadas às tabelas em Portugal continental (±5 min em Cascais e Lagos). Stencil passa a
analógico, com a data abaixo do centro. Com notificações por ver, um sinal pisca. Mais
robusto: sinal fixo se o relógio cortar a energia do mostrador e gravações protegidas.
EN: Surf with no key: sea and wind from Open-Meteo, and tides without a key are computed and
matched to the official tables in mainland Portugal (±5 min in Cascais and Lagos). Stencil is
now analogue, with the date below the centre. A mark blinks while there are unread
notifications. More robust: steady mark if the watch cuts the face's power budget, and safe
storage.

## Categoria e palavras-chave

Categoria: Watch Face
Palavras-chave: tactical, navy, surf, tide, maré, zulu, utc, stencil, instinct, monochrome,
analog, bearing, azimute

## Imagens

| Campo | Ficheiro |
|---|---|
| Ícone | `store/icon-500.png` (500 × 500) |
| Destaque | `store/hero-1440x720.jpg` (1440 × 720) |
| Capturas | `screenshot-navy-dark`, `navy-light`, `surf`, `surf-light`, `zulu-dark`, `zulu-light`, `stencil-dark`, `stencil-light` (500 × 500) |

---

## Preço

**Só se pode vender depois de resolver o Surf.** O Surf usa a API gratuita do Open-Meteo, que é
só para uso não comercial; um mostrador pago conta como uso comercial. Opções:

1. **Plano comercial do Open-Meteo** (https://open-meteo.com/en/pricing), com os pedidos a passar
   por um Cloudflare Worker que junta a chave (nunca dentro do `.iq`).
2. **Dividir**: Tático Navy pago com Navy, Zulu e Stencil; o Surf numa app grátis à parte (ID novo).
3. **Manter tudo grátis.**

Preço sugerido, depois de decidir: 1,99 (a Garmin fica com 15% do preço sem IVA). Pôr preço numa
app já aprovada retira-a da loja até nova revisão, e quem já a instalou passa a ter de a
comprar. Regras e passos em `appleton-labs-site/VENDA-APPS-GARMIN.md`.
