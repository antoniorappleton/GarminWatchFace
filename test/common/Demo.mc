import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Dados fixos para validar os mostradores contra a folha de produção.
(:mock)
function demoValue(id, style, dark) {
    if (id == -1) {
        return DEMO_STYLE;
    } else if (id == -2) {
        return DEMO_DARK;
    }
    if (style == 1 && (id >= 30 && id <= 32 || id == 35 || id == 36)) {
        return zuluDemo(id, dark);
    }
    if (id >= 20 && id <= 22) {
        // Surf: segunda, 16 de novembro de 2026, 16:33 locais (seja qual for o fuso do simulador).
        var now = Gregorian.moment({:year => 2026, :month => 11, :day => 16, :hour => 16,
            :minute => 33, :second => 0}).value() - System.getClockTime().timeZoneOffset;
        if (id == 20) {
            return now;
        }
        if (id == 21) {
            // Preia-mar 14:30 3.3 m, baixa-mar 20:45 0.8 m, preia-mar 02:57 3.1 m.
            return [[now - 7380, 3.3, 1], [now + 15120, 0.8, 0], [now + 37440, 3.1, 1]];
        }
        // Previsão hora a hora desde as 16:00: ondulação 1.8 m a subir para 2.1 m,
        // 12 s de NO, água 17°, vento de NO a 12 KT com rajada de 18 KT, ar 19°.
        var x = [];
        for (var i = 0; i < 12; i++) {
            x.add([1.8 + 0.1 * i, 12, 315, 17.2, 6.2, 315, 9.3, 19.4]);
        }
        return {"r" => now - 1800, "t" => now - 1980, "x" => x};
    } else if (id == 23) {
        return 315;  // vento de noroeste
    } else if (id == 25) {
        return "14:30 REUNIÃO";
    } else if (id == 26) {
        return "8 432";
    } else if (id == 27) {
        return "SEG 16 NOV";
    } else if (id == 30) {
        return 21;  // Stencil: sexta, 11 de dezembro, 21:10, em 24 h (como digital-stencil.png)
    } else if (id == 31) {
        return 10;
    } else if (id == 32) {
        return [6, 11, 12];  // dia da semana (1 = domingo), dia, mês
    } else if (id == 33) {
        return true;
    } else if (id == 34) {
        return false;  // true: simula getSubscreen() a devolver null
    } else if (id > 18) {
        return null;
    }
    var navyMorning = style == 0 && !dark;
    var navyEvening = style == 0 && dark;
    if (id == 15) {
        if (navyMorning) {
            return "0240Z";
        }
        if (navyEvening) {
            return "1950Z";
        }
        return "1633Z";
    } else if (id == 16) {
        if (style == 0) {
            return 17;  // Navy: 17:20 (o 150 passa a 17 e o 120 a 20)
        }
        return 16;
    } else if (id == 17) {
        if (style == 0) {
            return 20;
        }
        return 33;
    } else if (id == 18) {
        return "85%";
    }
    return ["112m", "1018", "14", "30%", "12KT", "07:24", "17:28", "62%", "352", "",
        "N3843.5 W00911.1", "H", "O", "N", "10"][id];
}

// Zulu: escuro às 22:28 de sábado, 31 de dezembro, em 24 h; claro às 8:08 de
// sexta, 1 de janeiro, em 12 h. ids: 30 hora, 31 minutos, 32 data, 35 formato 24 h,
// 36 língua (português, seja qual for a do simulador).
(:mock)
function zuluDemo(id, dark) {
    if (id == 30) {
        return dark ? 22 : 8;
    } else if (id == 31) {
        return dark ? 28 : 8;
    } else if (id == 32) {
        return dark ? [7, 31, 12] : [6, 1, 1];  // dia da semana (1 = domingo), dia, mês
    } else if (id == 35) {
        return dark;
    }
    return System.LANGUAGE_POR;
}
