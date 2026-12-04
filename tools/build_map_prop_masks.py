#!/usr/bin/env python3
"""Recorte preciso dos objetos solidos pintados nos atlas de chao (troncos, tocos...).

So recorta: nao redesenha nem altera a arte do atlas.

Fonte: tools/map_prop_mask_hints.json -> contorno guia por ladrilho, em pixels do
ladrilho do atlas ("poly"), ou so a caixa do objeto ("box": x0, y0, x1, y1) quando
ele esta sobre chao liso e a propria textura serve de guia. O contorno e "grudado" na borda pintada por watershed sobre o
gradiente, numa faixa de +-band px; depois sai o serrilhado de 1 px.

Saida: assets/sprites/experimental/collision/<map_key>_props.png, 1024x1024 LA8
(4x4 ladrilhos de 256 px, no espaco do ladrilho COMO APARECE NO JOGO, igual ao SDF):
  L = recorte com borda suave (0..255), A = sombra pre-borrada do mesmo recorte.
Gerada uma vez, offline; o shader so amostra (nada de blur por quadro).

Auditoria e previa: .agent_logs/map_props/<map_key>_audit.txt e _preview.png.
Depois rode tools/build_map_collision.py para o SDF de colisao seguir o recorte.

Uso: python3 tools/build_map_prop_masks.py
"""
import json
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
HINTS = os.path.join(ROOT, "tools", "map_prop_mask_hints.json")
ATLAS_DIR = os.path.join(ROOT, "assets", "sprites", "experimental")
OUT_DIR = os.path.join(ATLAS_DIR, "collision")
LOG_DIR = os.path.join(ROOT, ".agent_logs", "map_props")
INSET = 0.095          # miolo do ladrilho mostrado pelo shader do chao
RES = 256              # pixels de mascara por ladrilho (1.5 unidades do mundo / px)
CHUNK = 384.0
FLAT_STD = 4.0         # desvio local da luma abaixo do qual o pixel e chao liso
SHADOW_SIGMA = 5.0     # px da mascara (~7.5 unidades do mundo)
SHADOW_OFFSET_PX = (13.0 / 1.5, 17.0 / 1.5)  # so para a previa; o jogo desloca no shader (shadow_offset)
SOFT_PX = 9.0          # pe que se funde ao chao (raizes): borda suave para dentro
LUMA = np.array([0.299, 0.587, 0.114], np.float32)


def disk(r):
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def poly_mask(points, w, h):
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).polygon([tuple(p) for p in points], fill=255)
    return np.asarray(im) > 127


def auto_guide(tile_rgb, box):
    """Guia pela propria arte quando o objeto esta sobre chao liso: textura/contorno
    dentro da caixa, fechado e sem buracos, so a maior ilha."""
    h, w = tile_rgb.shape[:2]
    luma = ndi.gaussian_filter(tile_rgb, (0.7, 0.7, 0)) @ LUMA
    mean = ndi.uniform_filter(luma, 5)
    std = np.sqrt(np.maximum(ndi.uniform_filter(luma * luma, 5) - mean * mean, 0.0))
    inside = np.zeros((h, w), bool)
    x0, y0, x1, y1 = box
    inside[y0:y1 + 1, x0:x1 + 1] = True
    # Lado de baixo na sombra e liso: entra por ser mais escuro que o chao em volta.
    ring = ndi.binary_dilation(inside, disk(14)) & ~ndi.binary_dilation(inside, disk(3))
    ground_luma = float(np.median(luma[ring])) if ring.any() else 38.0
    cand = ((std > 7.0) | (luma < ground_luma - 7.0) | (luma > ground_luma + 12.0)) & inside
    cand = ndi.binary_closing(cand, disk(3))
    cand = ndi.binary_fill_holes(cand)
    cand = ndi.binary_opening(cand, disk(2))
    labels, n = ndi.label(cand)
    if n == 0:
        return cand
    sizes = ndi.sum(cand, labels, range(1, n + 1))
    return labels == (int(np.argmax(sizes)) + 1)


