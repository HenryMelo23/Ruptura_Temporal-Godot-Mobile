#!/usr/bin/env python3
"""Recorta as folhas aprovadas da Acorrentada v2 em quadros 256x256.

As folhas permanecem preservadas em .agent_logs/codex_fx/sheets/acorrentada_v2.
Este utilitario apenas remove o fundo magenta, aplica uma escala unica por
animacao, ancora a base em y=246 e recalcula os pontos dos aros das algemas.
"""

from __future__ import annotations

import json
import math
import sys
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
SRC = ROOT / ".agent_logs/codex_fx/sheets/acorrentada_v2"
OUT = ROOT / "assets/sprites/player/acorrentada"
LOG = ROOT / ".agent_logs/codex_fx"

FRAME_SIZE = 256
TARGET_HEIGHT = 170
TARGET_X = 128
TARGET_FOOT_Y = 246

# nome: (colunas, linhas, quantidade, quadro de referencia)
SPECS = {
    "idle": (4, 1, 4, 0),
    "run_right": (6, 1, 6, 0),
    "run_down": (6, 1, 6, 0),
    "run_up": (6, 1, 6, 0),
    "whip_l": (5, 1, 5, 0),
    "whip_r": (5, 1, 5, 0),
    "arc_snap": (6, 1, 6, 0),
    "hop": (6, 1, 6, 5),
    "spin": (8, 1, 8, 0),
    "grapple_throw": (4, 1, 4, 0),
    "grapple_zip": (3, 1, 3, 0),
    "absorb": (8, 1, 8, 0),
    "ignite": (6, 1, 6, 0),
    "parry_stance": (2, 1, 2, 0),
    "parry_l": (5, 1, 5, 0),
    "parry_both": (5, 1, 5, 0),
    "parry_r": (5, 1, 5, 0),
    "stunned": (4, 1, 4, 0),
    "damage": (3, 1, 3, 2),
}

# Quadros em que uma das argolas fica escondida, encostada em outra forma ou
# aberta para o fundo. Nesses casos nao existem dois furos fechados para a
# deteccao automatica; os pontos abaixo foram conferidos na previa ampliada.
ANCHOR_OVERRIDES = {
    ("grapple_zip", 0): [76, 190, 220, 156],
    ("grapple_zip", 1): [76, 190, 222, 162],
    ("grapple_zip", 2): [76, 185, 224, 161],
    ("hop", 0): [103, 191, 163, 204],
    ("ignite", 1): [139, 178, 107, 179],
    ("ignite", 3): [150, 184, 105, 184],
    ("land", 0): [175, 205, 91, 217],
    ("parry_both", 0): [161, 187, 113, 181],
    ("parry_both", 1): [160, 182, 113, 177],
    ("parry_both", 4): [161, 187, 113, 181],
    ("parry_r", 2): [95, 191, 154, 172],
    ("parry_r", 3): [94, 188, 159, 187],
    ("run_right", 0): [88, 183, 107, 180],
    ("run_right", 3): [89, 183, 105, 176],
    ("run_right", 4): [88, 183, 104, 177],
    ("run_right", 5): [89, 182, 105, 175],
    ("whip_r", 0): [89, 159, 162, 184],
    ("whip_r", 2): [100, 185, 160, 167],
    ("whip_r", 3): [106, 186, 158, 186],
    ("whip_r", 4): [93, 169, 162, 181],
}


def remove_magenta(image: Image.Image) -> Image.Image:
    image = image.convert("RGBA")
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = pixels[x, y]
            magenta = min(r, b) - g
            if r > 150 and b > 150 and g < 110 and abs(r - b) < 90:
                pixels[x, y] = (0, 0, 0, 0)
            elif magenta > 60 and r > 110 and b > 110:
                strength = min(1.0, (magenta - 60) / 120.0)
                nr = int(r - (r - g) * strength * 0.8)
                nb = int(b - (b - g) * strength * 0.8)
                pixels[x, y] = (nr, g, nb, int(a * (1.0 - strength * 0.85)))
    return image


def split_cells(image: Image.Image, cols: int, rows: int) -> list[Image.Image]:
    width, height = image.size
    result = []
    for row in range(rows):
        for col in range(cols):
            result.append(
                image.crop(
                    (
                        round(col * width / cols),
                        round(row * height / rows),
                        round((col + 1) * width / cols),
                        round((row + 1) * height / rows),
                    )
                )
            )
    return result


def alpha_bbox(image: Image.Image):
    return image.getchannel("A").point(lambda value: 255 if value > 40 else 0).getbbox()


def render_frame(cell: Image.Image, scale: float) -> Image.Image:
    box = alpha_bbox(cell)
    if box is None:
        raise ValueError("celula vazia em uma animacao obrigatoria")
    sprite = cell.crop(box)
    size = (max(1, round(sprite.width * scale)), max(1, round(sprite.height * scale)))
    sprite = sprite.resize(size, Image.Resampling.NEAREST)
    frame = Image.new("RGBA", (FRAME_SIZE, FRAME_SIZE), (0, 0, 0, 0))
    x = round(TARGET_X - sprite.width / 2)
    y = TARGET_FOOT_Y - sprite.height + 1
    frame.alpha_composite(sprite, (x, y))
    return frame


