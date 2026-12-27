"""Monta las hojas de cuadros del arquero (y el clip animado) a partir de tools/archer_shots.gd.
python tools/archer_sheets.py CARPETA_CUADROS CARPETA_SALIDA [jugada...]"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

COLUMNS = 6
src, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
for play in sys.argv[3:] or [p.name for p in src.iterdir() if p.is_dir()]:
    frames = [Image.open(f).convert("RGB") for f in sorted((src / play).glob("*.png"))]
    if not frames:
        continue
    if play == "demo":
        frames[0].save(out / "arquero.webp", save_all=True, append_images=frames[1:], duration=67, loop=0, quality=80, method=4)
        continue
    w, h = frames[0].size
    w, h = w * 3 // 4, h * 3 // 4
    sheet = Image.new("RGB", (w * COLUMNS, h * ((len(frames) + COLUMNS - 1) // COLUMNS)), "black")
    for i, frame in enumerate(frames):
        cell = frame.resize((w, h), Image.LANCZOS)
        ImageDraw.Draw(cell).text((5, 3), str(i), fill="white")
        sheet.paste(cell, ((i % COLUMNS) * w, (i // COLUMNS) * h))
    sheet.save(out / f"{play}.png")
