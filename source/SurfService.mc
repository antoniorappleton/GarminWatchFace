import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Dados de surf: o mar e o vento do Open-Meteo (sem chave) e as marés da Stormglass
// (API v2, com a chave pessoal) ou, sem ela, calculadas do nível do mar do Open-Meteo.
//
// Porquê esta combinação (16/12/2026):
// - Ondulação, período, direção e água: Open-Meteo Marine (modelos de ondas da Météo-France e
//   do ECMWF); vento, rajada e ar: Open-Meteo Forecast (o melhor modelo para o sítio, de alta
//   resolução em Portugal). Sem quota: renova-se de 3 em 3 h, mais fresco do que a Stormglass
//   (10 pedidos por dia) permitia.
// - Marés: a Stormglass dá os extremos astronómicos em MLLW (perto do zero das tabelas), num
//   pedido por dia. Sem chave (ou com ela recusada ou sem quota), extremos calculados do nível do
//   mar hora a hora do Open-Meteo (maré + meteorologia). Em Portugal continental, corrigidos
//   para as tabelas (nível médio 2,0 m acima do zero hidrográfico): comparados a 31/12 com as
//   tabelas de 9 portos, ±5 min (Aveiro e Faro até 15 min) e ±0,1 m. Noutros sítios, sem correção.
//
// Privacidade: a posição sai com 2 casas decimais (~1 km). Sem chave, o serviço só corre com o
// estilo Surf ativo (quem usa os outros estilos não envia a posição a ninguém).
//
// Um mostrador não pode fazer pedidos web: SurfService corre em segundo plano (32 kB de memória
// no Instinct 3) e devolve um dicionário pequeno por Background.exit(); a app grava-o com
// surfStore(). Por evento: as marés (um pedido) ou o mar (Marine e depois Forecast).
//
// Application.Storage:
//   sgTides  {"t" pedido, "d" 1 Stormglass (MLLW) / 2 Open-Meteo (aproximadas), "l" [lat, lon],
//            "x" [[instante, altura m, 1 preia / 0 baixa], ...]}
//   sgSea    {"r" pedido, "t" instante da 1.ª hora, "l" [lat, lon], "x" [[hora a hora:
//            ondulação m, período s, origem °, água °C, vento m/s, origem do vento °,
//            rajada m/s, ar °C], ...]} (valores em falta = null)
//   sgLog    instantes dos pedidos à Stormglass no dia UTC atual (máx. SG_MAX_PER_DAY)
//   sgTry    instante da última tentativa de marés; sgTrySea, a do mar
//   sgErr    "KEY?" ou "QUOTA" (Stormglass); sgErrT instante do erro
//   sgKeyH   hashCode da chave recusada (só se volta a tentar com uma chave nova)
//   sgNet    último código de erro de rede ou do servidor, só para o aviso no mostrador
//   sgSmall  true depois de uma resposta grande demais (-402/-403): marés de -6 h a +24 h
//   loc      última posição conhecida, gravada pelo mostrador
// A chave nunca é escrita em Storage nem na consola: só segue no cabeçalho do pedido.

const SG_MAX_PER_DAY = 8;       // Stormglass: o plano gratuito permite 10 (marés: 1 por dia)
const SG_RESERVE = 3;           // renovar por mudança de posição só com mais folga do que esta
const TIDES_MAX_AGE = 86400;    // 24 h (cada pedido traz 48 h de marés)
const SEA_MAX_AGE = 10800;      // 3 h (cada pedido traz 12 h de previsão)
const TIDES_RETRY = 3600;       // 1 h entre tentativas de marés (3 h na Stormglass)
const SG_TIDES_RETRY = 10800;
const SEA_RETRY = 3600;         // 1 h entre tentativas do mar
const SEA_HOURS = 12;           // previsão do mar guardada, hora a hora
const OM_MARINE = "https://marine-api.open-meteo.com/v1/marine";
const OM_FORECAST = "https://api.open-meteo.com/v1/forecast";

// Chave da Stormglass das definições, ou null se vazia.
(:background)
function surfKey() {
    var key = Application.Properties.getValue("StormglassKey");
    return (key instanceof String && key.length() > 0) ? key : null;
}

// Posição fixa da praia (SpotLat/SpotLon), ou null se vazia ou inválida.
// Aceita vírgula ou ponto decimal ("38,68" ou "38.68").
(:background)
function surfSpot() {
    var lat = surfCoord(Application.Properties.getValue("SpotLat"));
    var lon = surfCoord(Application.Properties.getValue("SpotLon"));
    if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
        return [lat, lon];
    }
    return null;
}