def enclosed_holes(image: Image.Image) -> list[tuple[float, float]]:
    """Centros de pequenas regioes transparentes cercadas (furos dos aros)."""
    alpha = image.getchannel("A")
    width, height = image.size
    opaque = [alpha.getpixel((x, y)) > 40 for y in range(height) for x in range(width)]
    seen = bytearray(width * height)
    holes = []
    for start in range(width * height):
        if opaque[start] or seen[start]:
            continue
        queue = deque([start])
        seen[start] = 1
        points = []
        touches_edge = False
        while queue:
            index = queue.popleft()
            x, y = index % width, index // width
            points.append((x, y))
            if x == 0 or y == 0 or x == width - 1 or y == height - 1:
                touches_edge = True
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if not (0 <= nx < width and 0 <= ny < height):
                    continue
                ni = ny * width + nx
                if not opaque[ni] and not seen[ni]:
                    seen[ni] = 1
                    queue.append(ni)
        if touches_edge or not (4 <= len(points) <= 220):
            continue
        xs = [point[0] for point in points]
        ys = [point[1] for point in points]
        hole_w = max(xs) - min(xs) + 1
        hole_h = max(ys) - min(ys) + 1
        if 2 <= hole_w <= 18 and 2 <= hole_h <= 18 and 0.45 <= hole_w / hole_h <= 2.2:
            holes.append((sum(xs) / len(xs), sum(ys) / len(ys)))
    return holes


def nearest_distinct_pair(candidates, legacy):
    if len(candidates) < 2:
        return None
    lx, ly, rx, ry = legacy
    best = None
    for li, left in enumerate(candidates):
        for ri, right in enumerate(candidates):
            if li == ri:
                continue
            score = (left[0] - lx) ** 2 + (left[1] - ly) ** 2
            score += (right[0] - rx) ** 2 + (right[1] - ry) ** 2
            if best is None or score < best[0]:
                best = (score, left, right)
    return best[1], best[2]


def ring_anchors(frame: Image.Image, legacy):
    pair = nearest_distinct_pair(enclosed_holes(frame), legacy)
    if pair is None:
        return list(legacy), True
    left, right = pair
    return [round(left[0]), round(left[1]), round(right[0]), round(right[1])], False


def slice_animation(name, cols, rows, count, ref_index):
    sheet = remove_magenta(Image.open(SRC / f"{name}.png"))
    cells = split_cells(sheet, cols, rows)[:count]
    ref_box = alpha_bbox(cells[ref_index])
    if ref_box is None:
        raise ValueError(f"{name}: quadro de referencia vazio")
    ref_height = ref_box[3] - ref_box[1]
    scale = TARGET_HEIGHT / ref_height
    frames = [render_frame(cell, scale) for cell in cells]
    for index, frame in enumerate(frames, 1):
        frame.save(OUT / f"{name}_{index:02d}.png", optimize=True)
    return frames, ref_height, scale


def write_preview(frames_by_anim, anchors):
    thumb = 128
    rows = []
    reference = Image.open(ROOT / "assets/sprites/player/geovana_v2/idle_01.png").convert("RGBA")
    for name, frames in frames_by_anim.items():
        strip = Image.new("RGBA", (thumb * (len(frames) + 1), thumb), (28, 25, 36, 255))
        strip.alpha_composite(reference.resize((thumb, thumb), Image.Resampling.NEAREST), (0, 0))
        for index, frame in enumerate(frames):
            marked = frame.copy()
            draw = ImageDraw.Draw(marked)
            lx, ly, rx, ry = anchors[name][index]
            draw.line((lx - 4, ly - 4, lx + 4, ly + 4), fill=(255, 64, 64, 255), width=2)
            draw.line((lx - 4, ly + 4, lx + 4, ly - 4), fill=(255, 64, 64, 255), width=2)
            draw.line((rx - 4, ry - 4, rx + 4, ry + 4), fill=(64, 160, 255, 255), width=2)
            draw.line((rx - 4, ry + 4, rx + 4, ry - 4), fill=(64, 160, 255, 255), width=2)
            strip.alpha_composite(marked.resize((thumb, thumb), Image.Resampling.NEAREST), ((index + 1) * thumb, 0))
        rows.append(strip)
    width = max(row.width for row in rows)
    preview = Image.new("RGBA", (width, len(rows) * thumb), (28, 25, 36, 255))
    for index, row in enumerate(rows):
        preview.alpha_composite(row, (0, index * thumb))
    preview.save(LOG / "preview_acorrentada.png", optimize=True)


