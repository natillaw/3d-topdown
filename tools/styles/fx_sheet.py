"""Monta la lámina de efectos:  python fx_sheet.py <capturas> <salida>"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

raw, out = Path(sys.argv[1]), Path(sys.argv[2])
LABELS = ["estela", "tajo", "estocada", "polvo", "grietas", "impacto", "onda", "aura", "bloqueo", "sangre",
          "abierto", "parry", "avisos", "torbellino", "golpe al suelo"]
SPOTS = [(150, 215), (385, 215), (600, 215), (840, 215), (1095, 420), (150, 440), (385, 440), (630, 440),
         (870, 440), (640, 640), (150, 640), (400, 640), (870, 640), (1130, 640), (270, 325)]
RAMPS = [("steel", "Acero (guerrero)"), ("berserker", "Berserker"), ("muro", "Muro"), ("knight", "Caballero")]
font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 17)
title = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 30)

sheet = Image.new("RGB", (2572, 1540), "#17151e")
for i, (ramp, name) in enumerate(RAMPS):
    image = Image.open(raw / ("fx_%s.png" % ramp)).convert("RGB")
    d = ImageDraw.Draw(image)
    for label, (x, y) in zip(LABELS, SPOTS):
        d.text((x, y + 40), label, font=font, fill="#f2ede4", anchor="mm", stroke_width=3, stroke_fill="#17151e")
    x, y = (i % 2) * 1292, (i // 2) * 770
    sheet.paste(image, (x, y + 46))
    ImageDraw.Draw(sheet).text((x + 8, y + 4), name, font=title, fill="#ffc85e")
sheet.save(out / "efectos.png")
