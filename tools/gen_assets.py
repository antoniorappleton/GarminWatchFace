"""Gera os recursos gráficos do Tático Navy (ecrã de 176 x 176 px, 1 bit).

Tudo o que o mostrador desenha, exceto os ponteiros, vem de fontes de píxeis:
  f9, f13, f17   texto (DejaVu Sans Condensed Bold, limiar fixo, sem cinzentos)
  f28            HHMM + fuso do Zulu; altura e período do Surf
  f22            hora do Surf e xadrez do gráfico da maré
  f46            dia do DTG do Zulu, já em xadrez ("cinzento"), nas duas paridades
  icons          setas de vento, fases da lua, triângulos, passos, serra, bússola
  ring           anel das marcas dos mostradores analógicos, em 4 mosaicos de 88 px
  sthour, stday, stsmall, stbrand
                 estilo Stencil: hora, dia do mês, dia da semana e mês, "appleton"
                 (fontes OFL em tools/fonts; ver stencil_fonts)

Uso:  python tools/gen_assets.py     (a partir da pasta do projeto)
Requer: Pillow e numpy, e o ficheiro DejaVuSansCondensed-Bold.ttf nesta pasta
(https://dejavu-fonts.github.io, licença livre).
As posições no ecrã estão em source/TaticoNavyView.mc.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
FONT_TTF = os.path.join(TOOLS, "DejaVuSansCondensed-Bold.ttf")
THRESHOLD = 110  # 1 bit: o ecrã MIP só tem preto e branco

UPPER = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
DIGITS = "0123456789"
# Acentos do português e do espanhol: o próximo evento do calendário vem como o utilizador o escreveu.
ACCENTS = "ÁÀÂÃÉÊÍÓÔÕÚÇÑáàâãéêíóôõúçñ"
TEXT = DIGITS + UPPER + "abcdefghijklmnopqrstuvwxyz" + " .:%-/!?" + ACCENTS


def art(*rows):
    return np.array([[c == "#" for c in row] for row in rows], bool)


# ---------- Glifos de texto ----------

def text_glyph(font, ch):
    """Devolve (código, máscara, xoffset, yoffset, avanço) de um carácter."""
    adv = int(round(font.getlength(ch)))
    asc, desc = font.getmetrics()
    img = Image.new("L", (adv + 8, asc + desc + 8), 0)
    ImageDraw.Draw(img).text((4, 4), ch, font=font, fill=255)
    mask = np.asarray(img) >= THRESHOLD
    ys, xs = np.nonzero(mask)
    if len(ys) == 0:
        return (ord(ch), np.zeros((1, 1), bool), 0, 0, adv)
    return (ord(ch), mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1],
            int(xs.min()) - 4, int(ys.min()) - 4, adv)


def text_font(name, size, chars, degree=None):
    font = ImageFont.truetype(FONT_TTF, size)
    asc, desc = font.getmetrics()
    glyphs = [text_glyph(font, ch) for ch in chars]
    if degree is not None:
        mask, xo, yo, adv = degree
        glyphs.append((ord("°"), mask, xo, yo, adv))
    return name, asc + desc, asc, glyphs


def stencil_font(name, size, chars, large=False):
    """Stencil bitmap: condensed capitals with open bridges, no antialiasing."""
    _, lh, base, glyphs = text_font(name, size, chars)
    result = []
    for code, mask, xo, yo, adv in glyphs:
        mask = mask.copy()
        if large:
            mask = np.array(Image.fromarray(mask).resize((18, 34), Image.Resampling.NEAREST))
            xo, yo, adv = 0, 0, 21
        if chr(code).isalnum() and mask.any():
            h, w = mask.shape
            cut = 2 if large else 1
            # A horizontal bridge splits the heavy stems; preserve tiny glyphs.
            if h >= 6:
                mask[h // 2:h // 2 + cut, :] = False
            if large and chr(code) in "0689":
                mask[:h // 2, w // 2:w // 2 + cut] = False
        result.append((code, mask, xo, yo, adv))
    return name, 34 if large else lh, 34 if large else base, result


def checker(glyphs):
    """Dígitos em xadrez, nas duas paridades: '0'-'9' para origem (x + y) par, 'a'-'j' para ímpar.
    Assim o xadrez fica sempre alinhado ao ecrã, seja qual for a posição do dígito."""
    out = []
    for parity, first in ((1, ord("0")), (0, ord("a"))):
        for code, mask, xo, yo, adv in glyphs:
            yy, xx = np.mgrid[0:mask.shape[0], 0:mask.shape[1]]
            lit = mask & (((xx + xo + yy + yo) % 2) == parity)
            out.append((first + code - ord("0"), lit, xo, yo, adv))
    return out


# ---------- Ícones ----------

ARROW_NW = art(
    "#..........",
    "####.......",
    ".######....",
    ".#####.....",
    ".#####.....",
    "..#####....",
    "..#..###...",
    "......###..",
    ".......###.",
    "........###")
ARROW_N = art(
    "....#....",
    "...###...",
    "..#####..",
    ".#######.",
    "...###...",
    "...###...",
    "...###...",
    "...###...",
    "...###...",
    "...###...")
# Passos do Navy: duas pegadas desencontradas (sola e calcanhar).
STEPS = art(
    ".###.........",
    "#####........",
    "#####....###.",
    "#####...#####",
    ".####...#####",
    ".###....#####",
    ".........####",
    ".###.....###.",
    ".###.........",
    ".###.....###.",
    ".........###.",
    ".........###.")
TRI_UP = art("...#...", "...#...", "..###..", "..###..", ".#####.", ".#####.", "#######")
# Serra com sol do Zulu, por cima da assinatura: cristas irregulares,
# sulcos de sombra nas encostas e base recortada.
MOUNTAINS = art(
    "...........................#.......................#.#...",
    "..........................###.....................#####..",
    ".........................#####...................#######.",
    "........................####.#....................#####..",
    ".......................######.##.................#######.",
    ".......................######.###.................#####..",
    "......................####.###.##.......##.........#.#...",
    "....................#######.###.##......###..............",
    "............##.....########.###.###....###.#.............",
    "...........###....##########.###.##...#####..............",
    "..........###.#...###.######..###.##.######.#............",
    "........######.#.#####.######..###.####.####.#...........",
    ".......#######..#.#####.######..##.#.###.###.............",
    ".......###.####..#.##########....##.####.##..............",
    "......####.###...##.###########.###.#####.##.............",
    "....#######.####.###.##############.#############........",
    "...#################.#############.##############........",
    "..###################.############.###############.......",
    ".#####.#########.########.######.######.####.######......",
    "#####...#######..#######...####..#####..####..######.....")
MOON_RING = art(
    "...#####...",
    "..#.....#..",
    ".#.......#.",
    "#.........#",
    "#.........#",
    "#.........#",
    "#.........#",
    "#.........#",
    ".#.......#.",
    "..#.....#..",
    "...#####...")
# Marcas da subjanela do azimute (coordenadas dentro da caixa de 62 px).
COMPASS = [(31, 4), (31, 5), (31, 6), (17, 7), (44, 7), (17, 8), (44, 8), (18, 9), (43, 9),
           (7, 17), (8, 17), (53, 17), (54, 17), (9, 18), (52, 18), (4, 31), (5, 31), (6, 31),
           (56, 31), (57, 31), (58, 31), (9, 43), (52, 43), (7, 44), (8, 44), (53, 44), (54, 44),
           (18, 52), (43, 52), (17, 53), (44, 53), (17, 54), (44, 54), (31, 56), (31, 57), (31, 58)]


def moon(phase):
    """Fase 0..7 (0 = nova, 2 = quarto crescente, 4 = cheia, 6 = quarto minguante)."""
    m = MOON_RING.copy()
    k = math.cos(2 * math.pi * phase / 8)  # posição do terminador: 1 = nova, -1 = cheia
    for y in range(11):
        xs = np.nonzero(MOON_RING[y])[0]
        left, right = xs.min(), xs.max()
        half = (right - left) / 2.0
        for x in range(left, right + 1):
            rel = (x - 5) / half if half else 0
            if phase <= 4 and rel >= k - 1e-6 and phase != 0:
                m[y, x] = True
            if phase > 4 and -rel >= k - 1e-6:
                m[y, x] = True
    return m


def icon_font():
    g = []
    # Setas de vento: A = norte, depois de 45 em 45 graus no sentido dos ponteiros.
    arrows = [ARROW_N, np.rot90(ARROW_NW, -1), np.rot90(ARROW_N, -1), np.rot90(ARROW_NW, -2),
              np.rot90(ARROW_N, -2), np.rot90(ARROW_NW, -3), np.rot90(ARROW_N, -3), ARROW_NW]
    for i, a in enumerate(arrows):
        g.append((ord("A") + i, a, (11 - a.shape[1]) // 2, 0, 11))
    for i in range(8):
        g.append((ord("M") + i, moon(i), 0, 0, 14))
    g.append((ord("^"), TRI_UP, 0, 0, 8))
    g.append((ord("v"), TRI_UP[::-1], 0, 0, 8))
    g.append((ord("p"), STEPS, 0, 0, 15))
    g.append((ord("m"), MOUNTAINS, 0, 0, MOUNTAINS.shape[1]))
    compass = np.zeros((62, 62), bool)
    for x, y in COMPASS:
        compass[y, x] = True
    g.append((ord("c"), compass, 0, 0, 62))
    return "icons", 62, 62, g


# ---------- Anel das marcas ----------

def ring_font():
    """Minutos finos, horas médias, eixos cardeais grossos; centro em (88, 88)."""
    img = Image.new("1", (176, 176), 0)
    d = ImageDraw.Draw(img)
    for i in range(60):
        r_in, pen = (75, 5) if i % 15 == 0 else (78, 3) if i % 5 == 0 else (82, 1)
        a = math.radians(i * 6)
        sn, cs = math.sin(a), math.cos(a)
        d.line([(88 + r_in * sn, 88 - r_in * cs), (88 + 86 * sn, 88 - 86 * cs)], fill=1, width=pen)
    ring = np.asarray(img).astype(bool)
    g = []
    for i in range(4):
        x, y = 88 * (i % 2), 88 * (i // 2)
        g.append((ord("0") + i, ring[y:y + 88, x:x + 88], 0, 0, 88))
    return "ring", 88, 88, g


# ---------- Escrita (formato BMFont de texto) ----------

def write_font(name, line_height, base, glyphs):
    sheet_w = 256
    x = y = row_h = 0
    pos = []
    for _, m, _, _, _ in glyphs:
        h, w = m.shape
        if x + w + 1 > sheet_w:
            x, y, row_h = 0, y + row_h + 1, 0
        pos.append((x, y))
        x += w + 1
        row_h = max(row_h, h)
    sheet_h = 1 << (y + row_h - 1).bit_length()

    sheet = np.zeros((sheet_h, sheet_w, 4), np.uint8)
    sheet[..., :3] = 255
    lines = []
    for (code, m, xo, yo, adv), (px, py) in zip(glyphs, pos):
        h, w = m.shape
        sheet[py:py + h, px:px + w, 3] = m * 255
        lines.append(f"char id={code} x={px} y={py} width={w} height={h} "
                     f"xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15")
    out = os.path.join(ROOT, "resources", "fonts")
    Image.fromarray(sheet, "RGBA").save(os.path.join(out, name + ".png"))
    with open(os.path.join(out, name + ".fnt"), "w", encoding="utf-8") as f:
        f.write(f'info face="{name}" size={line_height} bold=1 italic=0 charset="" unicode=1 '
                'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1\n')
        f.write(f"common lineHeight={line_height} base={base} scaleW={sheet_w} scaleH={sheet_h} "
                "pages=1 packed=0\n")
        f.write(f'page id=0 file="{name}.png"\nchars count={len(lines)}\n' + "\n".join(lines) + "\n")
    print(f"{name}: {len(glyphs)} glifos, folha {sheet_w}x{sheet_h}")


# ---------- Stencil (4.º estilo) ----------
# Para trocar o tipo da hora e do disco basta mudar STENCIL_TTF (e STENCIL_DAY/SMALL, se preciso):
# o tamanho da hora é calculado. Black Ops One: "BlackOpsOne-Regular.ttf" (≈ 51 px).
STENCIL_TTF = os.path.join(TOOLS, "fonts", "StardosStencil-Bold.ttf")
BRAND_TTF = os.path.join(TOOLS, "fonts", "BarlowCondensed-SemiBold.ttf")
STENCIL_THRESHOLD = 128
STENCIL_MAX_W = 168   # largura máxima da hora (ecrã de 176 px)
STENCIL_DAY = 26      # dia do mês
STENCIL_SMALL = 11    # dia da semana e mês
BRAND_SIZE = 15       # "appleton"


def ink(font, ch):
    """Máscara 1 bit de um carácter, com a posição da tinta em relação à origem."""
    adv = int(round(font.getlength(ch)))
    asc, desc = font.getmetrics()
    pad = 8
    img = Image.new("L", (adv + 2 * pad, asc + desc + 2 * pad), 0)
    ImageDraw.Draw(img).text((pad, pad), ch, font=font, fill=255)
    m = np.asarray(img) >= STENCIL_THRESHOLD
    ys, xs = np.nonzero(m)
    return (m[ys.min():ys.max() + 1, xs.min():xs.max() + 1],
            int(xs.min()) - pad, int(ys.min()) - pad, adv)


def ink_font(name, ttf, size, chars, track, tabular="", ref=None, natural=False):
    """Fonte cuja altura de linha é a altura da tinta (de ref, ou de todos os glifos):
    assim TEXT_JUSTIFY_VCENTER centra a tinta e não a caixa da fonte.
    Os glifos de tabular ficam numa célula da largura do maior, ao centro.
    Com natural, o espaçamento é o do tipo; senão, tinta + track (track/2 de cada lado)."""
    font = ImageFont.truetype(ttf, size)
    g = {ch: ink(font, ch) for ch in chars}
    ref = ref or chars
    top = min(g[c][2] for c in ref)
    bottom = max(g[c][2] + g[c][0].shape[0] for c in ref)
    cell = max((g[c][0].shape[1] for c in tabular), default=0)
    glyphs = []
    for ch in chars:
        m, x0, y0, adv = g[ch]
        w = m.shape[1]
        if natural:
            xo = x0
        elif ch in tabular:
            xo, adv = track // 2 + (cell - w) // 2, cell + track
        else:
            xo, adv = track // 2, w + track
        glyphs.append((ord(ch), m, xo, y0 - top, adv))
    return name, bottom - top, bottom - top, glyphs


def time_width(glyphs, s):
    adv = {chr(c): a for c, _, _, _, a in glyphs}
    return sum(adv[ch] for ch in s)


def stencil_fonts():
    """Hora no maior tamanho em que a pior das 1440 horas (24 h e 12 h) cabe em STENCIL_MAX_W."""
    times = {f"{h:02d}:{m:02d}" for h in range(24) for m in range(60)}
    times |= {f"{h % 12 or 12}:{m:02d}" for h in range(24) for m in range(60)}
    best = None
    for size in range(30, 120):
        track = max(2, round(size * 0.06))
        f = ink_font("sthour", STENCIL_TTF, size, DIGITS + ":", track, tabular=DIGITS)
        worst = max(time_width(f[3], t) - track for t in times)  # sem a meia folga das pontas
        if worst > STENCIL_MAX_W:
            break
        best = (size, worst, f)
    size, worst, f = best
    print(f"sthour: {size} px, pior hora {worst} px de largura, {f[1]} px de altura")
    write_font(*f)
    write_font(*ink_font("stday", STENCIL_TTF, STENCIL_DAY, DIGITS, 2, tabular=DIGITS))
    write_font(*ink_font("stsmall", STENCIL_TTF, STENCIL_SMALL, UPPER, 1, ref="EHT"))
    write_font(*ink_font("stbrand", BRAND_TTF, BRAND_SIZE, "aelnopt", 0, natural=True))


if __name__ == "__main__":
    # Símbolo de grau desenhado à mão (anel de 5 px), como na folha de design.
    ring5 = art(".###.", "#...#", "#...#", "#...#", ".###.")
    # f9 serve as linhas do Surf e a linha 2 da janela do Surf: também leva o grau.
    ring4 = art(".##.", "#..#", "#..#", ".##.")
    write_font(*text_font("f9", 9, TEXT, degree=(ring4, 0, 2, 5)))
    write_font(*text_font("f13", 13, TEXT, degree=(ring5[1:, 1:] | ring5[:-1, :-1], 1, 3, 6)))
    # f17 também serve a linha 1 da janela: precisa das unidades e dos rumos.
    write_font(*text_font("f17", 17, DIGITS + "-%/KTNESWZkmhft", degree=(ring5, 2, 3, 8)))
    # f28: HHMM do Zulu; o Surf usa também "." e "-" (altura e período da ondulação).
    write_font(*text_font("f28", 28, DIGITS + UPPER + ".-"))
    # f22: hora do Surf, mais o bloco em xadrez que enche a curva da maré
    # ('#': 145 x 18 px, aceso onde (x + y) do ecrã é par quando desenhado em (16, 109)).
    name, lh, base, glyphs = text_font("f22", 22, DIGITS + ":-")
    yy, xx = np.mgrid[0:18, 0:145]
    glyphs.append((ord("#"), ((xx + 16 + yy + 109) % 2) == 0, 0, 0, 145))
    write_font(name, lh, base, glyphs)
    name, lh, base, glyphs = text_font("f46", 46, DIGITS)  # dia do DTG do Zulu, em xadrez
    write_font(name, lh, base, checker(glyphs))
    write_font(*icon_font())
    write_font(*ring_font())
    name, lh, base, glyphs = stencil_font("stencil34", 46, DIGITS + "Z", large=True)
    # Keep solid time digits; map checkerboard day digits to A-J / a-j.
    day_glyphs = checker(glyphs[:10])
    day_glyphs = [(code + 17 if ord("0") <= code <= ord("9") else code,
                   mask, xo, yo, adv) for code, mask, xo, yo, adv in day_glyphs]
    write_font(name, lh, base, glyphs + day_glyphs)
    for size in (9, 13, 17):
        write_font(*stencil_font(f"stencil{size}", size, TEXT + "°"))
    stencil_fonts()