def segment(tile_rgb, hint, band):
    h, w = tile_rgb.shape[:2]
    guide = poly_mask(hint["poly"], w, h) if "poly" in hint else auto_guide(tile_rgb, hint["box"])
    exclude = np.zeros_like(guide)
    for ex in hint.get("exclude", []):
        exclude |= poly_mask(ex, w, h)
    smooth = ndi.gaussian_filter(tile_rgb, (0.7, 0.7, 0))
    grad = np.zeros((h, w), np.float32)
    for ch in range(3):
        grad += np.hypot(ndi.sobel(smooth[..., ch], 0), ndi.sobel(smooth[..., ch], 1))
    grad_u16 = np.clip(grad / max(grad.max(), 1e-6) * 65535.0, 0, 65535).astype(np.uint16)
    markers = np.zeros((h, w), np.int16)
    # Chao pintado e liso: variacao local baixa vira fundo mesmo dentro da faixa do guia.
    luma = smooth @ LUMA
    mean = ndi.uniform_filter(luma, 7)
    flat = np.sqrt(np.maximum(ndi.uniform_filter(luma * luma, 7) - mean * mean, 0.0)) < FLAT_STD
    flat = ndi.binary_erosion(flat, disk(2))
    markers[~ndi.binary_dilation(guide, disk(band)) | exclude | (flat & ~ndi.binary_erosion(guide, disk(band)))] = 1
    markers[ndi.binary_erosion(guide, disk(band)) & ~exclude] = 2
    solid = ndi.watershed_ift(grad_u16, markers) == 2
    solid &= ~exclude
    solid = ndi.binary_fill_holes(solid)
    solid = ndi.binary_opening(solid, disk(1))
    labels, _ = ndi.label(solid)
    keep = np.unique(labels[markers == 2])
    solid = np.isin(labels, keep[keep > 0])
    # Tira o serrilhado de 1 px sem mover a borda.
    return ndi.gaussian_filter(solid.astype(np.float32), 1.0) > 0.5


def to_game_space(mask_atlas, tile_size, soft_regions=()):
    """Reamostra a mascara do ladrilho do atlas para o ladrilho como aparece no jogo.

    soft_regions: onde o objeto se funde ao chao (raizes de toco), a borda ganha uma
    rampa de SOFT_PX para dentro em vez do degrau, para o relevo nao virar uma costura.
    """
    soft = ndi.gaussian_filter(mask_atlas.astype(np.float32), 0.55)
    if soft_regions:
        h, w = mask_atlas.shape
        region = np.zeros_like(mask_atlas)
        for poly in soft_regions:
            region |= poly_mask(poly, w, h)
        region = ndi.gaussian_filter(region.astype(np.float32), 3.0)
        inside = ndi.distance_transform_edt(mask_atlas)
        ramp = np.clip((inside - 0.5) / SOFT_PX, 0.0, 1.0) * mask_atlas
        soft = soft * (1.0 - region) + ramp * region
    coords = (INSET + (1.0 - 2.0 * INSET) * (np.arange(RES) + 0.5) / RES) * tile_size - 0.5
    gy, gx = np.meshgrid(coords, coords, indexing="ij")
    return np.clip(ndi.map_coordinates(soft, [gy, gx], order=1, mode="nearest"), 0.0, 1.0)


def straight_cuts(alpha, rows=14, cols=22):
    """Cortes retos como na conferencia dos pedidos ao Codex (opaco>140, vazio<12)."""
    a = (alpha * 255.0)
    opaque, empty = a > 140, a < 12
    found = []
    h, w = a.shape
    for x in range(1, w - 1):
        for direction in (1, -1):
            run_rows = opaque[:, x] & opaque[:, x - direction] & empty[:, x + direction]
            run = longest_run(run_rows)
            if run >= rows:
                found.append(("vertical", x, run))
    for y in range(1, h - 1):
        for direction in (1, -1):
            run_cols = opaque[y, :] & opaque[y - direction, :] & empty[y + direction, :]
            run = longest_run(run_cols)
            if run >= cols:
                found.append(("horizontal", y, run))
    return found


def longest_run(flags):
    best = cur = 0
    for f in flags:
        cur = cur + 1 if f else 0
        best = max(best, cur)
    return best


def edge_alignment(tile_rgb, mask, visible):
    smooth = ndi.gaussian_filter(tile_rgb, (0.7, 0.7, 0))
    grad = np.zeros(mask.shape, np.float32)
    for ch in range(3):
        grad += np.hypot(ndi.sobel(smooth[..., ch], 0), ndi.sobel(smooth[..., ch], 1))
    strong = ndi.maximum_filter(grad, 3) > np.percentile(grad[visible], 85)
    edge = mask & ~ndi.binary_erosion(mask) & visible
    return float(strong[edge].mean()) if edge.any() else 0.0


def old_shape_mask(shapes, size):
    if not shapes:
        return None
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    for sh in shapes:
        if "p" in sh:
            d.polygon([((INSET + (1 - 2 * INSET) * u) * size, (INSET + (1 - 2 * INSET) * v) * size) for u, v in sh["p"]], fill=255)
    return np.asarray(im) > 127