(:background)
function surfCoord(s) {
    if (!(s instanceof String) || s.length() == 0) {
        return null;
    }
    var chars = s.toCharArray();
    var clean = "";
    for (var i = 0; i < chars.size(); i++) {
        if (chars[i] != ' ') {
            clean += chars[i] == ',' ? "." : chars[i].toString();
        }
    }
    return clean.toFloat();
}

// Dados guardados para outra posição (mais de ~10 km de diferença) não servem.
(:background)
function surfMoved(saved, pos) as Boolean {
    return !(saved instanceof Array) || pos == null
        || (saved[0] - pos[0]).abs() + (saved[1] - pos[1]).abs() > 0.1;
}

// Application.Storage.setValue sem fechar o mostrador nem o serviço: com a memória
// cheia (ou um valor recusado) devolve false e mantêm-se os dados que havia.
(:background)
function storeValue(key as String, value) as Boolean {
    try {
        Application.Storage.setValue(key, value);
        return true;
    } catch (e) {
        System.println("Storage " + key + ": " + e.getErrorMessage());
        return false;
    }
}

(:background)
class SurfService extends System.ServiceDelegate {

    private var _pos = null;
    private var _kind = 0;   // 1 marés, 2 mar
    private var _sg = false; // marés da Stormglass
    private var _first = null;
    private var _rows = null;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var key = surfKey();
        _pos = surfSpot();
        if (_pos == null) {
            _pos = Application.Storage.getValue("loc");
        }
        var now = Time.now().value();
        _sg = key != null && sgAvailable(now);
        _kind = _pos == null ? 0 : nextRequest(now);
        if (_kind == 0) {
            Background.exit(null);
            return;
        }
        storeValue(_kind == 1 ? "sgTry" : "sgTrySea", now);
        var lat = _pos[0].format("%.2f");
        var lon = _pos[1].format("%.2f");
        if (_kind == 1 && _sg) {
            // Conta já ao enviar: se o serviço for terminado antes da resposta, o pedido pode
            // ter chegado ao servidor. Sem conseguir gravar a contagem (memória cheia), o pedido
            // não sai: a quota diária da Stormglass deixaria de estar controlada.
            var log = todayLog(now);
            log.add(now);
            if (!storeValue("sgLog", log)) {
                Background.exit(null);
                return;
            }
            var small = Application.Storage.getValue("sgSmall") == true;
            // Alturas relativas ao MLLW: a API só aceita MLLW ou MSL (por omissão),
            // e o MLLW é o mais próximo do zero hidrográfico das tabelas portuguesas.
            Communications.makeWebRequest("https://api.stormglass.io/v2/tide/extremes/point",
                {"lat" => lat, "lng" => lon, "datum" => "MLLW",
                 "start" => now - (small ? 21600 : 43200), "end" => now + (small ? 86400 : 172800)},
                {:method => Communications.HTTP_REQUEST_METHOD_GET, :headers => {"Authorization" => key},
                 :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
                method(:onTides));
        } else if (_kind == 1) {
            om(OM_MARINE, lat, lon, "sea_level_height_msl", 12, 48, method(:onLevel));
        } else {
            om(OM_MARINE, lat, lon, "swell_wave_height,swell_wave_period,swell_wave_direction,sea_surface_temperature",
                0, SEA_HOURS, method(:onMarine));
        }
    }

    // Stormglass utilizável: chave aceite, com quota hoje e pedidos livres no orçamento.
    private function sgAvailable(now as Number) as Boolean {
        var err = Application.Storage.getValue("sgErr");
        if ("KEY?".equals(err)) {
            return false;   // espera por uma chave nova (a app limpa o erro ao mudar as definições)
        }
        if ("QUOTA".equals(err) && sameUtcDay(Application.Storage.getValue("sgErrT"), now)) {
            return false;   // a quota da Stormglass só volta no dia UTC seguinte
        }
        return todayLog(now).size() < SG_MAX_PER_DAY;
    }

    private function om(url as String, lat as String, lon as String, vars as String, past as Number,
                        ahead as Number, cb as Method) as Void {
        var p = {"latitude" => lat, "longitude" => lon, "hourly" => vars, "forecast_hours" => ahead,
                 "timeformat" => "unixtime", "timezone" => "GMT", "wind_speed_unit" => "ms"};
        if (past > 0) {
            p["past_hours"] = past;
        }
        Communications.makeWebRequest(url, p, {:method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON}, cb);
    }

