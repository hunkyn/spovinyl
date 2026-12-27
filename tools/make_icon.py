#!/usr/bin/env python3
"""Draw the Spovinyl app icon (1024x1024 RGB PNG) with analytic anti-aliasing."""
import math
import struct
import zlib
from concurrent.futures import ProcessPoolExecutor

S = 1024
CX, CY = 452.0, 566.0
R = 362.0
LABEL_R = 132.0

# Tonearm geometry (same idea as the app): pivot at the top right, stylus on the grooves.
PX, PY = 792.0, 232.0
dx, dy = CX - PX, CY - PY
dist = math.hypot(dx, dy)
DX, DY = dx / dist, dy / dist
NX, NY = DY, -DX
ARM_END = dist - 196.0            # stylus tip distance from the pivot (196 px from center)
ARM_START = 0.0


def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else hi if x > hi else x


def smooth(e0, e1, x):
    t = clamp((x - e0) / (e1 - e0))
    return t * t * (3 - 2 * t)


def mix(c1, c2, a):
    return (c1[0] + (c2[0] - c1[0]) * a,
            c1[1] + (c2[1] - c1[1]) * a,
            c1[2] + (c2[2] - c1[2]) * a)


def cov_circle(dx_, dy_, r):
    return clamp(0.5 - (math.hypot(dx_, dy_) - r))


def cov_box(t, s, t0, t1, half_s, round_=0.0):
    """Rounded box in (t, s) coordinates."""
    ct, cs = (t0 + t1) * 0.5, 0.0
    ht, hs = (t1 - t0) * 0.5, half_s
    qt = abs(t - ct) - (ht - round_)
    qs = abs(s - cs) - (hs - round_)
    d = math.hypot(max(qt, 0.0), max(qs, 0.0)) + min(max(qt, qs), 0.0) - round_
    return clamp(0.5 - d)


