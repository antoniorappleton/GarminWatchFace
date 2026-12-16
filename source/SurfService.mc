import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Dados de surf da Stormglass (API v2, docs.stormglass.io).
//
// Um mostrador não pode fazer pedidos web: SurfService corre em segundo plano
// (32 kB de memória no Instinct 3), faz NO MÁXIMO um pedido por evento e devolve
// um dicionário pequeno por Background.exit(). A app grava-o com surfStore().
//
// Application.Storage:
//   sgTides  {"t" pedido, "d" 1 (MLLW), "l" [lat, lon], "x" [[instante, altura m, 1 preia / 0 baixa], ...]}
//   sgSea    {"r" pedido, "t" instante da 1.ª hora, "l" [lat, lon], "x" [[hora a hora:
//            ondulação m, período s, origem °, água °C, vento m/s, origem do vento °,
//            rajada m/s, ar °C], ...]} (valores em falta = null)
//   sgSeaSmall true depois de uma resposta do mar grande demais: previsão de 6 h
//   sgLog    instantes dos pedidos enviados no dia UTC atual (máx. SG_MAX_PER_DAY)
//   sgTry    instante da última tentativa de marés (evita insistir numa que falha)
//   sgTrySea instante da última tentativa do mar
//   sgErr    "KEY?" ou "QUOTA"; sgErrT instante do erro
//   sgKeyH   hashCode da chave recusada (só se volta a tentar com uma chave nova)
//   sgNet    último código de erro de outro tipo (rede, servidor), só para o aviso no mostrador
//   sgSmall  true depois de uma resposta grande demais (-402/-403): marés de -6 h a +24 h
//   loc      última posição conhecida, gravada pelo mostrador
// A chave nunca é escrita em Storage nem na consola: só segue no cabeçalho do pedido.