def distance_to_opaque(frame: Image.Image, x: int, y: int) -> float:
    alpha = frame.getchannel("A")
    points = [
        (px, py)
        for py in range(frame.height)
        for px in range(frame.width)
        if alpha.getpixel((px, py)) > 40
    ]
    return min(math.hypot(px - x, py - y) for px, py in points)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    LOG.mkdir(parents=True, exist_ok=True)
    legacy_path = OUT / "hands.json"
    legacy = json.loads(legacy_path.read_text())
    frames_by_anim = {}
    audit = []
    for name, spec in SPECS.items():
        frames, ref_height, scale = slice_animation(name, *spec)
        frames_by_anim[name] = frames
        audit.append(f"{name}: {len(frames)} quadros; referencia={ref_height}px; escala={scale:.5f}")

    entry = remove_magenta(Image.open(SRC / "entry_fall_land.png"))
    entry_cells = split_cells(entry, 4, 2)[:8]
    entry_ref = alpha_bbox(entry_cells[7])
    entry_scale = TARGET_HEIGHT / (entry_ref[3] - entry_ref[1])
    entry_frames = [render_frame(cell, entry_scale) for cell in entry_cells]
    for index, frame in enumerate(entry_frames[:4], 1):
        frame.save(OUT / f"fall_{index:02d}.png", optimize=True)
    for index, frame in enumerate(entry_frames[4:], 1):
        frame.save(OUT / f"land_{index:02d}.png", optimize=True)
    frames_by_anim["fall"] = entry_frames[:4]
    frames_by_anim["land"] = entry_frames[4:]
    audit.append(f"entry_fall_land: 8 quadros; referencia={entry_ref[3]-entry_ref[1]}px; escala={entry_scale:.5f}")

    anchors = {}
    fallback_count = 0
    for name, frames in frames_by_anim.items():
        old_rows = legacy[name]
        anchors[name] = []
        for index, frame in enumerate(frames):
            override = ANCHOR_OVERRIDES.get((name, index))
            if override is not None:
                anchor, fallback = override, False
            else:
                anchor, fallback = ring_anchors(frame, old_rows[index])
            anchors[name].append(anchor)
            fallback_count += int(fallback)
    legacy_path.write_text(json.dumps(anchors, indent=2) + "\n")
    write_preview(frames_by_anim, anchors)
    audit.append(
        f"ancoras: {sum(len(rows) for rows in anchors.values())}; "
        f"overrides_conferidos={len(ANCHOR_OVERRIDES)}; fallbacks={fallback_count}"
    )
    all_frames = [frame for frames in frames_by_anim.values() for frame in frames]
    magenta_pixels = sum(
        1
        for frame in all_frames
        for r, g, b, alpha in frame.get_flattened_data()
        if alpha > 0 and r > 200 and g < 60 and b > 200
    )
    foot_violations = []
    for name, frames in frames_by_anim.items():
        for index, frame in enumerate(frames, 1):
            box = alpha_bbox(frame)
            if name != "grapple_zip" and not 240 <= box[3] - 1 <= 248:
                foot_violations.append(f"{name}_{index:02d}:{box[3]-1}")
    anchor_distances = []
    for name, rows in anchors.items():
        for index, row in enumerate(rows):
            frame = frames_by_anim[name][index]
            anchor_distances.extend(
                (
                    distance_to_opaque(frame, row[0], row[1]),
                    distance_to_opaque(frame, row[2], row[3]),
                )
            )
    electric = Image.open(ROOT / "assets/sprites/player/geovana_v2/idle_01.png").convert("RGBA")
    electric_box = alpha_bbox(electric)
    acorrentada_box = alpha_bbox(frames_by_anim["idle"][0])
    electric_colors = len(
        {pixel for pixel in electric.get_flattened_data() if pixel[3] > 40}
    )
    acorrentada_colors = len(
        {
            pixel
            for pixel in frames_by_anim["idle"][0].get_flattened_data()
            if pixel[3] > 40
        }
    )
    audit.append(
        f"arquivos: combate={sum(spec[2] for spec in SPECS.values())}; "
        f"entrada=8; rgba_256={len(all_frames)}"
    )
    audit.append(
        f"alpha: magenta_residual={magenta_pixels}; "
        f"pes_fora_240_248={len(foot_violations)}"
    )
    audit.append(
        f"ancoras: distancia_maxima_ao_sprite={max(anchor_distances):.2f}px; "
        f"acima_6px={sum(distance > 6 for distance in anchor_distances)}"
    )
    audit.append(
        "comparacao_eletrica_idle: "
        f"eletrica={electric_box[2]-electric_box[0]}x{electric_box[3]-electric_box[1]} "
        f"cores={electric_colors}; "
        f"acorrentada={acorrentada_box[2]-acorrentada_box[0]}x{acorrentada_box[3]-acorrentada_box[1]} "
        f"cores={acorrentada_colors}"
    )
    audit.append("saida: 256x256 RGBA; altura de referencia=170; base y=246; filtro=NEAREST")
    (LOG / "audit_acorrentada.txt").write_text("\n".join(audit) + "\n")
    print("\n".join(audit))


if __name__ == "__main__":
    main()
