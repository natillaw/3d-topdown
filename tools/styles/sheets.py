"""Monta las láminas a partir de las capturas de shots.tscn:  python sheets.py <capturas> <salida>"""
import re, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont

raw, out = Path(sys.argv[1]), Path(sys.argv[2])
root = Path(__file__).resolve().parents[2]
BG, TEXT, SOFT, GOLD = "#17151e", "#f2ede4", "#a9a3b3", "#ffc85e"
SWATCHES = [("skin", "Piel"), ("hair", "Pelo"), ("metal", "Metal"), ("cloth", "Tela"), ("leather", "Cuero"),
            ("gold", "Oro"), ("grass", "Hierba"), ("dirt", "Tierra"), ("rock", "Roca"), ("moss", "Musgo"),
            ("foliage", "Follaje"), ("leaves_red", "Árbol rojo"), ("water", "Agua"), ("wood", "Madera"),
            ("wall", "Muro"), ("roof", "Tejado"), ("fx", "Efectos")]
palette = dict(re.findall(r'"(\w+)": Color\("([0-9a-f]{6})"\)', (root / "client/art/art_kit.gd").read_text("utf-8")))


def font(size, bold=False):
    return ImageFont.truetype("C:/Windows/Fonts/%s.ttf" % ("segoeuib" if bold else "segoeui"), size)


def load(name):
    return Image.open(raw / (name + ".png")).convert("RGB")


final = Image.new("RGB", (1920, 1880), BG)
d = ImageDraw.Draw(final)
d.text((26, 22), "5", font=font(70, True), fill=GOLD)
d.text((92, 18), "Pintado a mano + contorno en personajes", font=font(48, True), fill=TEXT)
d.text((94, 80), "El estilo elegido sin cambios, más un contorno fino (1,5 px a 720p) solo en los personajes.",
       font=font(23), fill=SOFT)
final.paste(load("juego_15"), (24, 122))
final.paste(load("cerca_15"), (1328, 122))
d.text((24, 856), "Vista de juego · 1280×720, cámara real", font=font(22), fill=SOFT)
d.text((1328, 856), "De cerca", font=font(22), fill=SOFT)
d.text((24, 904), "Paleta", font=font(27, True), fill=TEXT)
for i, (role, name) in enumerate(SWATCHES):
    x = 24 + i * 110
    d.rectangle((x, 946, x + 101, 1031), fill="#" + palette[role])
    d.text((x + 51, 1052), name, font=font(17), fill=TEXT, anchor="mm")
final.paste(load("detalle"), (24, 1100))
final.paste(load("enemigo"), (948, 1100))
d.text((24, 1832), "Cara y armadura: sin líneas en ojos, cejas ni boca", font=font(22), fill=SOFT)
d.text((948, 1832), "Armadura oscura sobre suelo", font=font(22), fill=SOFT)
final.save(out / "estilo_final.png")

# Antes y después: la lámina elegida frente a la nueva, y el escenario ampliado.
old = Image.open(root / "docs/estilos/estilo_5.png").convert("RGB")
both = Image.new("RGB", (2572, 1540), BG)
d = ImageDraw.Draw(both)
for x, title, game in [(12, "Antes: estilo_5 (la elegida)", old.crop((24, 122, 1304, 842))),
                       (1292, "Ahora: ArtKit con contorno", load("juego_15"))]:
    d.text((x, 8), title, font=font(30, True), fill=TEXT)
    both.paste(game, (x, 56))
    both.paste(game.crop((370, 270, 870, 500)).resize((1280, 589), Image.LANCZOS), (x, 788))
    d.text((x, 1390), "Ampliado: solo cambia el contorno de los personajes", font=font(22), fill=SOFT)
d.text((12, 1440), "Escenario, luz, paleta y pinceladas son los mismos; la posición exacta de algunas pinceladas cambia.",
       font=font(22), fill=SOFT)
both.save(out / "comparacion_5_vs_final.png")

# Cuánto cambia la imagen sin el contorno respecto de la lámina elegida.
diff = ImageChops.difference(old.crop((24, 122, 1304, 842)), load("juego_sin")).convert("L")
h = diff.histogram()
print("diferencia media %.2f/255; píxeles con diferencia > 24: %.2f%%"
      % (sum(i * v for i, v in enumerate(h)) / sum(h), 100 * sum(h[25:]) / sum(h)))
diff.point(lambda v: min(255, v * 4)).save(raw / "diff_antes.png")
