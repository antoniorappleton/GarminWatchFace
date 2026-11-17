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
//   sgLog    instantes dos pedidos que chegaram ao servidor nas últimas 24 h (máx. 8)
//   sgTry    instante da última tentativa de marés (evita insistir numa que falha)
//   sgErr    "KEY?" ou "QUOTA"; sgErrT instante do erro
//   sgNet    último código de erro de outro tipo (rede, servidor), só para o aviso no mostrador
//   sgSmall  true depois de uma resposta grande demais (-402/-403): marés de -6 h a +24 h
//   loc      última posição conhecida, gravada pelo mostrador
// A chave nunca é escrita em Storage nem na consola: só segue no cabeçalho do pedido.

const SG_MAX_PER_DAY = 8;       // o plano gratuito permite 10
const SG_TIDES_MAX_AGE = 86400; // 24 h
const SG_SEA_MAX_AGE = 14400;   // 4 h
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
        if (_kind == 1) {
            Application.Storage.setValue("sgTry", now);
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
        if (recentLog(now).size() >= SG_MAX_PER_DAY) {
            return 0;
        }
        var tides = Application.Storage.getValue("sgTides");
        var tried = Application.Storage.getValue("sgTry");
        // "d" 1 = alturas em MLLW (as gravadas antes disso pediram-se com um datum inválido).
        var needTides = !(tides instanceof Dictionary) || tides["d"] != 1 || now - tides["t"] > SG_TIDES_MAX_AGE
            || surfMoved(tides["l"], _pos) || futureCount(tides["x"], now) < 2;
        if (needTides && (!(tried instanceof Number) || now - tried >= 10800)) {
            return 1;
        }
        var sea = Application.Storage.getValue("sgSea");
        if (!(sea instanceof Dictionary) || !(sea["x"] instanceof Array) || now - sea["r"] > SG_SEA_MAX_AGE
                || surfMoved(sea["l"], _pos)) {
            return 2;
        }
        return 0;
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

    // Pedidos que chegaram ao servidor nas últimas 24 h.
    private function recentLog(now as Number) as Array {
        var log = Application.Storage.getValue("sgLog");
        var out = [];
        if (log instanceof Array) {
            for (var i = 0; i < log.size(); i++) {
                if (now - log[i] < 86400) {
                    out.add(log[i]);
                }
            }
        }
        return out;
    }

    // Conta o pedido se o servidor o recebeu (código HTTP, ou resposta grande demais)
    // e escreve o registo na consola, sem a chave.
    private function logRequest(code as Number) as Void {
        var now = Time.now().value();
        var log = recentLog(now);
        if (code > 0 || code == -402 || code == -403) {
            log.add(now);
            Application.Storage.setValue("sgLog", log);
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
                if (t != null && e["height"] != null) {
                    out.add([t, e["height"].toFloat(), "high".equals(e["type"]) ? 1 : 0]);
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
        return (v instanceof Dictionary && v["sg"] != null) ? v["sg"].toFloat() : null;
    }

    // "2026-11-16 14:32:00+00:00" ou "2026-11-16T14:32:00+00:00" (sempre UTC) -> segundos.
    private function parseTime(s) {
        if (!(s instanceof String) || s.length() < 19) {
            return null;
        }
        return Gregorian.moment({
            :year => s.substring(0, 4).toNumber(), :month => s.substring(5, 7).toNumber(),
            :day => s.substring(8, 10).toNumber(), :hour => s.substring(11, 13).toNumber(),
            :minute => s.substring(14, 16).toNumber(), :second => s.substring(17, 19).toNumber()
        }).value();
    }
}

// ---------- Lado do mostrador (não é carregado em segundo plano) ----------

// Grava o resultado do serviço (AppBase.onBackgroundData) e ajusta o agendamento.
function surfStore(data) as Void {
    if (data instanceof Dictionary) {
        var now = Time.now().value();
        var kind = data["k"];
        if (kind == 1) {
            Application.Storage.setValue("sgTides", {"t" => now, "d" => 1, "l" => data["l"], "x" => data["x"]});
            Application.Storage.deleteValue("sgErr");
            Application.Storage.deleteValue("sgNet");
        } else if (kind == 2) {
            data.remove("k");
            data["r"] = now;
            Application.Storage.setValue("sgSea", data);
            Application.Storage.deleteValue("sgErr");
            Application.Storage.deleteValue("sgNet");
        } else {
            var code = data["e"];
            if (code == 401 || code == 403) {
                Application.Storage.setValue("sgErr", "KEY?");
                Application.Storage.setValue("sgErrT", now);
            } else if (code == 402 || code == 429) {
                Application.Storage.setValue("sgErr", "QUOTA");
                Application.Storage.setValue("sgErrT", now);
            } else if (code == -402 || code == -403) {
                // Próximo pedido do mesmo tipo mais curto.
                var sea = data["s"] == true;
                Application.Storage.setValue(sea ? "sgSeaSmall" : "sgSmall", true);
                System.println("SG resposta grande demais (" + code + "): intervalo "
                    + (sea ? "do mar" : "das mares") + " reduzido");
            } else if (code instanceof Number) {
                Application.Storage.setValue("sgNet", code);
            }
            // Sem telemóvel ou erro de rede: mantêm-se os últimos dados guardados.
        }
    }
    surfSchedule();
}

// Evento em segundo plano: só no estilo Surf e com chave; de 5 em 5 min até haver
// marés e mar, depois de hora a hora (os pedidos ficam sempre dentro de SG_MAX_PER_DAY).
function surfSchedule() as Void {
    if (!(Toybox has :Background)) {
        return;
    }
    if (surfKey() == null || Application.Properties.getValue("Style") != 2) {
        Background.deleteTemporalEvent();
        return;
    }
    var fast = Application.Storage.getValue("sgErr") == null
        && (Application.Storage.getValue("sgTides") == null || Application.Storage.getValue("sgSea") == null);
    var every = fast ? 300 : 3600;
    var current = Background.getTemporalEventRegisteredTime();
    if (!(current instanceof Time.Duration) || current.value() != every) {
        Background.registerForTemporalEvent(new Time.Duration(every));
    }
}
