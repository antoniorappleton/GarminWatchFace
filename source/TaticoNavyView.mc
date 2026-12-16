import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// Tático Navy — mostradores táticos para o Instinct 3 Solar (176 x 176 px, 1 bit).
//
// Quatro estilos, escolhidos nas definições:
//   0 Navy  analógico, claro ou escuro: data e dois campos ao centro
//           (por omissão, próximo evento e passos);
//           sem ponteiros: anel de azimutes com a hora e os minutos em grande;
//           subjanela sem dados (o anel continua por baixo dela)
//   1 Zulu  digital, claro ou escuro
//   2 Surf  digital, claro ou escuro: ondulação, gráfico da maré, água,
//           pôr do sol e vento na subjanela
//   3 Stencil  analógico minimalista, claro ou escuro: dois ponteiros, a data
//           (abaixo do centro) e "appleton"; subjanela sem dados
//
// Com notificações por ver, cada estilo tem um sinal que pisca de segundo a segundo:
// o triângulo das 12h (Navy), o sol da serra (Zulu) e "appleton" (Surf e Stencil).
//
// As posições do Navy e do Zulu são as da folha de design (tatico-navy-folha.png),
// píxel a píxel; as do Surf, as da tabela do estilo Surf (ecrã de 176 px).
// Todo o texto, ícones e marcas vêm de fontes de píxeis geradas por
// tools/gen_assets.py; as setas e as curvas são desenhadas.
//
// Campos (ids usados em value() e nas definições):
//   0 altitude  1 pressão  2 temperatura  3 chuva  4 vento
//   5 nascer do sol  6 pôr do sol  7 lua  8 azimute  9 vazio
//   10 coordenadas  13 rumo cardinal  14 dia UTC  15 HHMMZ  18 bateria
//   25 próximo evento  26 passos  27 data ("SEG 16 NOV")
class TaticoNavyView extends WatchUi.WatchFace {

    private var _style = 0;
    private var _theme = 0;     // 0 auto (claro de dia), 1 claro, 2 escuro, 3 auto (escuro de dia)
    private var _dark = false;
    private var _fg = Graphics.COLOR_BLACK;
    private var _bg = Graphics.COLOR_WHITE;

    private var _showDTG = true;
    private var _showCoordinates = true;
    private var _coordFormat = 1;
    private var _showSignature = true;
    private var _temperatureUnit = 0;
    private var _altitudeUnit = 0;
    private var _pressureUnit = 0;
    private var _speedUnit = 0;
    private var _bubbleA = 2;
    private var _bubbleB = 3;
    private var _fieldA = 0;    // campos do Zulu
    private var _fieldB = 1;
    private var _navyA = 25;    // campos do Navy: acima e abaixo da data
    private var _navyB = 26;

    private var _f9 = null;
    private var _f13 = null;
    private var _f17 = null;
    private var _icons = null;
    private var _ring = null;   // só nos estilos analógicos
    private var _f28 = null;    // HHMMZ do Zulu; ondulação no Surf
    private var _f46 = null;
    private var _f22 = null;    // Surf: hora e xadrez da maré; Navy: hora e minutos

    private var _sx = 113;      // canto da caixa da subjanela (62 x 62 px)
    private var _sy = 7;
    private var _laidOut = false;

    // Stencil: fontes e textos da data já feitos (mudam uma vez por dia).
    private var _stDay = null;
    private var _stSmall = null;
    private var _stBrand = null;
    private var _stDate = -1;   // dia dos textos da data
    private var _stWeekday = "";
    private var _stMday = "";
    private var _stMonth = "";

    private var _cond = null;   // meteorologia e atividade, lidas uma vez por atualização
    private var _info = null;
    private var _loc = null;    // última posição conhecida [latitude, longitude]

    // Surf: definições e últimos dados da Stormglass (ver SurfService.mc).
    private var _hasKey = false;
    private var _spot = null;   // praia fixa [latitude, longitude], ou null
    private var _sgTides = null;
    private var _sgSea = null;
    private var _sgErr = null;
    private var _schedT = 0;    // última verificação do agendamento do serviço