    // 1 marés, 2 mar, 0 nada.
    private function nextRequest(now as Number) as Number {
        var tides = Application.Storage.getValue("sgTides");
        // Dados de outra posição: sem a Stormglass renovam-se logo; com ela, só com folga no
        // orçamento (uma posição aproximada que oscila não gasta a quota do dia).
        var moved = (!_sg || todayLog(now).size() < SG_MAX_PER_DAY - SG_RESERVE)
            && surfMoved(tides instanceof Dictionary ? tides["l"] : null, _pos);
        var needTides = !(tides instanceof Dictionary) || !(tides["t"] instanceof Number)
            || now - tides["t"] > TIDES_MAX_AGE || futureCount(tides["x"], now) < 2 || moved
            || (_sg && tides["d"] != 1);   // chave nova: passa às marés da Stormglass
        if (needTides && waited("sgTry", now, _sg ? SG_TIDES_RETRY : TIDES_RETRY)) {
            return 1;
        }
        var sea = Application.Storage.getValue("sgSea");
        var needSea = !(sea instanceof Dictionary) || !(sea["x"] instanceof Array)
            || !(sea["r"] instanceof Number) || now - sea["r"] > SEA_MAX_AGE || surfMoved(sea["l"], _pos);
        if (needSea && waited("sgTrySea", now, SEA_RETRY)) {
            return 2;
        }
        return 0;
    }

    // Já passaram gap segundos desde a última tentativa gravada em key?
    private function waited(key as String, now as Number, gap as Number) as Boolean {
        var t = Application.Storage.getValue(key);
        return !(t instanceof Number) || now - t >= gap || now < t;
    }

    private function futureCount(list, now) as Number {
        var n = 0;
        if (list instanceof Array) {
            for (var i = 0; i < list.size(); i++) {
                if (list[i] instanceof Array && list[i][0] instanceof Number && list[i][0] > now) {
                    n++;
                }
            }
        }
        return n;
    }

    private function sameUtcDay(t, now) as Boolean {
        return t instanceof Number && t / 86400 == now / 86400;
    }

    // Pedidos à Stormglass enviados no dia UTC atual.
    private function todayLog(now as Number) as Array {
        var log = Application.Storage.getValue("sgLog");
        var out = [];
        if (log instanceof Array) {
            for (var i = 0; i < log.size(); i++) {
                if (sameUtcDay(log[i], now)) {
                    out.add(log[i]);
                }
            }
        }
        return out;
    }

    // Sem ligação ao telemóvel o pedido nunca saiu: apaga-se a tentativa (volta a pedir no
    // evento seguinte) e, na Stormglass, devolve-se o pedido contado. Consola sem a chave.
    private function logRequest(code as Number) as Void {
        var now = Time.now().value();
        if (code == -104 || code == -101) {
            if (_kind == 1 && _sg) {
                var log = todayLog(now);
                if (log.size() > 0) {
                    storeValue("sgLog", log.slice(0, log.size() - 1));
                }
            }
            Application.Storage.deleteValue(_kind == 1 ? "sgTry" : "sgTrySea");
        }
        System.println("SURF " + (_kind == 1 ? (_sg ? "mares sg" : "mares om") : "mar om") + " codigo=" + code
            + " mem=" + System.getSystemStats().usedMemory + "/" + System.getSystemStats().totalMemory);
    }

    function onTides(code as Number, data as Dictionary or String or Null) as Void {
        logRequest(code);
        var list = (code == 200 && data instanceof Dictionary) ? data["data"] : null;
        data = null;
        if (list instanceof Array) {
            var out = [];
            for (var i = 0; i < list.size() && out.size() < 16; i++) {
                var e = list[i];
                var t = e instanceof Dictionary ? parseTime(e["time"]) : null;
                // Só alturas numéricas: um null no gráfico fecharia o mostrador.
                var h = t != null ? num(e["height"]) : null;
                if (h != null) {
                    out.add([t, h, "high".equals(e["type"]) ? 1 : 0]);
                }
            }
            list = null;
            Background.exit({"k" => 1, "d" => 1, "l" => _pos, "x" => out});
        } else {
            Background.exit({"k" => 0, "e" => code, "sg" => true});
        }
    }