// Orçamento por dia UTC (a quota da Stormglass recomeça à meia-noite UTC).
// Uso normal: 1 pedido de marés + 4 do mar (de 6 em 6 h) = 5 por dia; o resto
// cobre mudanças de praia e falhas. Ficam sempre 2 dos 10 livres.
const SG_MAX_PER_DAY = 8;       // o plano gratuito permite 10
const SG_RESERVE = 3;           // renovar por mudança de posição só com mais folga do que esta
const SG_TIDES_MAX_AGE = 86400; // 24 h (cada pedido traz 48 h de marés)
const SG_SEA_MAX_AGE = 21600;   // 6 h (cada pedido traz 12 h de previsão)
const SG_SEA_MAX_AGE_SMALL = 10800; // 3 h com a previsão curta de 6 h
const SG_TIDES_RETRY = 10800;   // 3 h entre tentativas de marés
const SG_SEA_RETRY = 3600;      // 1 h entre tentativas do mar
const SG_SEA_HOURS = 12;        // previsão do mar guardada, hora a hora
const SG_SEA_HOURS_SMALL = 6;   // depois de uma resposta grande demais
// Ordem dos valores em cada hora de sgSea["x"].
const SG_SEA_PARAMS = "swellHeight,swellPeriod,swellDirection,waterTemperature,windSpeed,windDirection,gust,airTemperature";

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
        _kind = key == null || _pos == null ? 0 : nextRequest(now);
        if (_kind == 0) {
            Background.exit(null);
            return;
        }
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => {"Authorization" => key},
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        // Conta já ao enviar: se o serviço for terminado antes da resposta, o
        // pedido pode ter chegado ao servidor e tem de contar na mesma.
        // Sem conseguir gravar a contagem (memória cheia), o pedido não sai: a quota
        // diária da Stormglass deixaria de estar controlada.
        var log = todayLog(now);
        log.add(now);
        if (!storeValue("sgLog", log)) {
            Background.exit(null);
            return;
        }
        storeValue(_kind == 1 ? "sgTry" : "sgTrySea", now);
        if (_kind == 1) {
            var small = Application.Storage.getValue("sgSmall") == true;
            // Alturas relativas ao MLLW: a API só aceita MLLW ou MSL (por omissão),
            // e o MLLW é o mais próximo do zero hidrográfico das tabelas portuguesas.
            Communications.makeWebRequest("https://api.stormglass.io/v2/tide/extremes/point",
                {"lat" => _pos[0], "lng" => _pos[1], "datum" => "MLLW",
                 "start" => now - (small ? 21600 : 43200), "end" => now + (small ? 86400 : 172800)},
                options, method(:onTides));
        } else {
            // A Stormglass conta pedidos, não parâmetros: vem tudo no mesmo pedido,
            // com previsão hora a hora para o mostrador escolher a hora atual.
            var hours = Application.Storage.getValue("sgSeaSmall") == true ? SG_SEA_HOURS_SMALL : SG_SEA_HOURS;
            Communications.makeWebRequest("https://api.stormglass.io/v2/weather/point",
                {"lat" => _pos[0], "lng" => _pos[1], "source" => "sg",
                 "params" => SG_SEA_PARAMS,
                 "start" => now - now % 3600, "end" => now - now % 3600 + hours * 3600},
                options, method(:onSea));
        }
    }

    // 1 marés, 2 mar, 0 nada (por ordem de prioridade, dentro do orçamento diário).
    private function nextRequest(now as Number) as Number {
        var err = Application.Storage.getValue("sgErr");
        if ("KEY?".equals(err)) {
            return 0;  // espera por uma chave nova (a app limpa o erro ao mudar as definições)
        }
        if ("QUOTA".equals(err) && sameUtcDay(Application.Storage.getValue("sgErrT"), now)) {
            return 0;  // a quota da Stormglass só volta no dia UTC seguinte
        }
        var used = todayLog(now).size();
        if (used >= SG_MAX_PER_DAY) {
            return 0;
        }
        // Dados de outra posição só se renovam com folga no orçamento: uma posição
        // aproximada que oscila não gasta a quota do dia.
        var spare = used < SG_MAX_PER_DAY - SG_RESERVE;
        var tides = Application.Storage.getValue("sgTides");
        // "d" 1 = alturas em MLLW (as gravadas antes disso pediram-se com um datum inválido).
        var needTides = !(tides instanceof Dictionary) || tides["d"] != 1 || now - tides["t"] > SG_TIDES_MAX_AGE
            || futureCount(tides["x"], now) < 2 || (spare && surfMoved(tides["l"], _pos));
        if (needTides && waited("sgTry", now, SG_TIDES_RETRY)) {
            return 1;
        }
        var sea = Application.Storage.getValue("sgSea");
        var maxAge = Application.Storage.getValue("sgSeaSmall") == true ? SG_SEA_MAX_AGE_SMALL : SG_SEA_MAX_AGE;
        var needSea = !(sea instanceof Dictionary) || !(sea["x"] instanceof Array) || now - sea["r"] > maxAge
            || (spare && surfMoved(sea["l"], _pos));
        if (needSea && waited("sgTrySea", now, SG_SEA_RETRY)) {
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
                if (list[i][0] > now) {
                    n++;
                }
            }
        }
        return n;
    }

    private function sameUtcDay(t, now) as Boolean {
        return t instanceof Number && t / 86400 == now / 86400;
    }

    // Pedidos enviados no dia UTC atual.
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

    // O pedido foi contado ao enviar; só se devolve se nunca saiu do relógio
    // (sem ligação ao telemóvel). Nesse caso também se apaga a tentativa, para
    // voltar a pedir no evento seguinte em vez de esperar 1 h (mar) ou 3 h (marés).
    // Escreve o registo na consola, sem a chave.
    private function logRequest(code as Number) as Void {
        var now = Time.now().value();
        var log = todayLog(now);
        if (code == -104 || code == -101) {
            if (log.size() > 0) {
                log = log.slice(0, log.size() - 1);
                storeValue("sgLog", log);
            }
            Application.Storage.deleteValue(_kind == 1 ? "sgTry" : "sgTrySea");
        }
        System.println("SG " + (_kind == 1 ? "mares" : "mar") + " codigo=" + code + " pedidos24h="
            + log.size() + "/" + SG_MAX_PER_DAY + " mem=" + System.getSystemStats().usedMemory
            + "/" + System.getSystemStats().totalMemory);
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
            Background.exit({"k" => 1, "l" => _pos, "x" => out});
        } else {
            Background.exit({"k" => 0, "e" => code});
        }
    }

    function onSea(code as Number, data as Dictionary or String or Null) as Void {
        logRequest(code);
        var hours = (code == 200 && data instanceof Dictionary) ? data["hours"] : null;
        data = null;
        if (hours instanceof Array) {
            // Série compacta hora a hora, a partir da primeira hora com data válida;
            // cada hora lida é largada logo, para poupar memória.
            var names = ["swellHeight", "swellPeriod", "swellDirection", "waterTemperature",
                "windSpeed", "windDirection", "gust", "airTemperature"];
            var first = 0;
            var out = [];
            for (var i = 0; i < hours.size() && out.size() < SG_SEA_HOURS; i++) {
                var hour = hours[i];
                hours[i] = null;
                var t = hour instanceof Dictionary ? parseTime(hour["time"]) : null;
                if (t == null || (out.size() > 0 && t != first + out.size() * 3600)) {
                    continue;
                }
                if (out.size() == 0) {
                    first = t;
                }
                var row = new [names.size()];
                for (var j = 0; j < names.size(); j++) {
                    row[j] = sg(hour, names[j]);
                }
                out.add(row);
            }
            hours = null;
            if (out.size() > 0) {
                Background.exit({"k" => 2, "t" => first, "l" => _pos, "x" => out});
                return;
            }
        }
        Background.exit({"k" => 0, "e" => code, "s" => true});
    }

    // Cada parâmetro vem como {"sg": valor}.
    private function sg(hour as Dictionary, name as String) {
        var v = hour[name];
        return v instanceof Dictionary ? num(v["sg"]) : null;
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
            storeValue("sgTides", {"t" => now, "d" => 1, "l" => data["l"], "x" => data["x"]});
            Application.Storage.deleteValue("sgErr");
            Application.Storage.deleteValue("sgNet");
        } else if (kind == 2) {
            data.remove("k");
            data["r"] = now;
            storeValue("sgSea", data);
            Application.Storage.deleteValue("sgErr");
            Application.Storage.deleteValue("sgNet");
        } else {
            var code = data["e"];
            if (code == 401 || code == 403) {
                storeValue("sgErr", "KEY?");
                storeValue("sgErrT", now);
                var key = surfKey();
                storeValue("sgKeyH", key == null ? 0 : key.hashCode());
            } else if (code == 402 || code == 429) {
                storeValue("sgErr", "QUOTA");
                storeValue("sgErrT", now);
            } else if (code == -402 || code == -403) {
                // Próximo pedido do mesmo tipo mais curto.
                var sea = data["s"] == true;
                storeValue(sea ? "sgSeaSmall" : "sgSmall", true);
                System.println("SG resposta grande demais (" + code + "): intervalo "
                    + (sea ? "do mar" : "das mares") + " reduzido");
            } else if (code instanceof Number) {
                storeValue("sgNet", code);
            }
            // Sem telemóvel ou erro de rede: mantêm-se os últimos dados guardados.
        }
    }
    surfSchedule(false);
}