    // Azimutes das 12 posições (0 = 12 h, "000"), em 9 px: centro x, topo y.
    private var _numerals = [88, 19, 123, 22, 145, 47, 150, 82, 145, 116,
        122, 142, 88, 144, 53, 142, 31, 117, 26, 82, 31, 47, 53, 22];
    // Centro dos números grandes da hora e dos minutos, por posição: x, y.
    // Nos lados ficam um pouco para dentro, livres das marcas do anel.
    private var _bigAt = [88, 23, 129, 32, 141, 54, 145, 88, 141, 121,
        120, 147, 88, 148, 56, 147, 35, 121, 31, 88, 38, 54, 56, 30];

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        if (WatchUi has :getSubscreen) {
            var sub = WatchUi.getSubscreen();
            if (demoValue(34, 3, false) == true) {
                sub = null;  // só em testes: relógio sem subjanela
            }
            if (sub != null) {
                _sx = sub.x;
                _sy = sub.y;
            }
        }
        _laidOut = true;
        loadSettings();
    }

    function onShow() as Void {
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        WatchUi.requestUpdate();
    }

    // Nos temas automáticos o dia vai das 06:00 às 17:59, hora local.
    private function applyTheme() as Void {
        var hour = System.getClockTime().hour;
        var night = hour < 6 || hour >= 18;
        _dark = _theme == 2 || (_theme == 0 && night) || (_theme == 3 && !night);
        _fg = _dark ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        _bg = _dark ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE;
    }

    // Lê as definições e carrega só as fontes do estilo ativo (a memória é curta).
    function loadSettings() as Void {
        _style = setting("Style", 3);
        var demo = demoValue(-1, 0, false);
        if (demo != null) {
            _style = demo;
        }
        _theme = setting("Theme", 3);
        demo = demoValue(-2, 0, false);
        if (demo != null) {
            _theme = demo ? 2 : 1;
        }
        applyTheme();
        _showDTG = propertyEnabled("ShowDTG", true);
        _showCoordinates = propertyEnabled("ShowCoordinates", true);
        _coordFormat = setting("CoordFormat", 1);
        _showSignature = propertyEnabled("ShowSignature", true);
        _temperatureUnit = setting("TemperatureUnit", 2);
        _altitudeUnit = setting("AltitudeUnit", 2);
        _pressureUnit = setting("PressureUnit", 1);
        _speedUnit = setting("SpeedUnit", 1);
        var bubbleFields = [2, 3, 4, 7, 18, 0, 8, 13, 9];
        // Navy: as duas linhas acima e abaixo da data; Zulu: janela e dois campos.
        // O Surf é fixo.
        var navyFields = [25, 26, 18, 2, 3, 4, 0, 1, 5, 6, 7, 8, 10, 9];
        _navyA = navyFields[setting("NavyField1", 13)];
        _navyB = navyFields[setting("NavyField2", 13)];
        _bubbleA = bubbleFields[setting("ZuluBubble1", 8)];
        _bubbleB = bubbleFields[setting("ZuluBubble2", 8)];
        _fieldA = setting("ZuluField1", 9);
        _fieldB = setting("ZuluField2", 9);
        _hasKey = surfKey() != null;
        _spot = surfSpot();
        reloadSurf();

        _ring = null;
        _f28 = null;
        _f46 = null;
        _f22 = null;
        _f9 = null;
        _f13 = null;
        _f17 = null;
        _icons = null;
        _stDay = null;
        _stSmall = null;
        _stBrand = null;
        _stDate = -1;
        if (!_laidOut) {
            return;  // ainda sem onLayout
        }
        if (_style == 3) {
            // Stencil: só as suas três fontes; as dos outros estilos ficam por carregar.
            _stDay = WatchUi.loadResource(Rez.Fonts.StDay);
            _stSmall = WatchUi.loadResource(Rez.Fonts.StSmall);
            _stBrand = WatchUi.loadResource(Rez.Fonts.StBrand);
            return;
        }
        _f9 = WatchUi.loadResource(Rez.Fonts.F9);
        _f13 = WatchUi.loadResource(Rez.Fonts.F13);
        _f17 = WatchUi.loadResource(Rez.Fonts.F17);
        _icons = WatchUi.loadResource(Rez.Fonts.Icons);
        if (_style == 1) {
            _f46 = WatchUi.loadResource(Rez.Fonts.Stencil34);
            return;
        }
        if (_style == 2) {
            _f28 = WatchUi.loadResource(Rez.Fonts.F28);    // altura e período da ondulação
            _f22 = WatchUi.loadResource(Rez.Fonts.F22);    // hora e xadrez da maré
            return;
        }
        _ring = WatchUi.loadResource(Rez.Fonts.Ring);
        _f22 = WatchUi.loadResource(Rez.Fonts.F22);    // hora e minutos em destaque
    }

    // Desenha sempre o ecrã inteiro (evita artefactos na subjanela).
    function onUpdate(dc as Dc) as Void {
        if (_theme == 0 || _theme == 3) {
            applyTheme();
        }
        // De 5 em 5 min, confirma que o serviço do Surf continua agendado
        // (repõe o intervalo depois de um evento imediato que não devolveu dados).
        var t = Time.now().value();
        if (t - _schedT >= 300 || t < _schedT) {
            _schedT = t;
            surfSchedule(false);
        }
        dc.setColor(_bg, _bg);
        dc.clear();
        var count = System.getDeviceSettings().notificationCount;
        _notify = count != null && count > 0;
        if (_style == 3) {
            drawStencil(dc);  // sem meteorologia nem atividade
            return;
        }
        _cond = Weather.getCurrentConditions();
        if (demoValue(24, _style, _dark) == true) {
            _cond = null;  // só em testes: relógio sem meteorologia
        }
        _info = Activity.getActivityInfo();
        if (_style == 2) {
            drawSurf(dc);
            drawSurfSubscreen(dc);
        } else if (_style == 1) {
            drawZulu(dc);
            drawSubscreen(dc);
        } else {
            drawAnalog(dc);  // inclui a subjanela
        }
        _cond = null;
        _info = null;
    }

    // ---------- Stencil ----------

    // Dois ponteiros finos ao centro, sem marcas; por baixo deles, a data e
    // "appleton"; subjanela sem dados. Os textos da data só se refazem quando muda o dia.
    private function drawStencil(dc as Dc) as Void {
        if (_stDay == null) {
            return;
        }
        var clock = System.getClockTime();
        var hour = clock.hour;
        var min = clock.min;
        var demo = demoValue(30, 3, _dark);
        if (demo != null) {
            hour = demo;
            min = demoValue(31, 3, _dark);
        }
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var wd = info.day_of_week as Number;
        var md = info.day;
        var mo = info.month as Number;
        var d = demoValue(32, 3, _dark);  // [dia da semana, dia, mês]
        if (d instanceof Array) {
            wd = d[0];
            md = d[1];
            mo = d[2];
        }
        var dateKey = mo * 32 + md;
        if (dateKey != _stDate) {
            _stDate = dateKey;
            // strings.xml: "DOM SEG ..." e "JAN FEV ...", 4 caracteres por nome.
            var names = WatchUi.loadResource(Rez.Strings.StencilDays) as String;
            _stWeekday = names.substring(wd * 4 - 4, wd * 4 - 1);
            _stMday = md.toString();
            names = WatchUi.loadResource(Rez.Strings.StencilMonths) as String;
            _stMonth = names.substring(mo * 4 - 4, mo * 4 - 1);
        }
        // As fontes do Stencil têm a altura da tinta: VCENTER centra o texto.
        // Data numa linha abaixo do centro ("SEX 11 DEZ"), "appleton" mais abaixo.
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var w1 = dc.getTextWidthInPixels(_stWeekday, _stSmall);
        var w2 = dc.getTextWidthInPixels(_stMday, _stDay);
        var w3 = dc.getTextWidthInPixels(_stMonth, _stSmall);
        var x = 88 - (w1 + w2 + w3 + 12) / 2;
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, 122, _stSmall, _stWeekday, just);
        dc.drawText(x + w1 + 6, 122, _stDay, _stMday, just);
        dc.drawText(x + w1 + w2 + 12, 122, _stSmall, _stMonth, just);
        if (!blinkOff()) {
            dc.drawText(88, 152, _stBrand, "appleton", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        // Ponteiros por cima de tudo (a subjanela fica sem dados: passam por ela).
        // O das horas avança com os minutos. Cada um leva um contorno da cor do
        // fundo, para se destacar da data e de "appleton".
        _stHa = ((hour % 12) * 60 + min) * Math.PI / 360.0;
        _stMa = min * Math.PI / 30.0;
        drawStencilHands(dc);
        // Eixo: disco cheio com um ponto do fundo, e um anel do fundo à volta.
        dc.setColor(_bg, _bg);
        dc.fillCircle(88, 88, 6);
        dc.setColor(_fg, _fg);
        dc.fillCircle(88, 88, 4);
        dc.setColor(_bg, _bg);
        dc.fillCircle(88, 88, 1);
    }

    private var _stHa = 0.0;    // ângulos dos ponteiros do último onUpdate (para onPartialUpdate)
    private var _stMa = 0.0;

    private function drawStencilHands(dc as Dc) as Void {
        drawHand(dc, _stHa, 46, 6, 4, true);
        drawHand(dc, _stMa, 72, 5, 2, true);
        drawHand(dc, _stHa, 46, 6, 4, false);
        drawHand(dc, _stMa, 72, 5, 2, false);
    }

    // Ponteiro afilado a partir do centro (88, 88): largura base na raiz e tip na
    // ponta, que é redonda. angle em radianos, a partir das 12h no sentido horário.
    // Com halo, desenha a mesma forma 2 px maior na cor do fundo.
    private function drawHand(dc as Dc, angle, len, base, tip, halo) as Void {
        var g = halo ? 2 : 0;
        var sx = Math.sin(angle);
        var cy = -Math.cos(angle);
        var px = -cy;   // perpendicular
        var py = sx;
        var b = base / 2.0 + g;
        var t = tip / 2.0 + g;
        var ex = 88 + sx * len;
        var ey = 88 + cy * len;
        var pts = [
            [88 + px * b, 88 + py * b],
            [ex + px * t, ey + py * t],
            [ex - px * t, ey - py * t],
            [88 - px * b, 88 - py * b]
        ];
        var c = halo ? _bg : _fg;
        dc.setColor(c, c);
        dc.fillPolygon(pts);
        dc.fillCircle(ex, ey, t);
    }

    // ---------- Navy ----------

    private function drawAnalog(dc as Dc) as Void {
        var clock = System.getClockTime();
        var hour = clock.hour;
        var min = clock.min;
        var demo = demoValue(16, _style, _dark);
        if (demo != null) {
            hour = demo;
            min = demoValue(17, _style, _dark);
        }

        // Anel das marcas (4 mosaicos), completo: a subjanela fica sem dados,
        // para se verem as marcas também nesse quarto.
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 4; i++) {
            text(dc, 88 * (i % 2), 88 * (i / 2), _ring, i.toString());
        }
        // Nas 12h, triângulo no lugar da marca grossa (13 px de base, ponta para fora).
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(84, 0, 9, 16);
        drawTriangle(dc, blinkOff());

        // Sem ponteiros: o anel só tem azimutes, e o da posição da hora passa a
        // ser a hora (17 às 17h, 5 às 5h) e o da posição dos minutos passa a ser
        // os minutos (arredondados à marca de 5 em 5 mais próxima), ambos
        // grandes; os minutos vão invertidos, para não se confundirem com a hora.
        var hourPos = hour % 12;
        var minPos = ((min + 2) / 5) % 12;
        if (minPos == hourPos) {
            // Na posição da hora: os minutos vão para a vizinha mais próxima
            // (o número continua a ser o minuto exato).
            minPos = (min % 5 >= 3 ? minPos + 11 : minPos + 1) % 12;
        }
        for (var p = 0; p < 12; p++) {
            if (p == hourPos || p == minPos) {
                continue;
            }
            centered(dc, _numerals[p * 2], _numerals[p * 2 + 1], _f9, (p * 30).format("%03d"));
        }
        _minAtTop = minPos == 0;  // a caixa dos minutos tapa o triângulo
        drawBigHour(dc, _bigAt[hourPos * 2], _bigAt[hourPos * 2 + 1], hour);
        drawBigMinutes(dc, _bigAt[minPos * 2], _bigAt[minPos * 2 + 1], min);
        if (_showSignature) {
            outlined(dc, (177 - dc.getTextWidthInPixels("appleton", _f9)) / 2, 31, _f9, "appleton");
        }

        // Data no centro; os dois campos mantêm as escolhas do utilizador.
        drawNavyField(dc, 53, 65, _navyA);
        var date = value(27);
        outlined(dc, (177 - dc.getTextWidthInPixels(date, _f13)) / 2, 79, _f13, date);
        drawNavyField(dc, 113, 95, _navyB);
    }

    // Triângulo das 12h: cheio, ou só o contorno na fase apagada do sinal de
    // notificações. Desenha só a sua própria área (13 linhas a partir de y = 2).
    private function drawTriangle(dc as Dc, hollow) as Void {
        for (var r = 0; r < 13; r++) {
            var w = 2 * (r / 2) + 1;
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(88 - r / 2, 2 + r, w, 1);
            if (hollow && r > 0 && r < 12 && w > 2) {
                dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(89 - r / 2, 2 + r, w - 2, 1);
            }
        }
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
    }

    // Campo do Navy centrado, com contorno: 13 px, ou 9 px (3 px mais abaixo)
    // se não couber em maxW; cortado se ainda assim não couber.
    private function drawNavyField(dc as Dc, y, maxW, id) as Void {
        if (id == 9) {
            return;
        }
        var str;
        var icon = null;
        if (id == 25 || id == 10) {
            str = value(id);
        } else if (id == 26) {
            str = value(26);
            icon = "p";
        } else if (id == 4 || id == 7) {
            str = value(id);
            icon = id == 4 ? fieldIcon(4) : value(12);
        } else {
            str = fieldLabel(id) + " " + fieldText(id);
        }
        var iconW = icon == null ? 0 : (icon.toCharArray()[0] >= 'M' ? 15 : 12);
        var font = dc.getTextWidthInPixels(str, _f13) + iconW <= maxW ? _f13 : _f9;
        while (str.length() > 1 && dc.getTextWidthInPixels(str, font) + iconW > maxW) {
            str = str.substring(0, str.length() - 1);
        }
        var left = (177 - iconW - dc.getTextWidthInPixels(str, font)) / 2;
        if (font == _f9) {
            y += 3;
        }
        if (icon != null) {
            text(dc, left, y + (font == _f13 ? 2 : -1), _icons, icon);
        }
        outlined(dc, left + iconW, y, font, str);
    }

    // Hora (0–23) em 22 px, com contorno, centrada em (cx, cy).
    private function drawBigHour(dc as Dc, cx, cy, hour) as Void {
        var str = hour.toString();
        // Algarismos de 22 px: do topo da linha + 5 ao topo + 21.
        outlined(dc, (2 * cx + 1 - dc.getTextWidthInPixels(str, _f22)) / 2, cy - 13, _f22, str);
    }

    // Minutos (00–59) em 22 px, invertidos numa caixa, centrados em (cx, cy).
    private function drawBigMinutes(dc as Dc, cx, cy, min) as Void {
        var str = min.format("%02d");
        var w = dc.getTextWidthInPixels(str, _f22);
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - w / 2 - 4, cy - 12, w + 7, 24, 4);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - w / 2 - 3, cy - 11, w + 5, 22, 3);
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        text(dc, (2 * cx + 1 - w) / 2, cy - 13, _f22, str);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
    }

    // ---------- Zulu ----------

    private function drawZulu(dc as Dc) as Void {
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        drawZuluField(dc, 46, _fieldA);
        drawZuluField(dc, 88, _fieldB);

        if (_showDTG) {
            // Dia e HHMMZ com a mesma altura de 34 px e pontes stencil.
            // 7 glifos de 21 px, mais 7 px entre a data e a hora: 154 px.
            // Xadrez alinhado ao ecrã: dia cinzento, hora sólida nos dois temas.
            var day = value(14);
            for (var i = 0; i < day.length(); i++) {
                var x = 12 + 21 * i;
                var first = (x + 77) % 2 == 1 ? 65 : 97;
                var digit = (first + day.substring(i, i + 1).toNumber()).toChar().toString();
                text(dc, x, 77, _f46, digit);
            }
            text(dc, 61, 77, _f46, value(15));
        }

        if (_showCoordinates) {
            centered(dc, 88, 121, _f13, value(10));
        }
        if (_showSignature) {
            text(dc, 60, 139, _icons, "m");
            if (blinkOff()) {
                drawSun(dc, false);
            }
            text(dc, 67, 158, _f9, "appleton");
        }
    }

    // Sol da serra (colunas 49–55, linhas 0–6 do ícone "m"): aceso ou apagado,
    // para o sinal de notificações. Nessa caixa o ícone só tem o sol.
    private function drawSun(dc as Dc, on) as Void {
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(109, 139, 7, 7);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        if (on) {
            dc.setClip(109, 139, 7, 7);
            text(dc, 60, 139, _icons, "m");
            dc.clearClip();
        }
    }

    // ---------- Sinal de notificações ----------
    //
    // Com notificações por ver, o triângulo das 12h (Navy), o sol da serra
    // (Zulu) e "appleton" (Surf e Stencil) piscam: apagados nos segundos ímpares.
    // O relógio só diz quantas notificações tem; o sinal para quando a lista fica
    // vazia. Em repouso, onUpdate só corre de minuto a minuto; onPartialUpdate
    // redesenha só a área do sinal a cada segundo.

    private var _notify = false;
    private var _minAtTop = false;  // Navy: minutos nas 12h, por cima do triângulo

    private var _budget = false;    // orçamento de energia excedido: sinal fixo

    function budgetExceeded() as Void {
        _budget = true;
        WatchUi.requestUpdate();
    }

    private function blinkOff() as Boolean {
        return _notify && !_budget && System.getClockTime().sec % 2 == 1;
    }

    function onPartialUpdate(dc as Dc) as Void {
        if (!_notify || _budget || (_style == 3 ? _stBrand == null : _f9 == null)) {
            return;
        }
        var off = System.getClockTime().sec % 2 == 1;
        if (_style == 3) {
            // "appleton" (14 px de altura, centrado em y = 152); o ponteiro dos minutos
            // pode passar por cima: redesenha-se dentro da mesma área.
            var w = dc.getTextWidthInPixels("appleton", _stBrand);
            dc.setClip(87 - w / 2, 144, w + 4, 17);
            dc.setColor(_bg, _bg);
            dc.fillRectangle(87 - w / 2, 144, w + 4, 17);
            if (!off) {
                dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
                dc.drawText(88, 152, _stBrand, "appleton", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
            drawStencilHands(dc);
            dc.clearClip();
        } else if (_style == 2 && _showSignature) {
            // "appleton" em baixo (9 px, topo em y = 161): nada mais nessa área
            var w = dc.getTextWidthInPixels("appleton", _f9);
            var x = (177 - w) / 2;
            dc.setClip(x, 161, w, 12);
            dc.setColor(_bg, _bg);
            dc.fillRectangle(x, 161, w, 12);
            if (!off) {
                dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
                text(dc, x, 161, _f9, "appleton");
            }
            dc.clearClip();
        } else if (_style == 0 && !_minAtTop) {
            dc.setClip(82, 2, 13, 12);  // linhas 0–11 do triângulo; a base fica
            drawTriangle(dc, off);       // (por baixo há o contorno da hora)
            dc.clearClip();
        } else if (_style == 1 && _showSignature) {
            dc.setClip(109, 139, 7, 7);
            drawSun(dc, !off);
            dc.clearClip();
        }
    }

    private function drawZuluField(dc as Dc, cx, id) as Void {
        if (id != 9) {
            // A seta do vento vai junto à sigla, para o valor não ficar mais largo.
            var label = fieldLabel(id);
            var arrow = id == 4 ? fieldIcon(id) : null;
            if (arrow != null) {
                var left = (2 * cx + 1 - dc.getTextWidthInPixels(label, _f9) - 12) / 2;
                text(dc, left, 30, _f9, label);
                text(dc, left + dc.getTextWidthInPixels(label, _f9) + 2, 31, _icons, arrow);
            } else {
                centered(dc, cx, 30, _f9, label);
            }
            centered(dc, cx, 40, _f13, fieldText(id));
        }
    }

    // ---------- Surf ----------
    //
    // Posições da tabela do estilo Surf. "Topo" é o topo dos algarismos e
    // maiúsculas; o texto desenha-se a partir do topo da caixa da fonte, por
    // isso subtrai-se o desvio dos algarismos: 2 px na f9, 3 px na f13.
    // f22 e f28: a linha de base fica em y + 21 e y + 26 (último píxel aceso uma linha acima).

    private function drawSurf(dc as Dc) as Void {
        var now = surfNow();
        var t = Gregorian.info(new Time.Moment(now), Time.FORMAT_SHORT);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);

        // Mar à hora atual, da previsão guardada (ver surfRow).
        var sea = surfSea();
        var row = surfRow(sea, now);

        // Hora (base y = 44) e data em português; com temperatura do ar da praia,
        // esta fica no lugar do mês (a linha de baixo já não tem espaço).
        text(dc, 26, 23, _f22, t.hour.format("%02d") + ":" + t.min.format("%02d"));
        var date = ["DOM", "SEG", "TER", "QUA", "QUI", "SEX", "SAB"][t.day_of_week - 1]
            + " " + t.day.toString() + " ";
        if (row != null && row[7] != null) {
            date += " AR " + tempText(row[7]) + "°";
        } else {
            date += ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"][t.month - 1];
        }
        text(dc, 26, 48, _f9, date);

        // Ondulação: seta para onde vai, altura com tendência e período (base y = 97).
        var height = "--";
        var period = "--";
        var unit = "s";
        var trend = 0;
        if (row != null) {
            // Dados de mar pedidos há mais de 8 h: "!" a seguir ao período.
            if (now - sea["r"] > 28800) {
                unit = "s!";
            }
            if (row[2] != null) {
                drawArrow(dc, 24, 86, 9, row[2] + 180);
            }
            if (row[0] != null) {
                height = row[0].format("%.1f");
                // Tendência: altura daqui a 3 h, se a previsão lá chegar (10 cm de margem).
                var later = surfRow(sea, now + 10800);
                if (later != null && later != row && later[0] != null) {
                    trend = later[0] - row[0] >= 0.1 ? 1 : (row[0] - later[0] >= 0.1 ? -1 : 0);
                }
            }
            if (row[1] != null) {
                period = round(row[1]).toString();
            }
        }
        var mx = bigWithUnit(dc, 42, height, "m");
        if (trend != 0) {
            // Triângulo de 7 px por cima do "m": ponta para cima a subir, para baixo a descer.
            for (var r = 0; r < 4; r++) {
                var w = 1 + 2 * r;
                dc.fillRectangle(mx + 4 - r, trend > 0 ? 75 + r : 81 - r, w, 1);
            }
        }
        bigWithUnit(dc, 108, period, unit);

        var tides = surfTides();
        drawTide(dc, now, tides);

        // Próximas duas marés.
        var next = [] as Array;
        if (tides != null) {
            for (var i = 0; i < tides.size() && next.size() < 2; i++) {
                if (tides[i][0] > now) {
                    next.add(tides[i]);
                }
            }
        }
        var status = surfStatus();
        if (status != null) {
            centered(dc, 88, 130, _f9, status);
        } else {
            drawTideLabel(dc, 22, next.size() > 0 ? next[0] : null);
            drawTideLabel(dc, 96, next.size() > 1 ? next[1] : null);
        }

        // Água: onda pequena e temperatura.
        for (var x = 40; x <= 54; x++) {
            var y = waveY(x);
            var yp = x > 40 ? waveY(x - 1) : y;
            dc.fillRectangle(x, y < yp ? y : yp, 1, (y - yp).abs() + 1);
        }
        var water = "--";
        if (row != null && row[3] != null) {
            water = tempText(row[3]) + "°";
        }
        surfText(dc, 59, 143, _f13, water);

        // Pôr do sol: meio disco sobre a linha do horizonte.
        dc.fillCircle(100, 153, 6);
        dc.setColor(_bg, _bg);
        dc.fillRectangle(93, 154, 15, 7);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(91, 153, 19, 1);
        surfText(dc, 112, 143, _f13, surfSunset());

        if (_showSignature && !blinkOff()) {
            centered(dc, 88, 161, _f9, "appleton");
        }
    }

    // Texto do Surf em 9 ou 13 px; "--" (valor em falta) desenha-se com dois traços
    // legíveis, porque o hífen das fontes pequenas é curto demais.
    private function surfText(dc as Dc, x, y, font, str) as Void {
        if (!str.equals("--")) {
            text(dc, x, y, font, str);
            return;
        }
        var big = font == _f13 ? 1 : 0;
        for (var i = 0; i < 2; i++) {
            dc.fillRectangle(x + (6 + big) * i, y + 4 + 3 * big, 4 + big, 2);
        }
    }

    private function surfTextWidth(dc as Dc, font, str) as Number {
        return str.equals("--") ? (font == _f13 ? 12 : 10) : dc.getTextWidthInPixels(str, font);
    }

    private function surfCentered(dc as Dc, cx, y, font, str) as Void {
        surfText(dc, (2 * cx + 1 - surfTextWidth(dc, font, str)) / 2, y, font, str);
    }

    // Número grande (28 px) com a unidade em 13 px, 2 px depois, na mesma linha de base.
    // Devolve o x da unidade.
    private function bigWithUnit(dc as Dc, x, str, unit) as Number {
        var ux = x + dc.getTextWidthInPixels(str, _f28) + 2;
        text(dc, x, 71, _f28, str);
        text(dc, ux, 84, _f13, unit);
        return ux;
    }

    // Onda da água: duas ondulações de 7 px, 2 px para cada lado de y = 151.
    private function waveY(x) as Number {
        return 151 - round(2 * Math.sin(2 * Math.PI * (x - 40) / 7.0));
    }

    // Gráfico da maré: de agora - 3 h a agora + 9 h, 12 px por hora (5 min por coluna).
    // Curva de 2 px, xadrez por baixo até à linha de base (y = 127), centro y = 117 ± 8 px.
    private function drawTide(dc as Dc, now, tides) as Void {
        var start = now - 10800;
        var ys = new [145];
        var any = false;
        if (tides != null && tides.size() > 1) {
            // Escala: mínimo e máximo dos extremos que delimitam a janela.
            var lo = null;
            var hi = null;
            for (var i = 0; i + 1 < tides.size(); i++) {
                if (tides[i + 1][0] >= start && tides[i][0] <= start + 43200) {
                    for (var j = i; j <= i + 1; j++) {
                        var h = tides[j][1];
                        lo = (lo == null || h < lo) ? h : lo;
                        hi = (hi == null || h > hi) ? h : hi;
                    }
                }
            }
            var k = 0;
            for (var x = 0; x < 145 && lo != null; x++) {
                var tt = start + x * 300;
                while (k + 2 < tides.size() && tides[k + 1][0] < tt) {
                    k++;
                }
                var a = tides[k];
                var b = tides[k + 1];
                if (tt >= a[0] && tt <= b[0] && b[0] > a[0]) {
                    var h = a[1] + (b[1] - a[1]) * (1 - Math.cos(Math.PI * (tt - a[0]) / (b[0] - a[0]))) / 2;
                    ys[x] = hi > lo ? 125 - round(16 * (h - lo) / (hi - lo)) : 117;
                    any = true;
                }
            }
        }

        if (any) {
            // Xadrez em bloco e, por cima, apaga-se coluna a coluna o que fica acima da curva.
            text(dc, 16, 109, _f22, "#");
            dc.setColor(_bg, _bg);
            for (var x = 0; x < 145; x++) {
                dc.fillRectangle(16 + x, 109, 1, ys[x] == null ? 18 : ys[x] - 109);
            }
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            for (var x = 0; x < 145; x++) {
                var y = ys[x];
                if (y != null) {
                    var yp = (x > 0 && ys[x - 1] != null) ? ys[x - 1] : y;
                    dc.fillRectangle(16 + x, y < yp ? y : yp, 1, (y - yp).abs() + 2);
                }
            }
        }
        dc.fillRectangle(16, 127, 145, 1);

        // Agora: traço vertical; com curva, anel sobre ela e o traço corta o xadrez.
        var yNow = ys[36];
        if (yNow == null) {
            dc.fillRectangle(52, 106, 1, 22);
            return;
        }
        dc.fillRectangle(52, 106, 1, yNow - 106);
        dc.setColor(_bg, _bg);
        dc.fillRectangle(52, yNow + 3, 1, 127 - yNow - 3);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(52, yNow, 3);
        dc.setColor(_bg, _bg);
        dc.fillCircle(52, yNow, 1);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
    }

    // Triângulo de 6 px (ponta para cima = preia-mar) e "HH:MM 0.0M", topo y = 132.
    private function drawTideLabel(dc as Dc, x, tide) as Void {
        if (tide == null) {
            surfText(dc, x + 9, 130, _f9, "--");
            return;
        }
        for (var r = 0; r < 6; r++) {
            var w = 2 + 2 * (r / 2);
            dc.fillRectangle(x + (6 - w) / 2, tide[2] == 1 ? 133 + r : 138 - r, w, 1);
        }
        var t = Gregorian.info(new Time.Moment(tide[0]), Time.FORMAT_SHORT);
        text(dc, x + 9, 130, _f9, t.hour.format("%02d") + ":" + t.min.format("%02d") + " "
            + tide[1].format("%.1f") + "M");
    }

    // Seta com traço de 3 px e ponta cheia, centrada em (cx, cy), a apontar
    // para o rumo dado (0 = cima, sentido dos ponteiros). Usa a cor atual.
    // Um só polígono de 7 pontos inteiros: arestas iguais em qualquer ângulo.
    private function drawArrow(dc as Dc, cx, cy, half, bearing) as Void {
        var a = Math.toRadians(bearing);
        var dx = Math.sin(a);
        var dy = -Math.cos(a);
        // [distância ao centro, desvio lateral]: cauda, pescoço, asa, ponta.
        var shape = [[-half, 1.2], [half - 7, 1.2], [half - 7, 5], [half, 0], [half - 7, -5],
            [half - 7, -1.2], [-half, -1.2]];
        var pts = [];
        for (var i = 0; i < shape.size(); i++) {
            var r = shape[i][0];
            var off = shape[i][1];
            pts.add([round(cx + r * dx - off * dy), round(cy + r * dy + off * dx)]);
        }
        dc.fillPolygon(pts);
    }

    // Subjanela do Surf: círculo cheio, seta do vento, velocidade (com rajada) e origem.
    // Vento da praia (Stormglass) quando há previsão; senão o do Garmin Weather.
    private function drawSurfSubscreen(dc as Dc) as Void {
        var cx = _sx + 31;
        var cy = _sy + 31;
        dc.setColor(_fg, _fg);
        dc.fillCircle(cx, cy, 31);
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        var row = surfRow(surfSea(), surfNow());
        var bearing;
        var speed;
        if (row != null && row[4] != null && row[5] != null) {
            bearing = row[5];
            var unit = _speedUnit == 1 ? "km/h" : "KT";
            speed = speedNumber(row[4]);
            if (row[6] != null && row[6] > row[4]) {
                speed += "-" + speedNumber(row[6]);
            }
            // Com rajada, a unidade só fica se couber no círculo.
            speed = dc.getTextWidthInPixels(speed + unit, _f13) <= 56 ? speed + unit : speed;
        } else {
            bearing = windBearing();
            speed = value(4);
            speed = speed.substring(0, 2).equals("--") ? "--" : speed;
        }
        var from = "--";
        if (bearing != null) {
            drawArrow(dc, cx, cy - 13, 8, bearing + 180);
            from = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"][((round(bearing) % 360 + 382) % 360) / 45];
        }
        surfCentered(dc, cx, cy - 2, _f13, speed);
        surfCentered(dc, cx, cy + 13, _f9, from);
    }

    // Velocidade em m/s convertida para a unidade das definições, sem unidade.
    private function speedNumber(ms) as String {
        return round(ms * (_speedUnit == 1 ? 3.6 : 1.94384)).toString();
    }

    // Pôr do sol de hoje na praia, em hora local: Weather.getSunset (API 3.3.0,
    // existe no Instinct 3) e, se não der resposta, a equação do sol.
    private function surfSunset() as String {
        var demo = demoValue(6, 2, _dark);
        if (demo != null) {
            return demo;
        }
        var v = sunString(false, surfPosition());
        return v.equals("--:--") ? "--" : v;
    }

    // Nascer ou pôr do sol de hoje na posição dada, em hora local ("HH:MM"):
    // Weather.getSunrise/getSunset e, se não derem resposta, a equação do sol.
    private function sunString(rise, pos) as String {
        if (pos == null) {
            return "--:--";
        }
        if (Weather has :getSunset) {
            var where = new Position.Location({:latitude => pos[0], :longitude => pos[1],
                :format => :degrees});
            var m = rise ? Weather.getSunrise(where, Time.now()) : Weather.getSunset(where, Time.now());
            if (m != null) {
                var t = Gregorian.info(m, Time.FORMAT_SHORT);
                return t.hour.format("%02d") + ":" + t.min.format("%02d");
            }
        }
        return sunTime(rise, pos);
    }

    // Posição da praia: SpotLat/SpotLon das definições; se vazias, a última conhecida.
    private function surfPosition() {
        return _spot != null ? _spot : location();
    }

    // Instante atual em segundos (fixo na build de demonstração).
    private function surfNow() as Number {
        var demo = demoValue(20, 2, _dark);
        return demo != null ? demo : Time.now().value();
    }

    // Relê os dados da Stormglass guardados (no arranque e quando chegam dados novos).
    function reloadSurf() as Void {
        if (_style != 2) {
            _sgTides = null;
            _sgSea = null;
            _sgErr = null;
            return;
        }
        _sgTides = Application.Storage.getValue("sgTides");
        _sgSea = Application.Storage.getValue("sgSea");
        _sgErr = Application.Storage.getValue("sgErr");
    }

    // Extremos da maré [[instante, altura m, 1 preia-mar / 0 baixa-mar], ...], por ordem; ou null.
    // Sem chave não há marés; com dados de outra posição mostram-se os últimos
    // guardados até o serviço os renovar.
    private function surfTides() {
        var demo = demoValue(21, 2, _dark);
        if (demo != null) {
            return demo;
        }
        var d = _sgTides;
        if (_hasKey && d instanceof Dictionary && d["x"] instanceof Array) {
            return d["x"];
        }
        return null;
    }

    // Previsão do mar {"r" pedido, "t" 1.ª hora, "x" [[...], ...]} (ver SurfService.mc); ou null.
    private function surfSea() {
        var demo = demoValue(22, 2, _dark);
        if (demo != null) {
            return demo;
        }
        var d = _sgSea;
        if (_hasKey && d instanceof Dictionary && d["x"] instanceof Array && d["x"].size() > 0) {
            return d;
        }
        return null;
    }

    // Hora da previsão mais próxima do instante t: [ondulação m, período s, origem °,
    // água °C, vento m/s, origem do vento °, rajada m/s, ar °C]. Depois do fim da
    // previsão fica a última hora; null sem previsão ou antes do início.
    private function surfRow(sea, t) {
        if (sea == null) {
            return null;
        }
        var x = sea["x"];
        var i = t - sea["t"] + 1800;
        if (i < 0) {
            return null;
        }
        i = i / 3600;
        return x[i < x.size() ? i : x.size() - 1];
    }

    // Aviso no lugar das próximas marés: "KEY?" sem chave ou com chave recusada,
    // "QUOTA" com o limite diário da Stormglass atingido; sem marés ainda,
    // "GPS?" sem posição, "ERRO n" com o último erro de rede ou "A PEDIR";
    // null se está tudo bem.
    private function surfStatus() {
        if (demoValue(20, 2, _dark) != null) {
            return null;
        }
        if (!_hasKey) {
            return "KEY?";
        }
        if (_sgErr instanceof String) {
            return _sgErr;
        }
        if (surfTides() != null) {
            return null;
        }
        if (surfPosition() == null) {
            return "GPS?";
        }
        var net = Application.Storage.getValue("sgNet");
        return net instanceof Number ? "ERRO " + net.toString() : "A PEDIR";
    }

    // Direção de onde sopra o vento, em graus, ou null.
    private function windBearing() {
        var demo = demoValue(23, 2, _dark);
        if (demo != null) {
            return demo;
        }
        return _cond != null ? _cond.windBearing : null;
    }

    // ---------- Subjanela ----------

    // Fundo invertido em relação ao mostrador.
    private function drawSubscreen(dc as Dc) as Void {
        var cx = _sx + 31;
        dc.setColor(_fg, _fg);
        dc.fillCircle(cx, _sy + 31, 31);
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);

        // Linha 1: fonte de 17 px, descendo de tamanho se não couber no círculo.
        // "Sem dados" (9) deixa a linha vazia.
        if (_bubbleA != 9) {
            drawBubbleTop(dc, cx);
        }
        if (_bubbleB != 9) {
            drawBubbleBottom(dc, cx);
        }
    }

    private function drawBubbleTop(dc as Dc, cx) as Void {
        var top = fieldText(_bubbleA);
        var icon = fieldIcon(_bubbleA);
        if (iconTextWidth(dc, _f17, top, icon) <= 48) {
            iconText(dc, cx, _sy + 11, _f17, top, icon);
        } else if (iconTextWidth(dc, _f13, top, icon) <= 52) {
            iconText(dc, cx, _sy + 14, _f13, top, icon);
        } else {
            iconText(dc, cx, _sy + 16, _f9, top, icon);
        }
    }

    // Linha 2: 13 px, ou 9 px se não couber.
    private function drawBubbleBottom(dc as Dc, cx) as Void {
        var bottom = fieldText(_bubbleB);
        var icon = fieldIcon(_bubbleB);
        if (iconTextWidth(dc, _f13, bottom, icon) <= 54) {
            iconText(dc, cx, _sy + 34, _f13, bottom, icon);
        } else {
            iconText(dc, cx, _sy + 36, _f9, bottom, icon);
        }
    }

    // Ícone que acompanha um campo: seta do vento.
    private function fieldIcon(id) {
        if (id == 4) {
            var arrow = value(11);
            return arrow.length() > 0 ? arrow : null;
        }
        return null;
    }

    private function iconTextWidth(dc as Dc, font, str, icon) as Number {
        var w = dc.getTextWidthInPixels(str, font);
        return icon == null ? w : w + (icon.toCharArray()[0] >= 'M' ? 15 : 12);
    }

    // Ícone + texto centrados em cx; o ícone fica alinhado ao meio dos algarismos.
    private function iconText(dc as Dc, cx, y, font, str, icon) as Void {
        var left = (2 * cx + 1 - iconTextWidth(dc, font, str, icon)) / 2;
        if (icon != null) {
            text(dc, left, y + iconOffset(font), _icons, icon);
            left += icon.toCharArray()[0] >= 'M' ? 15 : 12;
        }
        text(dc, left, y, font, str);
    }

    // Desvio vertical do ícone (10–11 px de altura) em relação ao topo da linha de texto.
    private function iconOffset(font) as Number {
        return font == _f9 ? 1 : (font == _f13 ? 3 : 5);
    }

    // ---------- Texto ----------

    private function text(dc as Dc, x, y, font, str) as Void {
        dc.drawText(x, y, font, str, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Centra em cx; com largura ímpar, o píxel a mais fica à esquerda (como na folha).
    private function centered(dc as Dc, cx, y, font, str) as Void {
        text(dc, (2 * cx + 1 - dc.getTextWidthInPixels(str, font)) / 2, y, font, str);
    }

    private function outlined(dc as Dc, x, y, font, str) as Void {
        if (str.length() == 0) {
            return;
        }
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 9; i++) {
            if (i != 4) {
                text(dc, x + i % 3 - 1, y + i / 3 - 1, font, str);
            }
        }
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        text(dc, x, y, font, str);
    }

    // ---------- Campos ----------

    private function fieldLabel(id) as String {
        if (id == 1 && _pressureUnit == 1) {
            return "INHG";
        }
        return ["ALT", "HPA", "TEMP", "CHUVA", "VENTO", "NASCER", "OCASO", "LUA",
            "AZ", "", "", "", "RUMO", "", "", "", "", "", "BATT"][id];
    }

    // Valor de um campo com a unidade (acrescenta o grau à temperatura e ao azimute).
    private function fieldText(id) as String {
        var v = value(id);
        return (id == 2 || id == 8) ? v + "°" : v;
    }

    // Texto de um dado. Os ids 10 e 13–16 são dados compostos do mostrador.
    private function value(id) {
        var demo = demoValue(id, _style, _dark);
        if (demo != null) {
            return demo;
        }
        var c = _cond;
        var v = null;
        if (id == 0) {
            v = altitude();
            if (v != null) {
                var feet = _altitudeUnit == 2 || (_altitudeUnit == 0
                    && System.getDeviceSettings().elevationUnits == System.UNIT_STATUTE);
                if (feet) {
                    return round(v * 3.28084).toString() + "ft";
                }
                return round(v).toString() + "m";
            }
        } else if (id == 1) {
            v = pressure();
            if (v != null) {
                if (_pressureUnit == 1) {
                    var hundredths = round(v / 3386.39 * 100);
                    return (hundredths / 100).format("%d") + "."
                        + (hundredths % 100).format("%02d");
                }
                return round(v / 100.0).toString();
            }
        } else if (id == 2) {
            if (c != null && c.temperature != null) {
                return tempText(c.temperature);
            }
        } else if (id == 3) {
            if (c != null && c.precipitationChance != null) {
                return c.precipitationChance.format("%d") + "%";
            }
            return "--%";
        } else if (id == 4) {
            if (c != null && c.windSpeed != null) {
                if (_speedUnit == 1) {
                    return round(c.windSpeed * 3.6).toString() + "km/h";
                }
                return round(c.windSpeed * 1.94384).toString() + "KT";
            }
            return _speedUnit == 1 ? "--km/h" : "--KT";
        } else if (id == 5 || id == 6) {
            return sunString(id == 5, location());
        } else if (id == 7 || id == 12) {
            // Idade da lua desde a lua nova de 6 de janeiro de 2000 (mês sinódico em segundos).
            var p = (Time.now().value() - 947182440) / 2551442.9;
            p = p - Math.floor(p);
            if (id == 12) {
                return (77 + (p * 8 + 0.5).toNumber() % 8).toChar().toString();
            }
            return round((1 - Math.cos(2 * Math.PI * p)) * 50).toString() + "%";
        } else if (id == 8 || id == 13) {
            v = _info != null ? _info.currentHeading : null;
            if (v != null) {
                var deg = (round(Math.toDegrees(v)) + 360) % 360;
                if (id == 8) {
                    return deg.format("%03d");
                }
                return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][((deg + 22) / 45) % 8];
            }
            return id == 8 ? "---" : "";
        } else if (id == 10) {
            v = location();
            if (v != null) {
                return formatDdm(v[0], "N", "S", "%02d") + " "
                    + formatDdm(v[1], "E", "W", "%03d");
            }
            return _coordFormat == 0 ? "N-- -- W--- --" : "N----.- W-----.-";
        } else if (id == 11) {
            // A seta aponta para onde o vento sopra (o rumo dado é de onde vem).
            if (c != null && c.windBearing != null) {
                return (65 + ((c.windBearing + 202) / 45) % 8).toChar().toString();
            }
            return "";
        } else if (id == 14 || id == 15) {
            var now = Time.now();
            var utc = Gregorian.utcInfo(now, Time.FORMAT_SHORT);
            if (id == 14) {
                return utc.day.format("%02d");
            }
            return utc.hour.format("%02d") + utc.min.format("%02d") + "Z";
        } else if (id == 18) {
            return System.getSystemStats().battery.format("%d") + "%";
        } else if (id == 25) {
            return nextEvent();
        } else if (id == 26) {
            var info = ActivityMonitor.getInfo();
            if (info != null && info.steps != null) {
                // Milhares separados por espaço: "8 432".
                var n = info.steps;
                return n >= 1000 ? (n / 1000).toString() + " " + (n % 1000).format("%03d") : n.toString();
            }
        } else if (id == 27) {
            var t = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
            return ["DOM", "SEG", "TER", "QUA", "QUI", "SEX", "SAB"][t.day_of_week - 1]
                + " " + t.day.toString() + " "
                + ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"][t.month - 1];
        } else {
            return "";
        }
        return "--";
    }

    // ---------- Dados ----------

    // Próximo evento do calendário (complicação do sistema, API 4.2). A API só
    // garante a hora; o título junta-se quando o relógio o dá num dos rótulos
    // desta ou de outra complicação de calendário. "SEM EVENTOS" se não houver.
    private function nextEvent() as String {
        var out = null;
        if (Toybox has :Complications) {
            try {
                var c = Complications.getComplication(
                    new Complications.Id(Complications.COMPLICATION_TYPE_CALENDAR_EVENTS));
                if (c != null && c.value != null) {
                    out = c.value.toString();
                    var title = eventTitle(c, out);
                    if (title == null) {
                        var it = Complications.getComplications();
                        var other = it.next();
                        while (other != null && title == null) {
                            if (other.getType() == Complications.COMPLICATION_TYPE_CALENDAR_EVENTS) {
                                title = eventTitle(other, out);
                            }
                            other = it.next();
                        }
                    }
                    if (title != null) {
                        out = out + " " + title;
                    }
                }
            } catch (e) {
                out = null;
            }
        }
        return out == null || out.length() == 0 ? "SEM EVENTOS" : out.toUpper();
    }

    // Título do evento num dos rótulos da complicação, se não for só o nome
    // da complicação ("NEXT EVENT", "CALENDAR"...) nem já estiver no valor.
    private function eventTitle(c, shown as String) {
        var labels = [c.longLabel, c.shortLabel];
        for (var i = 0; i < labels.size(); i++) {
            var t = labels[i];
            if (t instanceof String && t.length() > 0 && shown.find(t) == null
                    && !genericEventLabel(t.toUpper())) {
                return t;
            }
        }
        return null;
    }

    // Nomes genéricos que o sistema dá à complicação do calendário, em vez do
    // título (ex.: "Next Event Time" no Instinct 3).
    private function genericEventLabel(label as String) as Boolean {
        if (label.length() >= 4 && label.substring(0, 4).equals("CALE")) {
            return true;
        }
        var parts = ["NEXT EVENT", "UPCOMING EVENT", "PRÓXIMO EVENTO", "PROXIMO EVENTO"];
        for (var i = 0; i < parts.size(); i++) {
            if (label.find(parts[i]) != null) {
                return true;
            }
        }
        var names = ["EVENT", "EVENTS", "EVENTO", "EVENTOS", "AGENDA", "CAL", "EVT", "NEXT",
            "NEXT EVT", "UPCOMING", "TIME"];
        for (var i = 0; i < names.size(); i++) {
            if (label.equals(names[i])) {
                return true;
            }
        }
        return false;
    }

    // Temperatura (dada em graus Celsius) na unidade das definições, sem o grau.
    private function tempText(celsius) as String {
        var fahrenheit = _temperatureUnit == 2 || (_temperatureUnit == 0
            && System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE);
        return round(fahrenheit ? celsius * 9.0 / 5 + 32 : celsius).toString();
    }

    private function round(x) as Number {
        return Math.round(x).toNumber();
    }

    // Altitude em metros: atividade em curso ou último registo do sensor.
    private function altitude() {
        if (_info != null && _info.altitude != null) {
            return _info.altitude;
        }
        if ((Toybox has :SensorHistory) && (SensorHistory has :getElevationHistory)) {
            return latest(SensorHistory.getElevationHistory({:period => 10}));
        }
        return null;
    }

    // Registo válido mais recente do histórico: o último pode vir vazio.
    private function latest(history) {
        if (history != null) {
            for (var sample = history.next(); sample != null; sample = history.next()) {
                if (sample.data != null) {
                    return sample.data;
                }
            }
        }
        return null;
    }

    // Pressão em pascais, de preferência reduzida ao nível do mar.
    private function pressure() {
        var i = _info;
        if (i != null && (i has :meanSeaLevelPressure) && i.meanSeaLevelPressure != null) {
            return i.meanSeaLevelPressure;
        }
        if (i != null && (i has :ambientPressure) && i.ambientPressure != null) {
            return i.ambientPressure;
        }
        if ((Toybox has :SensorHistory) && (SensorHistory has :getPressureHistory)) {
            return latest(SensorHistory.getPressureHistory({:period => 10}));
        }
        return null;
    }

    // Última posição conhecida, em graus decimais [latitude, longitude], ou null.
    // Um mostrador não liga o GPS nem corre durante as atividades, por isso usa,
    // por ordem: a atividade em curso, o último ponto GPS do sistema, a posição
    // guardada e, por fim, o local da meteorologia vinda do telemóvel.
    private function location() {
        var fix = _info != null ? _info.currentLocation : null;
        if (fix == null) {
            var pos = Position.getInfo();
            if (pos != null && pos.accuracy != Position.QUALITY_NOT_AVAILABLE) {
                fix = pos.position;
            }
        }
        if (fix != null) {
            var deg = fix.toDegrees();
            // Sem ponto GPS, alguns relógios devolvem valores fora do globo.
            if (deg[0].abs() <= 90 && deg[1].abs() <= 180 && (_loc == null
                || (deg[0] - _loc[0]).abs() + (deg[1] - _loc[1]).abs() > 0.0005)) {
                _loc = [deg[0], deg[1]];
                saveLoc();
            }
        }
        if (_loc == null) {
            _loc = Application.Storage.getValue("loc");
        }
        if (_loc == null && _cond != null && _cond.observationLocationPosition != null) {
            // Grava-se também: é a posição que o serviço do Surf usa para os pedidos.
            var deg = _cond.observationLocationPosition.toDegrees();
            _loc = [deg[0], deg[1]];
            saveLoc();
        }
        return _loc;
    }

    // A posição no ecrã acompanha cada ~50 m; a gravada (só para o serviço do Surf, que
    // ignora diferenças abaixo de ~10 km) muda a partir de ~1 km. A caminhar, isto evita
    // uma escrita na memória do relógio a cada minuto.
    private var _savedLoc = null;

    private function saveLoc() as Void {
        if (_savedLoc == null) {
            _savedLoc = Application.Storage.getValue("loc");
        }
        if (!(_savedLoc instanceof Array) || _savedLoc.size() < 2
                || (_loc[0] - _savedLoc[0]).abs() + (_loc[1] - _savedLoc[1]).abs() > 0.01) {
            if (storeValue("loc", _loc)) {
                _savedLoc = _loc;
            }
        }
    }

    // Graus e minutos compactos: decimal ("N3843.5") ou inteiros ("N38 43").
    private function formatDdm(value, positive, negative, degFormat) as String {
        var tenths = round((value < 0 ? -value : value) * 600);  // décimos de minuto
        var degrees = tenths / 600;
        var minutes = tenths % 600;
        if (_coordFormat == 0) {
            var wholeMinutes = (minutes + 5) / 10;
            if (wholeMinutes == 60) {
                degrees += 1;
                wholeMinutes = 0;
            }
            return (value < 0 ? negative : positive) + degrees.format(degFormat)
                + " " + wholeMinutes.format("%02d");
        }
        return (value < 0 ? negative : positive) + degrees.format(degFormat)
            + (minutes / 10).format("%02d") + "." + (minutes % 10).toString();
    }

    // Hora local do nascer ou do pôr do sol na posição dada ("HH:MM").
    // Equação do nascer do sol, em dias desde 1 de janeiro de 2000 às 12h UTC.
    private function sunTime(rise, loc) as String {
        if (loc == null) {
            return "--:--";
        }
        var lat = Math.toRadians(loc[0]);
        var lonDays = loc[1] / 360.0d;
        // Dia do calendário local, para a meia-noite não trocar para a véspera.
        var days = (Time.now().value() + System.getClockTime().timeZoneOffset - 946728000) / 86400.0d;
        var noon = Math.floor(days + 0.5) - lonDays;          // meio-dia solar de hoje
        var m = Math.toRadians(357.5291d + 0.98560028d * noon);
        var l = m + Math.toRadians(1.9148 * Math.sin(m) + 0.02 * Math.sin(2 * m) + 282.9372);
        var transit = noon + 0.0053 * Math.sin(m) - 0.0069 * Math.sin(2 * l);
        var sinDec = Math.sin(l) * 0.39779;
        var cosHour = (-0.01454 - Math.sin(lat) * sinDec) / (Math.cos(lat) * Math.sqrt(1 - sinDec * sinDec));
        if (cosHour > 1 || cosHour < -1) {
            return "--:--";  // sol sempre acima ou abaixo do horizonte
        }
        var half = Math.acos(cosHour) / (2 * Math.PI);
        var when = 946728000 + ((rise ? transit - half : transit + half) * 86400 + 30).toNumber();
        var t = Gregorian.info(new Time.Moment(when), Time.FORMAT_SHORT);
        return t.hour.format("%02d") + ":" + t.min.format("%02d");
    }

    // Definição numérica entre 0 e max; qualquer outro valor conta como 0.
    private function setting(key, max) as Number {
        var v = Application.Properties.getValue(key);
        if (v instanceof Number && v >= 0 && v <= max) {
            return v;
        }
        return 0;
    }

    private function propertyEnabled(key, defaultValue) as Boolean {
        var value = Application.Properties.getValue(key);
        return value == null ? defaultValue : value == true;
    }
}

// Valores fixos da folha de design, para comparar o ecrã com ela.
// Só existem na build de teste (test.jungle); aqui não fazem nada.
(:live)
function demoValue(id, style, dark) {
    return null;
}