def pixel(x, y):
    x += 0.5
    y += 0.5

    # --- Background: deep walnut with a warm glow from the top left.
    g = clamp((x + y) / (2.0 * S))
    col = mix((0.42, 0.27, 0.15), (0.10, 0.07, 0.055), g)
    glow = math.exp(-(((x - 210.0) ** 2 + (y - 140.0) ** 2) / (2.0 * 330.0 ** 2)))
    col = mix(col, (0.93, 0.55, 0.24), 0.34 * glow)
    # Subtle wood grain.
    grain = math.sin(y * 0.12 + 2.2 * math.sin(x * 0.006 + y * 0.003))
    col = tuple(clamp(c + 0.012 * grain) for c in col)

    rdx, rdy = x - CX, y - CY
    r = math.hypot(rdx, rdy)

    # --- Record shadow.
    sh = smooth(R + 46.0, R - 10.0, math.hypot(x - CX - 4.0, y - CY - 18.0))
    col = mix(col, (0.02, 0.015, 0.012), 0.55 * sh)

    # --- Record disc.
    a = cov_circle(rdx, rdy, R)
    if a > 0.0:
        # Base vinyl: dark, a little lighter toward the upper left.
        lit = clamp(0.5 - (rdx * 0.62 + rdy * 0.78) / (R * 2.2))
        base = mix((0.085, 0.085, 0.092), (0.035, 0.035, 0.040), lit)
        # Groove rings.
        if LABEL_R + 10.0 < r < R - 10.0:
            rings = 0.5 + 0.5 * math.sin(r * (2.0 * math.pi / 8.5))
            base = tuple(c + 0.028 * rings for c in base)
        # Soft diagonal sheen band.
        proj = rdx * 0.60 + rdy * 0.80
        sheen = math.exp(-((proj - 60.0) / 105.0) ** 2) + 0.6 * math.exp(-((proj + 190.0) / 85.0) ** 2)
        base = tuple(c + 0.055 * sheen for c in base)
        # Outer edge highlight.
        edge = smooth(R - 7.0, R - 2.0, r) * smooth(R + 0.5, R - 1.0, r)
        base = mix(base, (0.42, 0.42, 0.45), 0.5 * edge)
        col = mix(col, base, a)

    # --- Label.
    la = cov_circle(rdx, rdy, LABEL_R)
    if la > 0.0:
        lt = clamp((rdx + rdy) / (2.2 * LABEL_R) + 0.5)
        label = mix((0.97, 0.92, 0.82), (0.85, 0.77, 0.63), lt)
        # Thin groove just inside the label edge.
        if LABEL_R - 14.0 < r < LABEL_R:
            label = mix(label, (0.16, 0.11, 0.08), 0.25)
        # Amber arc on the top of the label.
        ang = math.degrees(math.atan2(rdy, rdx))  # -90 is up
        if 96.0 < r < 106.0 and -150.0 < ang < -30.0:
            arc_a = 0.95 * smooth(96.0, 98.0, r) * smooth(106.0, 104.0, r)
            arc_a *= smooth(-150.0, -146.0, ang) * smooth(-30.0, -34.0, ang)
            label = mix(label, (0.90, 0.51, 0.20), arc_a)
        col = mix(col, label, la)

    col = draw_label_text(col, x, y)

    # --- Spindle.
    sp = cov_circle(rdx, rdy, 15.0)
    if sp > 0.0:
        cap = mix((0.06, 0.06, 0.065), (0.22, 0.22, 0.24), clamp(0.5 - (rdx * 0.6 + rdy * 0.7) / 30.0))
        hl = 0.85 * math.exp(-(((x - CX + 4.5) ** 2 + (y - CY + 4.5) ** 2) / (2.0 * 3.2 ** 2)))
        cap = mix(cap, (1.0, 1.0, 1.0), clamp(hl))
        col = mix(col, cap, sp)

    # --- Tonearm.
    px_, py_ = x - PX, y - PY
    t = px_ * DX + py_ * DY
    s = px_ * NX + py_ * NY

    # Soft shadow under the arm.
    shadow_a = cov_box(t - 7.0, s - 9.0, -70.0, ARM_END + 8.0, 14.0, 6.0)
    col = mix(col, (0.0, 0.0, 0.0), 0.30 * shadow_a)

    # Counterweight.
    cw = cov_box(t, s, -86.0, -12.0, 25.0, 8.0)
    if cw > 0.0:
        cwc = mix((0.11, 0.11, 0.12), (0.40, 0.40, 0.42), clamp(0.5 + (s - 6.0) / 44.0))
        col = mix(col, cwc, cw)

    # Arm tube.
    tube = cov_box(t, s, ARM_START, ARM_END - 44.0, 8.5, 7.0)
    if tube > 0.0:
        lum = clamp(1.0 - abs(s + 2.0) / 11.0)
        tc = mix((0.52, 0.53, 0.56), (0.94, 0.95, 0.97), lum)
        col = mix(col, tc, tube)

    # Headshell.
    head = cov_box(t, s, ARM_END - 70.0, ARM_END - 8.0, 20.0, 7.0)
    if head > 0.0:
        hc = mix((0.20, 0.20, 0.22), (0.07, 0.07, 0.08), clamp(0.5 + s / 40.0))
        col = mix(col, hc, head)

    # Amber stripe on the headshell.
    stripe = cov_box(t, s, ARM_END - 64.0, ARM_END - 56.0, 15.0, 3.0)
    if stripe > 0.0:
        col = mix(col, (0.93, 0.55, 0.24), stripe)

    # Stylus.
    sty = cov_box(t, s, ARM_END - 8.0, ARM_END + 16.0, 3.6, 3.0)
    if sty > 0.0:
        col = mix(col, (0.86, 0.86, 0.88), sty)

    # Pivot base.
    pdx, pdy = x - PX, y - PY
    base = cov_circle(pdx, pdy, 64.0)
    if base > 0.0:
        bd = math.hypot(pdx - 20.0, pdy - 20.0)
        bc = mix((0.34, 0.34, 0.37), (0.07, 0.07, 0.08), clamp(bd / 78.0))
        ring = smooth(60.0, 62.0, math.hypot(pdx, pdy))
        bc = mix(bc, (0.52, 0.52, 0.55), 0.6 * ring)
        col = mix(col, bc, base)
    capa = cov_circle(pdx, pdy, 27.0)
    if capa > 0.0:
        cc = mix((0.13, 0.13, 0.14), (0.05, 0.05, 0.05), clamp(0.5 + (pdx + pdy) / 70.0))
        col = mix(col, cc, capa)
    cap_ring = smooth(26.0, 28.0, math.hypot(pdx, pdy)) * smooth(31.0, 28.0, math.hypot(pdx, pdy))
    col = mix(col, (0.58, 0.58, 0.60), 0.55 * cap_ring)

    return col


def draw_label_text(col, x, y):
    cx, cy = CX, CY
    # Rounded bars at the label center-bottom.
    for (half_w, yy, half_h) in ((46.0, 54.0, 5.5), (32.0, 74.0, 4.5)):
        t0, t1 = cx - half_w, cx + half_w
        cov = cov_box(x, y - (cy + yy), t0, t1, half_h, half_h - 0.5)
        col = mix(col, (0.16, 0.11, 0.08), 0.72 * cov)
    return col


def render_row(y):
    row = bytearray()
    for x in range(S):
        c = pixel(x, y)
        row += bytes((int(clamp(c[0]) * 255 + 0.5), int(clamp(c[1]) * 255 + 0.5), int(clamp(c[2]) * 255 + 0.5)))
    return bytes(row)


def main():
    with ProcessPoolExecutor() as pool:
        rows = list(pool.map(render_row, range(S), chunksize=16))
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    out = "Spovinyl/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    with open(out, "wb") as f:
        f.write(png)
    print("wrote", out, len(png), "bytes")


if __name__ == "__main__":
    main()
