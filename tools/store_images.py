"""Gera as imagens da loja Connect IQ a partir de capturas do simulador.

Uso:  python tools/store_images.py <pasta com as capturas>
A pasta tem as capturas da janela do simulador (Instinct 3 Solar, escala 1:1)
com os nomes navy-light.png, navy-dark.png, zulu-light.png, zulu-dark.png,
surf.png, surf-light.png, stencil-dark.png e stencil-light.png (variantes de demonstração, test-*.jungle).

Saída em store/:
  icon-500.png          ícone da loja, 500 x 500 (10 px de margem)
  hero-1440x720.jpg     imagem de destaque, 1440 x 720
  screenshot-*.png      um ecrã por variante, 500 x 500
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
OUT = os.path.join(ROOT, "store")
FONT = os.path.join(TOOLS, "DejaVuSansCondensed-Bold.ttf")
BOX = (101, 201, 297, 397)  # janela do simulador: ecrã de 176 px a partir de (10, 10), mais o aro
# Forma do ecrã do Instinct 3 (coordenadas de BOX): quadrado de 176 px com os cantos
# cortados por um círculo de raio 99,5, mais o aro redondo da subjanela.
SQUARE = (10, 186)
CIRCLE = (98, 98, 99.5)
LENS = (154, 44, 37)

VARIANTS = ["navy-light", "navy-dark", "zulu-light", "zulu-dark", "surf", "surf-light",
            "stencil-dark", "stencil-light"]


def shape(n, grow, origin=0.0):
    """Máscara da forma do ecrã, alargada grow px de BOX, numa grelha de n x n que
    começa em origin (px de BOX) e tem a escala de BOX a ocupar n px."""
    k = n / (BOX[2] - BOX[0] - 2 * origin)
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / k + origin
    lo, hi = SQUARE[0] - grow, SQUARE[1] + grow
    m = (xx >= lo) & (xx < hi) & (yy >= lo) & (yy < hi)
    m &= (xx - CIRCLE[0]) ** 2 + (yy - CIRCLE[1]) ** 2 <= (CIRCLE[2] + grow) ** 2
    m |= (xx - LENS[0]) ** 2 + (yy - LENS[1]) ** 2 <= (LENS[2] + grow) ** 2
    return Image.fromarray((m * 255).astype(np.uint8))


def screen(src, name):
    """Ecrã a 1 bit (preto e branco), com o aro vermelho da subjanela a cores."""
    a = np.asarray(Image.open(os.path.join(src, name + ".png")).convert("RGB").crop(BOX)).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    red = (r > 140) & (g < 120) & (b < 100)
    lum = (r * 299 + g * 587 + b * 114) // 1000
    out = np.where(lum[..., None] > 128, 255, 0).repeat(3, axis=2)
    out[red] = (222, 70, 20)
    return Image.fromarray(out.astype(np.uint8), "RGB")


def watch(src, name, size):
    """Ecrã ampliado (vizinho mais próximo, depois redução suave) numa caixa escura."""
    im = screen(src, name)
    face = int(size * 0.88)
    k = -(-face // im.width)
    big = im.resize((im.width * k, im.height * k), Image.NEAREST).resize((face, face), Image.LANCZOS)
    off = (size - face) // 2
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ss = 4  # supersampling dos contornos
    unit = (BOX[2] - BOX[0]) / face          # px de BOX por px da imagem
    # Caixa do relógio: a mesma forma, alargada até à margem, sobre a grelha toda.
    case = shape(size * ss, off * unit - 1, -off * unit).resize((size, size), Image.LANCZOS)
    out.paste(Image.new("RGBA", (size, size), (34, 34, 36, 255)), (0, 0), case)
    face_mask = shape(face * ss, 0).resize((face, face), Image.LANCZOS)
    out.paste(big.convert("RGBA"), (off, off), face_mask)
    return out


def main(src):
    os.makedirs(OUT, exist_ok=True)

    # Ícone: o Navy escuro, 480 px com 10 px de margem.
    icon = Image.new("RGBA", (500, 500), (0, 0, 0, 0))
    icon.alpha_composite(watch(src, "navy-dark", 480), (10, 10))
    icon.save(os.path.join(OUT, "icon-500.png"), optimize=True)

    # Ecrãs de cada variante, 500 x 500 em fundo branco.
    for name in VARIANTS:
        shot = Image.new("RGBA", (500, 500), (255, 255, 255, 255))
        shot.alpha_composite(watch(src, name, 460), (20, 20))
        shot.convert("RGB").save(os.path.join(OUT, "screenshot-" + name + ".png"), optimize=True)

    # Destaque: três estilos, nome e frase.
    hero = Image.new("RGBA", (1440, 720), (14, 22, 38, 255))
    d = ImageDraw.Draw(hero)
    title = ImageFont.truetype(FONT, 76)
    tag = ImageFont.truetype(FONT, 34)
    d.text((720, 70), "TÁTICO NAVY", font=title, fill=(255, 255, 255), anchor="mm")
    d.text((720, 135), "Navy · Zulu · Surf — Instinct 3 Solar", font=tag,
           fill=(200, 210, 225), anchor="mm")
    for i, name in enumerate(["navy-light", "zulu-dark", "surf-light"]):
        hero.alpha_composite(watch(src, name, 420), (60 + i * 450, 230))
    hero.convert("RGB").save(os.path.join(OUT, "hero-1440x720.jpg"), quality=88, optimize=True)

    for f in sorted(os.listdir(OUT)):
        p = os.path.join(OUT, f)
        if f.endswith((".png", ".jpg")):
            print(f, Image.open(p).size, os.path.getsize(p) // 1024, "kB")


if __name__ == "__main__":
    main(sys.argv[1])
