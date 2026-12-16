import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Ponto de entrada do mostrador: o sistema chama getInitialView ao arrancar.
// Também é carregada pelo serviço em segundo plano do Surf (SurfService.mc),
// por isso tem a anotação (:background); a vista e o menu não vão para lá.
(:background)
class TaticoNavyApp extends Application.AppBase {

    private var _view = null;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        _view = new TaticoNavyView();
        surfSchedule(true);
        return [_view, new TaticoNavyFaceDelegate(_view)];
    }

    // Serviço em segundo plano do Surf (marés e mar da Stormglass).
    function getServiceDelegate() {
        return [new SurfService()];
    }

    // Resultado do serviço: grava em Storage e redesenha.
    function onBackgroundData(data) as Void {
        surfStore(data);
        if (_view != null) {
            _view.reloadSurf();
        }
        WatchUi.requestUpdate();
    }

    // Menu de definições no próprio relógio (personalizar mostrador).
    // Cada linha mostra a opção atual; selecionar passa à opção seguinte.
    // Só aparecem as definições que mudam alguma coisa no mostrador ativo
    // (a lista refaz-se ao voltar a abrir o menu depois de trocar de mostrador).
    function getSettingsView() {
        var menu = new WatchUi.Menu2({:title => Rez.Strings.AppName});
        var defs = settingDefs();
        var style = Application.Properties.getValue("Style");
        var bit = 1 << ((style instanceof Number && style >= 0 && style <= 3) ? style : 0);
        for (var i = 0; i < defs.size(); i++) {
            if ((defs[i][4] & bit) == 0) {
                continue;
            }
            var options = defs[i][2];
            if (defs[i][3]) {
                var enabled = Application.Properties.getValue(defs[i][0]) == true;
                menu.addItem(new WatchUi.ToggleMenuItem(defs[i][1], null, i, enabled, null));
            } else {
                var v = Application.Properties.getValue(defs[i][0]);
                if (!(v instanceof Number) || v < 0 || v >= options.size()) {
                    v = 0;
                }
                menu.addItem(new WatchUi.MenuItem(defs[i][1], options[v], i, null));
            }
        }
        return [menu, new TaticoNavySettingsDelegate()];
    }

    // Chamado quando as definições mudam (no relógio ou na app do telemóvel).
    function onSettingsChanged() as Void {
        // Só volta a tentar com uma chave nova; reajusta o agendamento.
        surfSettingsChanged();
        if (_view != null) {
            _view.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}

// Definições do menu do relógio: [chave, título, nomes das opções, interruptor,
// mostradores onde contam (1 Navy, 2 Zulu, 4 Surf, 8 Stencil)]. A chave e a praia do
// Surf são texto: só na app Connect IQ do telemóvel.
function settingDefs() {
    var themes = [Rez.Strings.ThemeAuto, Rez.Strings.ThemeLight, Rez.Strings.ThemeDark,
        Rez.Strings.ThemeAutoInverted];
    var coordinateFormats = [Rez.Strings.CoordDegreesMinutes, Rez.Strings.CoordDecimalMinutes];
    var navyFields = [Rez.Strings.FieldCalendar, Rez.Strings.FieldSteps, Rez.Strings.FieldBattery,
        Rez.Strings.FieldTemp, Rez.Strings.FieldRain, Rez.Strings.FieldWind, Rez.Strings.FieldAlt,
        Rez.Strings.FieldPressure, Rez.Strings.FieldSunrise, Rez.Strings.FieldSunset,
        Rez.Strings.FieldMoon, Rez.Strings.FieldAzimuth, Rez.Strings.FieldCoordinates,
        Rez.Strings.None];
    var bubbleFields = [Rez.Strings.FieldTemp, Rez.Strings.FieldRain, Rez.Strings.FieldWind,
        Rez.Strings.FieldMoon, Rez.Strings.FieldBattery, Rez.Strings.FieldAlt,
        Rez.Strings.FieldAzimuth, Rez.Strings.FieldCardinal, Rez.Strings.None];
    var fields = [Rez.Strings.FieldAlt, Rez.Strings.FieldPressure, Rez.Strings.FieldTemp,
        Rez.Strings.FieldRain, Rez.Strings.FieldWind, Rez.Strings.FieldSunrise,
        Rez.Strings.FieldSunset, Rez.Strings.FieldMoon, Rez.Strings.FieldAzimuth, Rez.Strings.None];
    return [
        ["Style", Rez.Strings.StyleTitle, [Rez.Strings.StyleNavy, Rez.Strings.StyleZulu,
            Rez.Strings.StyleSurf, Rez.Strings.StyleStencil], false, 15],
        ["Theme", Rez.Strings.ThemeTitle, themes, false, 15],
        ["ShowSignature", Rez.Strings.ShowSignatureTitle, [], true, 7],
        ["NavyField1", Rez.Strings.NavyField1Title, navyFields, false, 1],
        ["NavyField2", Rez.Strings.NavyField2Title, navyFields, false, 1],
        ["ZuluBubble1", Rez.Strings.ZuluBubble1Title, bubbleFields, false, 2],
        ["ZuluBubble2", Rez.Strings.ZuluBubble2Title, bubbleFields, false, 2],
        ["ZuluField1", Rez.Strings.ZuluField1Title, fields, false, 2],
        ["ZuluField2", Rez.Strings.ZuluField2Title, fields, false, 2],
        ["ShowDTG", Rez.Strings.ShowDTGTitle, [], true, 2],
        ["ShowCoordinates", Rez.Strings.ShowCoordinatesTitle, [], true, 2],
        ["CoordFormat", Rez.Strings.CoordFormatTitle, coordinateFormats, false, 3],
        ["TemperatureUnit", Rez.Strings.TemperatureUnitTitle,
            [Rez.Strings.UnitDevice, Rez.Strings.UnitCelsius, Rez.Strings.UnitFahrenheit], false, 7],
        ["AltitudeUnit", Rez.Strings.AltitudeUnitTitle,
            [Rez.Strings.UnitDevice, Rez.Strings.UnitMeters, Rez.Strings.UnitFeet], false, 3],
        ["PressureUnit", Rez.Strings.PressureUnitTitle,
            [Rez.Strings.UnitHpa, Rez.Strings.UnitInHg], false, 3],
        ["SpeedUnit", Rez.Strings.SpeedUnitTitle,
            [Rez.Strings.UnitKnots, Rez.Strings.UnitKmh], false, 7]
    ];
}

// Se o redesenho de segundo a segundo (o sinal de notificações a piscar) passar o
// orçamento de energia, a Garmin deixa de chamar onPartialUpdate até o mostrador
// reiniciar. O sinal passa a fixo: a piscar só no onUpdate de minuto a minuto, podia
// ficar apagado o minuto inteiro.
class TaticoNavyFaceDelegate extends WatchUi.WatchFaceDelegate {

    private var _view;

    function initialize(view) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPowerBudgetExceeded(info as WatchUi.WatchFacePowerInfo) as Void {
        System.println("Orcamento de energia excedido: media " + info.executionTimeAverage
            + " ms, limite " + info.executionTimeLimit + " ms; sinal fixo");
        _view.budgetExceeded();
    }
}

// Grava a escolha do menu de definições.
class TaticoNavySettingsDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        var def = settingDefs()[id];
        if (def[3]) {
            Application.Properties.setValue(def[0], (item as WatchUi.ToggleMenuItem).isEnabled());
        } else {
            var options = def[2];
            var v = Application.Properties.getValue(def[0]);
            v = (v instanceof Number) ? (v + 1) % options.size() : 0;
            Application.Properties.setValue(def[0], v);
            item.setSubLabel(options[v]);
        }
        Application.getApp().onSettingsChanged();
    }
}