    // Nível do mar hora a hora (Open-Meteo Marine) -> extremos da maré.
    function onLevel(code as Number, data as Dictionary or String or Null) as Void {
        logRequest(code);
        var h = hourly(code, data);
        data = null;
        var times = h != null ? h["time"] : null;
        var v = h != null ? h["sea_level_height_msl"] : null;
        if (!(times instanceof Array) || !(v instanceof Array) || times.size() != v.size()) {
            Background.exit({"k" => 0, "e" => code == 200 ? -1 : code});
            return;
        }
        var lvl = [];
        for (var i = 0; i < v.size(); i++) {
            lvl.add(num(v[i]));
        }
        // Portugal continental: o nível médio da série (60 h, quase 5 marés) passa a ser o nível
        // médio acima do zero hidrográfico (Cascais 2,08 m, Leixões e Lagos ~2,0 m). A série do
        // Open-Meteo não tem média 0 (Carcavelos, 16/12: -0,36 m), por isso não basta somar 2,0.
        // Noutros sítios, em relação à baixa-mar mais baixa da janela.
        // Horas: sem acerto. A 17-20/12/2026 o Open-Meteo vinha 33 min cedo em Cascais e Lagos e
        // somavam-se 33 min; a 31/12 os mesmos dias, pedidos outra vez, já batiam com as tabelas
        // (o Open-Meteo mudou), e os 33 min punham a maré meia hora atrasada. Medido a 31/12 em
        // 9 portos (Viana a Faro, 31/12 a 6/1): ±5 min (Aveiro -10, Faro -15), amplitude ±6 %.
        var base = null;
        var la = _pos[0];
        var lo = _pos[1];
        if (la > 36.8 && la < 42.2 && lo > -9.6 && lo < -7.3) {
            var sum = 0.0;
            var n = 0;
            for (var i = 0; i < lvl.size(); i++) {
                if (lvl[i] != null) {
                    sum += lvl[i];
                    n++;
                }
            }
            base = 2.0 - (n > 0 ? sum / n : 0.0);
        } else {
            for (var i = 0; i < lvl.size(); i++) {
                if (lvl[i] != null && (base == null || -lvl[i] > base)) {
                    base = -lvl[i];
                }
            }
        }
        var out = [];
        for (var i = 1; i + 1 < lvl.size() && out.size() < 16; i++) {
            var a = lvl[i - 1];
            var b = lvl[i];
            var c = lvl[i + 1];
            if (a == null || b == null || c == null || !(times[i] instanceof Number)) {
                continue;
            }
            var high = b >= a && b > c;
            if (!high && !(b <= a && b < c)) {
                continue;
            }
            // parábola pelos três pontos: instante e altura do extremo entre as horas
            var k = (a - 2 * b + c) / 2.0;
            var s = (c - a) / 2.0;
            var dx = k != 0 ? -s / (2 * k) : 0.0;
            if (dx.abs() > 1) {
                dx = 0.0;
            }
            var t = (times[i] + dx * 3600).toNumber();
            var y = (b - (k != 0 ? s * s / (4 * k) : 0.0) + base).toFloat();
            // Ruído da meteorologia. Preia e baixa-mar alternam: dois extremos seguidos do mesmo
            // tipo ficam o mais marcado. Um extremo a menos de 3 h ou 20 cm do anterior não é maré.
            if (out.size() > 0) {
                var p = out[out.size() - 1];
                if (p[2] == (high ? 1 : 0)) {
                    if (high ? y > p[1] : y < p[1]) {
                        out[out.size() - 1] = [t, y, p[2]];
                    }
                    continue;
                }
                if (t - p[0] < 10800 || (y - p[1]).abs() < 0.2) {
                    continue;
                }
            }
            out.add([t, y, high ? 1 : 0]);
        }
        if (out.size() == 0) {
            Background.exit({"k" => 0, "e" => -1});
            return;
        }
        Background.exit({"k" => 1, "d" => 2, "l" => _pos, "x" => out});
    }

    // Ondulação e água (Open-Meteo Marine); a seguir pede o vento.
    function onMarine(code as Number, data as Dictionary or String or Null) as Void {
        logRequest(code);
        var h = hourly(code, data);
        data = null;
        if (h != null && h["time"] instanceof Array) {
            var times = h["time"];
            _first = times.size() > 0 && times[0] instanceof Number ? times[0] : null;
            _rows = [];
            var names = ["swell_wave_height", "swell_wave_period", "swell_wave_direction", "sea_surface_temperature"];
            for (var i = 0; i < times.size() && i < SEA_HOURS; i++) {
                _rows.add([at(h, names[0], i), at(h, names[1], i), at(h, names[2], i), at(h, names[3], i),
                    null, null, null, null]);
            }
        }
        h = null;
        om(OM_FORECAST, _pos[0].format("%.2f"), _pos[1].format("%.2f"),
            "wind_speed_10m,wind_direction_10m,wind_gusts_10m,temperature_2m", 0, SEA_HOURS, method(:onWind));
    }