def audit_tile(t, tile_rgb, mask_atlas, game_alpha, old_mask=None):
    lines = []
    h, w = mask_atlas.shape
    visible = np.zeros_like(mask_atlas)
    lo, hi = int(np.ceil(INSET * w)), int(np.floor((1 - INSET) * w))
    visible[lo:hi, lo:hi] = True
    ys, xs = np.nonzero(mask_atlas)
    lines.append("T%d bbox_atlas x=%d..%d y=%d..%d area=%d px" % (t, xs.min(), xs.max(), ys.min(), ys.max(), mask_atlas.sum()))
    gys, gxs = np.nonzero(game_alpha > 0.5)
    lines.append("   bbox_jogo  x=%d..%d y=%d..%d (de %d)" % (gxs.min(), gxs.max(), gys.min(), gys.max(), RES))
    labels, n = ndi.label(game_alpha > 0.04)
    sizes = ndi.sum(np.ones_like(game_alpha), labels, range(1, n + 1)) if n else []
    loose = int(sum(1 for s in sizes if s < 40))
    lines.append("   ilhas=%d  soltas(<40px)=%d" % (n, loose))
    # Aderencia: borda do recorte sobre a borda pintada (gradiente forte a <=1 px).
    hit = edge_alignment(tile_rgb, mask_atlas, visible)
    lines.append("   borda_na_arte=%.1f%% (gradiente no top 15%%, <=1 px)  (contorno antigo do SDF: %.1f%%)" % (hit * 100.0, edge_alignment(tile_rgb, old_mask, visible) * 100.0 if old_mask is not None else -1.0))
    # Franja: anel interno de 2 px com a luma do chao local (fundo que subiu junto).
    luma = tile_rgb @ LUMA
    ground_zone = ndi.binary_dilation(mask_atlas, disk(12)) & ~ndi.binary_dilation(mask_atlas, disk(3))
    weight = ndi.uniform_filter(ground_zone.astype(np.float32), 21)
    local_ground = ndi.uniform_filter(np.where(ground_zone, luma, 0.0), 21) / np.maximum(weight, 1e-3)
    inner_ring = mask_atlas & ~ndi.binary_erosion(mask_atlas, disk(2)) & visible & (weight > 0.02)
    fringe = float((np.abs(luma - local_ground)[inner_ring] < 3.0).mean()) if inner_ring.any() else 0.0
    lines.append("   anel_interno_com_luma_do_chao=%.1f%% (informativo: inclui contorno escuro)" % (fringe * 100.0))
    touches = []
    for name, edge in (("esquerda", game_alpha[:, 0]), ("direita", game_alpha[:, -1]), ("topo", game_alpha[0, :]), ("base", game_alpha[-1, :])):
        n = int((edge > 0.5).sum())
        if n:
            touches.append("%s(%d px)" % (name, n))
    lines.append("   toca_borda_da_celula: %s" % (", ".join(touches) if touches else "nao"))
    cuts = straight_cuts(game_alpha)
    edge_cuts = [c for c in cuts if c[1] <= 1 or c[1] >= RES - 2]
    inner_cuts = [c for c in cuts if c not in edge_cuts]
    lines.append("   cortes_retos internos=%d (14 linhas / 22 colunas seguidas)" % len(inner_cuts))
    # Lado de baixo dos troncos some na sombra pintada (sem borda forte): 70% e o piso.
    ok = loose == 0 and not inner_cuts and hit >= 0.7
    lines.append("   %s" % ("OK" if ok else "REVISAR"))
    return lines, ok


