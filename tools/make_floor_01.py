#!/usr/bin/env python3
"""Dibuja data/floors/floor_01.txt (160x120 casillas) a partir del trazado hecho a mano de aquí abajo.
   python3 tools/make_floor_01.py [mapa.png]   — con una ruta, además pinta el plano para revisarlo."""
import json, math, os, random, sys

COLS, ROWS = 160, 120
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = random.Random(7)
grid = [['#'] * COLS for _ in range(ROWS)]

# Claros: (columna, fila, radio en casillas)
CLEARINGS = [
    (16, 104, 8),                                      # la linde
    (33, 94, 5), (22, 75, 6), (47, 72, 6), (48, 93, 4), (38, 66, 3),  # las pistas
    (55, 56, 8),                                       # el alto desde el que se ven los campamentos
    (57, 20, 10),                                      # campamento del norte: los presos
    (68, 98, 10),                                      # campamento del sur: el cargamento
    (48, 40, 4), (64, 77, 4), (26, 36, 5), (78, 60, 7),   # descansos del camino y boca del puente
    (104, 55, 6), (118, 50, 5), (118, 34, 4),
    (136, 29, 11),                                     # claro alto del capitán
    (150, 13, 6),                                      # el arco
    (92, 9, 5),                                        # secreto: la cueva tras la cascada
    (11, 15, 5),                                       # secreto: el soto de Garrick
    (149, 101, 7),                                     # secreto: el santuario viejo
]
# Sendas: puntos por los que pasan, ancho (radio) y si son camino de tierra.
PATHS = [
    ([(16, 104), (27, 101), (35, 93), (30, 85), (22, 76), (27, 66), (38, 65), (46, 72), (56, 68), (55, 56)], 2.6, True),
    ([(35, 93), (44, 98), (53, 89), (47, 81), (47, 72)], 2.0, False),                   # desvío de la linde
    ([(55, 56), (47, 49), (47, 40), (53, 33), (63, 31), (57, 21)], 2.4, True),          # al norte
    ([(55, 56), (65, 62), (63, 76), (73, 84), (68, 97)], 2.4, True),                    # al sur
    ([(57, 20), (42, 22), (32, 27), (26, 36), (30, 50), (27, 66)], 1.8, False),         # atajo de vuelta
    ([(55, 56), (65, 52), (78, 60), (85, 56), (93, 56), (104, 55)], 2.4, True),         # al puente
    ([(64, 24), (73, 30), (76, 44), (78, 60)], 2.0, False),                             # del norte al puente
    ([(75, 94), (80, 82), (76, 70), (78, 60)], 2.0, False),                             # del sur al puente
    ([(104, 55), (112, 61), (121, 53), (114, 42), (121, 33), (136, 29)], 2.6, True),    # al capitán
    ([(136, 29), (146, 24), (145, 17), (150, 12)], 2.2, True),                          # al arco
    ([(57, 20), (68, 13), (78, 15), (86, 8), (92, 9)], 2.2, False),                     # a la cueva
    ([(32, 27), (27, 17), (19, 21), (11, 15)], 2.1, False),                             # al soto
    ([(112, 61), (121, 74), (134, 81), (133, 93), (149, 101)], 2.2, False),             # al santuario
]
RIVER = [(103, 8), (99, 16), (91, 25), (95, 39), (89, 55), (94, 70), (86, 89), (91, 104), (84, 121)]
BRIDGE = (84, 55, 11, 3)  # columna, fila, ancho, alto (empieza roto: en el mapa es agua)


def spline(points):
    out = []
    p = [points[0]] + points + [points[-1]]
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        steps = max(2, int(math.dist(b, c) * 3))
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * ((2 * b[k]) + (-a[k] + c[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t
                                    + (-a[k] + 3 * b[k] - 3 * c[k] + d[k]) * t ** 3) for k in (0, 1)))
    out.append(points[-1])
    return out


def disc(center, radius, char, ragged=0.0, only=None):
    cx, cy = center
    for r in range(int(cy - radius - 2), int(cy + radius + 3)):
        for c in range(int(cx - radius - 2), int(cx + radius + 3)):
            if not (2 <= c < COLS - 2 and 2 <= r < ROWS - 2):
                continue
            wobble = math.sin(c * 0.9 + r * 0.4) * math.cos(r * 0.7 - c * 0.3) * ragged
            if math.hypot(c + 0.5 - cx, r + 0.5 - cy) <= radius + wobble and (only is None or grid[r][c] in only):
                grid[r][c] = char


for x, y, radius in CLEARINGS:
    disc((x, y), radius, '.', 1.3)
for points, width, _ in PATHS:
    for p in spline(points):
        disc(p, width, '.', 0.7)
for points, width, road in PATHS:
    if road:
        for p in spline(points):
            disc(p, 1.25, '=', 0.35, only='.')
for p in spline(RIVER):
    disc(p, 2.6, '~', 0.5)
disc((103, 9), 3.0, '~')
disc((136, 29), 17.0, '.', 0.15, only='#')  # el claro del capitán: ancho y sin recovecos, para moverse
grid[104][16] = 'S'
grid[10][151] = 'X'
open(os.path.join(ROOT, 'data/floors/floor_01.txt'), 'w').write('\n'.join(''.join(row) for row in grid) + '\n')

if len(sys.argv) > 1:
    from PIL import Image, ImageDraw
    size = 8
    colors = {'#': (30, 70, 34), '.': (120, 185, 60), '=': (200, 160, 100), '~': (50, 130, 210), 'S': (255, 255, 255), 'X': (255, 200, 0)}
    image = Image.new('RGB', (COLS * size, ROWS * size))
    draw = ImageDraw.Draw(image)
    for r, row in enumerate(grid):
        for c, ch in enumerate(row):
            draw.rectangle([c * size, r * size, c * size + size - 1, r * size + size - 1], fill=colors[ch])
    data = json.load(open(os.path.join(ROOT, 'data/floors/floor_01.json')))
    def mark(at, color, label):
        x, y = at[0] * size + 4, at[1] * size + 4
        draw.ellipse([x - 4, y - 4, x + 4, y + 4], fill=color)
        draw.text((x + 5, y - 5), label, fill=(255, 255, 255))
    for g in data.get('groups', []):
        mark(g['at'], (220, 40, 40), g['id'])
    for key, color in (('bonfires', (90, 200, 255)), ('chests', (255, 200, 40)), ('notes', (255, 255, 255)), ('nodes', (255, 120, 200))):
        for spec in data.get(key, []):
            mark(spec['at'], color, '')
    image.save(sys.argv[1])