    // Vento, rajada e ar (Open-Meteo Forecast), juntos hora a hora ao mar.
    function onWind(code as Number, data as Dictionary or String or Null) as Void {
        logRequest(code);
        var h = hourly(code, data);
        data = null;
        if (h != null && h["time"] instanceof Array) {
            var times = h["time"];
            if (_first == null && times.size() > 0 && times[0] instanceof Number) {
                _first = times[0];
                _rows = [];
            }
            var names = ["wind_speed_10m", "wind_direction_10m", "wind_gusts_10m", "temperature_2m"];
            for (var i = 0; i < times.size(); i++) {
                if (!(times[i] instanceof Number)) {
                    continue;
                }
                var j = (times[i] - _first) / 3600;
                if (j < 0 || j >= SEA_HOURS) {
                    continue;
                }
                while (_rows.size() <= j) {
                    _rows.add([null, null, null, null, null, null, null, null]);
                }
                for (var n = 0; n < 4; n++) {
                    _rows[j][4 + n] = at(h, names[n], i);
                }
            }
        }
        h = null;
        if (_first != null && _rows != null && _rows.size() > 0) {
            Background.exit({"k" => 2, "t" => _first, "l" => _pos, "x" => _rows});
        } else {
            Background.exit({"k" => 0, "e" => code == 200 ? -1 : code});
        }
    }

    // O dicionário "hourly" de uma resposta 200 do Open-Meteo, ou null.
    private function hourly(code as Number, data) {
        if (code == 200 && data instanceof Dictionary && data["hourly"] instanceof Dictionary) {
            return data["hourly"];
        }
        return null;
    }

    // Valor i da série name (número finito) ou null.
    private function at(h as Dictionary, name as String, i as Number) {
        var s = h[name];
        return s instanceof Array && i < s.size() ? num(s[i]) : null;
    }

    // Número vindo da rede como Float, ou null se não for número finito.
    private function num(v) {
        if (v instanceof Number || v instanceof Float || v instanceof Double || v instanceof Long) {
            var f = v.toFloat();
            return (f == f && f.abs() < 100000) ? f : null;  // f != f: NaN
        }
        return null;
    }

    // "2026-11-16 14:32:00+00:00" ou "2026-11-16T14:32:00+00:00" (sempre UTC) -> segundos;
    // null se a data não for válida.
    private function parseTime(s) {
        if (!(s instanceof String) || s.length() < 19) {
            return null;
        }
        var p = [s.substring(0, 4).toNumber(), s.substring(5, 7).toNumber(),
            s.substring(8, 10).toNumber(), s.substring(11, 13).toNumber(),
            s.substring(14, 16).toNumber(), s.substring(17, 19).toNumber()];
        var max = [2100, 12, 31, 23, 59, 59];
        for (var i = 0; i < p.size(); i++) {
            if (p[i] == null || p[i] < (i == 0 ? 2000 : (i < 3 ? 1 : 0)) || p[i] > max[i]) {
                return null;
            }
        }
        return Gregorian.moment({:year => p[0], :month => p[1], :day => p[2],
            :hour => p[3], :minute => p[4], :second => p[5]}).value();
    }
}

// ---------- Lado do mostrador (não é carregado em segundo plano) ----------

// Grava o resultado do serviço (AppBase.onBackgroundData) e ajusta o agendamento.
function surfStore(data) as Void {
    if (data instanceof Dictionary) {
        var now = Time.now().value();
        var kind = data["k"];
        if (kind == 1) {
            storeValue("sgTides", {"t" => now, "d" => data["d"], "l" => data["l"], "x" => data["x"]});
            if (data["d"] == 1) {
                Application.Storage.deleteValue("sgErr");
            }
            Application.Storage.deleteValue("sgNet");
        } else if (kind == 2) {
            data.remove("k");
            data["r"] = now;
            storeValue("sgSea", data);
            Application.Storage.deleteValue("sgNet");
        } else {
            var code = data["e"];
            var sg = data["sg"] == true;
            if (sg && (code == 401 || code == 403)) {
                storeValue("sgErr", "KEY?");
                storeValue("sgErrT", now);
                var key = surfKey();
                storeValue("sgKeyH", key == null ? 0 : key.hashCode());
                // as marés passam já ao Open-Meteo, sem esperar 3 h
                Application.Storage.deleteValue("sgTry");
            } else if (sg && (code == 402 || code == 429)) {
                storeValue("sgErr", "QUOTA");
                storeValue("sgErrT", now);
                Application.Storage.deleteValue("sgTry");
            } else if (sg && (code == -402 || code == -403)) {
                // Próximo pedido de marés mais curto.
                storeValue("sgSmall", true);
            } else if (code instanceof Number) {
                storeValue("sgNet", code);
            }
            // Sem telemóvel ou erro de rede: mantêm-se os últimos dados guardados.
        }
    }
    surfSchedule(false);
}