def preview_tile(t, tile_rgb, mask_atlas, game_alpha, game_shadow, scale=2):
    h, w = mask_atlas.shape
    base = Image.fromarray(tile_rgb.astype(np.uint8)).convert("RGBA").resize((w * scale, h * scale), Image.NEAREST)
    edge = mask_atlas & ~ndi.binary_erosion(mask_atlas)
    ov = np.zeros((h, w, 4), np.uint8)
    ov[edge] = (0, 255, 255, 255)
    base.alpha_composite(Image.fromarray(ov).resize((w * scale, h * scale), Image.NEAREST))
    d = ImageDraw.Draw(base)
    lo, hi = INSET * w * scale, (1 - INSET) * w * scale
    d.rectangle([lo, lo, hi, hi], outline=(255, 255, 0, 160))
    d.text((4, 4), "T%d recorte" % t, fill=(255, 255, 0))
    # Recorte isolado sobre cinza com a sombra, como no jogo (deslocada).
    g = RES
    cut = np.zeros((g, g, 4), np.float32)
    cut[..., :3] = 96
    cut[..., 3] = 255
    off = ndi.shift(game_shadow, (SHADOW_OFFSET_PX[1], SHADOW_OFFSET_PX[0]), order=1, mode="nearest")
    cut[..., :3] *= (1.0 - 0.55 * off * (1.0 - game_alpha))[..., None]
    coords = (INSET + (1.0 - 2.0 * INSET) * (np.arange(g) + 0.5) / g) * w - 0.5
    gy, gx = np.meshgrid(coords, coords, indexing="ij")
    rgb = np.stack([ndi.map_coordinates(tile_rgb[..., c], [gy, gx], order=1) for c in range(3)], -1)
    cut[..., :3] = cut[..., :3] * (1 - game_alpha[..., None]) + rgb * game_alpha[..., None]
    side = Image.fromarray(cut.astype(np.uint8), "RGBA").resize((g * scale, g * scale), Image.NEAREST)
    ImageDraw.Draw(side).text((4, 4), "T%d no jogo + sombra" % t, fill=(255, 255, 0))
    sheet = Image.new("RGBA", (w * scale + g * scale + 8, max(h, g) * scale), (20, 20, 20, 255))
    sheet.paste(base, (0, 0))
    sheet.paste(side, (w * scale + 8, 0))
    return sheet


def build(key, spec):
    atlas = np.asarray(Image.open(os.path.join(ATLAS_DIR, spec["atlas"])).convert("RGB")).astype(np.float32)
    tile_size = atlas.shape[1] / 4.0
    band = int(spec.get("band", 5))
    alpha_sheet = np.zeros((RES * 4, RES * 4), np.float32)
    shadow_sheet = np.zeros((RES * 4, RES * 4), np.float32)
    report = ["Recorte dos objetos de %s (atlas %s, %d px por ladrilho)" % (key, spec["atlas"], round(tile_size)), ""]
    previews = []
    all_ok = True
    old_shapes = json.load(open(os.path.join(ROOT, "tools", "map_collision_shapes.json"), encoding="utf-8")).get(key, {})
    for t_str, hint in sorted(spec["tiles"].items(), key=lambda kv: int(kv[0])):
        t = int(t_str)
        tx, ty = t % 4, t // 4
        x0, y0 = int(round(tx * tile_size)), int(round(ty * tile_size))
        n = int(np.floor(tile_size))
        tile_rgb = atlas[y0:y0 + n, x0:x0 + n]
        mask_atlas = segment(tile_rgb, hint, band)
        game_alpha = to_game_space(mask_atlas, n, hint.get("soft", []))
        # Sombra: o mesmo recorte, borrado uma vez aqui (nunca por quadro).
        game_shadow = np.clip(ndi.gaussian_filter((game_alpha > 0.5).astype(np.float32), SHADOW_SIGMA, mode="nearest") * 1.15, 0.0, 1.0)
        alpha_sheet[ty * RES:(ty + 1) * RES, tx * RES:(tx + 1) * RES] = game_alpha
        shadow_sheet[ty * RES:(ty + 1) * RES, tx * RES:(tx + 1) * RES] = game_shadow
        lines, ok = audit_tile(t, tile_rgb, mask_atlas, game_alpha, old_shape_mask(old_shapes.get(t_str, []), n))
        all_ok &= ok
        report += lines
        previews.append(preview_tile(t, tile_rgb, mask_atlas, game_alpha, game_shadow))
    la = np.stack([np.round(alpha_sheet * 255), np.round(shadow_sheet * 255)], -1).astype(np.uint8)
    out = os.path.join(OUT_DIR, key + "_props.png")
    Image.fromarray(la, "LA").save(out, optimize=True)
    os.makedirs(LOG_DIR, exist_ok=True)
    report += ["", "Resultado: %s" % ("APROVADO" if all_ok else "REVISAR")]
    with open(os.path.join(LOG_DIR, key + "_audit.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(report) + "\n")
    cols = 2
    pw, ph = previews[0].size
    sheet = Image.new("RGBA", (pw * cols, ph * ((len(previews) + cols - 1) // cols)), (12, 12, 12, 255))
    for i, p in enumerate(previews):
        sheet.paste(p, ((i % cols) * pw, (i // cols) * ph))
    sheet.save(os.path.join(LOG_DIR, key + "_preview.png"))
    print("\n".join(report))
    print("ok", key, "->", os.path.relpath(out, ROOT))


def main():
    data = json.load(open(HINTS, encoding="utf-8"))
    for key, spec in data.items():
        if key.startswith("_"):
            continue
        build(key, spec)


if __name__ == "__main__":
    main()