// Pedidos enviados no dia UTC atual (lado do mostrador; ver SurfService.todayLog).
function surfSentToday() as Number {
    var log = Application.Storage.getValue("sgLog");
    var day = Time.now().value() / 86400;
    var n = 0;
    if (log instanceof Array) {
        for (var i = 0; i < log.size(); i++) {
            if (log[i] instanceof Number && log[i] / 86400 == day) {
                n++;
            }
        }
    }
    return n;
}

// Definições mudadas (no relógio ou no telemóvel). Trocar de mostrador, tema, etc.
// não gasta pedidos: os dados guardados continuam válidos, "KEY?" só se limpa com
// uma chave diferente e "QUOTA" só passa no dia UTC seguinte.
function surfSettingsChanged() as Void {
    if ("KEY?".equals(Application.Storage.getValue("sgErr"))) {
        var key = surfKey();
        if (key != null && key.hashCode() != Application.Storage.getValue("sgKeyH")) {
            Application.Storage.deleteValue("sgErr");
        }
    }
    surfSchedule(true);
}

// Evento em segundo plano: com chave, em qualquer estilo (ao mudar para o Surf os
// dados já lá estão); de 5 em 5 min até haver marés e mar, depois de hora a hora.
// O número de eventos não pesa na quota: cada evento faz no máximo um pedido,
// dentro de SG_MAX_PER_DAY e dos intervalos acima.
// kick: no arranque e ao mudar as definições, um evento já (ou assim que passarem
// os 5 min mínimos da Garmin desde o último), em vez de esperar o intervalo inteiro.
// Depois desse evento, surfStore e a verificação periódica da vista repõem o intervalo.
function surfSchedule(kick as Boolean) as Void {
    if (!(Toybox has :Background)) {
        return;
    }
    if (surfKey() == null) {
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
    // De 5 em 5 min só enquanto um pedido pode mesmo sair: faltam dados, há posição,
    // sem erro (chave, quota ou rede/sem telemóvel) e com pedidos livres hoje.
    // Nos outros casos, de hora a hora: poupa a bateria do relógio.
    var fast = Application.Storage.getValue("sgErr") == null
        && Application.Storage.getValue("sgNet") == null
        && (surfSpot() != null || Application.Storage.getValue("loc") != null)
        && surfSentToday() < SG_MAX_PER_DAY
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