// Definições mudadas (no relógio ou no telemóvel). Trocar de mostrador, tema, etc.
// não gasta pedidos: os dados guardados continuam válidos, "KEY?" só se limpa com
// uma chave diferente e "QUOTA" só passa no dia UTC seguinte.
function surfSettingsChanged() as Void {
    if ("KEY?".equals(Application.Storage.getValue("sgErr"))) {
        var key = surfKey();
        if (key != null && key.hashCode() != Application.Storage.getValue("sgKeyH")) {
            Application.Storage.deleteValue("sgErr");
            Application.Storage.deleteValue("sgTry");
        }
    }
    surfSchedule(true);
}

// O serviço corre com a chave da Stormglass (em qualquer estilo: ao mudar para o Surf os dados já
// lá estão) ou, sem ela, só com o estilo Surf: quem não o usa não envia a posição a ninguém.
function surfWanted() as Boolean {
    return surfKey() != null || Application.Properties.getValue("Style") == 2;
}

// Evento em segundo plano: de 5 em 5 min até haver marés e mar, depois de hora a hora.
// Cada evento faz no máximo um pedido de marés ou um do mar (Marine + Forecast), dentro dos
// intervalos do serviço; à Stormglass, no máximo SG_MAX_PER_DAY por dia.
// kick: no arranque e ao mudar as definições, um evento já (ou assim que passarem
// os 5 min mínimos da Garmin desde o último), em vez de esperar o intervalo inteiro.
// Depois desse evento, surfStore e a verificação periódica da vista repõem o intervalo.
function surfSchedule(kick as Boolean) as Void {
    if (!(Toybox has :Background)) {
        return;
    }
    if (!surfWanted()) {
        Background.deleteTemporalEvent();
        return;
    }
    if (kick) {
        // A Garmin recusa (InvalidBackgroundTimeException, que fecha o mostrador)
        // um evento a menos de 5 min do anterior: marca-se para o último + 5 min.
        // getLastTemporalEventTime pode vir null depois de um arranque mesmo com
        // um evento recente; nesse caso, se recusar, tenta-se daqui a 5 min.
        var at = Time.now();
        var last = Background.getLastTemporalEventTime();
        if (last != null && at.value() < last.value() + 300) {
            at = last.add(new Time.Duration(300));
        }
        try {
            Background.registerForTemporalEvent(at);
        } catch (e) {
            try {
                Background.registerForTemporalEvent(Time.now().add(new Time.Duration(300)));
            } catch (e2) {
                // Fica o agendamento que havia; a vista volta a verificar de 5 em 5 min.
            }
        }
        return;
    }
    var current = Background.getTemporalEventRegisteredTime();
    if (current instanceof Time.Moment) {
        // Evento imediato: mantém-se enquanto não correu. Depois de correr repõe-se
        // o intervalo (sem dados, Background.exit(null) não chama onBackgroundData).
        var last = Background.getLastTemporalEventTime();
        var ran = last != null && last.value() >= current.value();
        if (!ran && Time.now().value() - current.value() < 600) {
            return;
        }
    }
    // De 5 em 5 min só enquanto faltam dados, há posição e não houve erro de rede (ou sem
    // telemóvel). Nos outros casos, de hora a hora: poupa a bateria do relógio.
    var fast = Application.Storage.getValue("sgNet") == null
        && (surfSpot() != null || Application.Storage.getValue("loc") != null)
        && (Application.Storage.getValue("sgTides") == null || Application.Storage.getValue("sgSea") == null);
    var every = fast ? 300 : 3600;
    if (!(current instanceof Time.Duration) || current.value() != every) {
        try {
            Background.registerForTemporalEvent(new Time.Duration(every));
        } catch (e) {
            // Nunca deve acontecer (intervalos de 5 min ou mais), mas não fecha o mostrador.
        }
    }
}
