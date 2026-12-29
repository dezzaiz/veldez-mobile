import math
import os
import subprocess
import wave
from concurrent.futures import ProcessPoolExecutor
import cairo
import numpy as np
from PIL import Image, ImageDraw, ImageFont

# ==========================================================
# Veldez Mobile — 120fps Mist Glass Intro Renderer
# Dependencies: pip install pycairo pillow numpy + ffmpeg
# ==========================================================
W, H = 1080, 1920
FPS = 120
DURATION = 3.8
TOTAL_FRAMES = int(FPS * DURATION)

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(BASE_DIR, "out")
os.makedirs(OUT_DIR, exist_ok=True)

VIDEO_OUT = os.path.join(OUT_DIR, "veldez_mobile_intro_120fps.mp4")
AUDIO_WAV = os.path.join(OUT_DIR, "veldez_intro_120fps_audio.wav")


def find_font(candidates):
    for p in candidates:
        if os.path.exists(p):
            return p
    return None


FONT_BOLD = find_font([
    "/usr/share/fonts/opentype/inter/InterDisplay-SemiBold.otf",
    "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/system/fonts/Roboto-Bold.ttf",
])
FONT_MED = find_font([
    "/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf",
    "/usr/share/fonts/opentype/inter/Inter-Medium.otf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/system/fonts/Roboto-Medium.ttf",
])


# ---------- Smooth Physics & Easing Curves ----------
def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def norm_t(t, t0, t1):
    if t1 <= t0:
        return 1.0 if t >= t1 else 0.0
    return clamp((t - t0) / (t1 - t0), 0.0, 1.0)


def ease_out_expo(x):
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    # Normalized so it reaches exactly 1.0 smoothly
    return (1.0 - 2.0 ** (-9.5 * x)) / (1.0 - 2.0 ** (-9.5))


def ease_out_quint(x):
    return 1.0 - (1.0 - x) ** 5


def ease_out_quart(x):
    return 1.0 - (1.0 - x) ** 4


def ease_out_cubic(x):
    return 1.0 - (1.0 - x) ** 3


def ease_in_out_quint(x):
    return 16 * x**5 if x < 0.5 else 1 - ((-2 * x + 2) ** 5) / 2


def ease_in_out_cubic(x):
    return 4 * x**3 if x < 0.5 else 1 - ((-2 * x + 2) ** 3) / 2


def ease_out_back_soft(x, s=0.85):
    t = x - 1.0
    return 1.0 + t * t * ((s + 1.0) * t + s)


def ease_in_quart(x):
    return x**4


# ---------- Minimalist Mist Glass Audio with Velvety Reverb ----------
def add_stereo_delay_reverb(left, right, sr):
    out_l = left.copy()
    out_r = right.copy()
    taps = [
        (int(0.067 * sr), 0.24, 0.12),
        (int(0.113 * sr), 0.14, 0.22),
        (int(0.181 * sr), 0.16, 0.10),
        (int(0.277 * sr), 0.09, 0.14),
    ]
    for delay, gl, gr in taps:
        if delay < len(left):
            out_l[delay:] += left[:-delay] * gl + right[:-delay] * (gr * 0.5)
            out_r[delay:] += right[:-delay] * gr + left[:-delay] * (gl * 0.5)
    return out_l, out_r


def generate_audio(path, duration=DURATION, sr=48000):
    n = int(sr * duration)
    t = np.linspace(0, duration, n, endpoint=False)
    left = np.zeros(n, dtype=np.float64)
    right = np.zeros(n, dtype=np.float64)

    # Warm Deep Sea Slate ambient sub-pad (F#2 + C#3 + F#3)
    env_pad = np.exp(-((t - 1.30) ** 2) / (2 * 0.95**2))
    fade_in = np.clip(t / 0.40, 0.0, 1.0)
    fade_out = np.clip((duration - t) / 0.70, 0.0, 1.0)
    pad = (
        0.085 * np.sin(2 * np.pi * 92.50 * t)
        + 0.055 * np.sin(2 * np.pi * 138.59 * t)
        + 0.025 * np.sin(2 * np.pi * 185.00 * t)
    ) * env_pad * fade_in * fade_out
    left += pad
    right += pad

    # Crystalline Mist Glass harmonic arpeggio
    notes = [
        (0.16, 554.37, 0.095, 1.35, -0.18),  # C#5
        (0.42, 739.99, 0.105, 1.50, 0.18),   # F#5
        (0.68, 830.61, 0.090, 1.65, -0.12),  # G#5
        (1.02, 1108.73, 0.115, 2.15, 0.10),  # C#6
        (1.05, 1661.22, 0.038, 1.60, -0.10), # G#6 airy shimmer
    ]
    for t0, f, amp, dec, pan in notes:
        dt = t - t0
        mask = dt >= 0
        if not np.any(mask):
            continue
        dtm = dt[mask]
        att = 1.0 - np.exp(-dtm / 0.018)
        env = att * np.exp(-dtm / dec)
        sig = (
            np.sin(2 * np.pi * f * dtm)
            + 0.18 * np.sin(2 * np.pi * (f * 2.0) * dtm) * np.exp(-dtm / (dec * 0.42))
            + 0.06 * np.sin(2 * np.pi * (f * 3.004) * dtm) * np.exp(-dtm / (dec * 0.24))
        ) * env * amp
        left[mask] += sig * (0.5 * (1.0 - pan) + 0.5)
        right[mask] += sig * (0.5 * (1.0 + pan) + 0.5)

    # Velvety glass-glide air whisper
    rng = np.random.default_rng(42)
    noise = rng.normal(0, 1, n)
    kernel = np.ones(65) / 65.0
    smooth_noise = np.convolve(noise, kernel, mode="same")
    whoosh_env = np.exp(-((t - 0.60) ** 2) / (2 * 0.20**2)) * 0.045
    left += smooth_noise * whoosh_env
    right += smooth_noise * whoosh_env

    left, right = add_stereo_delay_reverb(left, right, sr)

    master_fade = np.clip((duration - t) / 0.55, 0.0, 1.0)
    left = np.tanh(left * 1.1) * 0.82 * master_fade
    right = np.tanh(right * 1.1) * 0.82 * master_fade

    stereo = np.stack([left, right], axis=-1)
    pcm = np.int16(np.clip(stereo, -1.0, 1.0) * 32767)

    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


# ---------- Static Deep Sea Slate Canvas ----------
def make_base_bg():
    y = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]

    # Deep Sea Slate vertical gradient (#1D222C -> #14171E)
    top = np.array([29, 34, 44], dtype=np.float32)
    bot = np.array([19, 22, 29], dtype=np.float32)
    bg = top * (1.0 - y[:, :, None]) + bot * y[:, :, None]
    bg = np.broadcast_to(bg, (H, W, 3)).copy()

    # Soft studio vignette
    dx = (x - 0.5) * 1.12
    dy = (y - 0.44) * 0.96
    dist2 = dx * dx + dy * dy
    vig = np.clip(1.0 - 0.22 * dist2, 0.74, 1.0)[:, :, None]
    bg *= vig

    # Fine micro-dither to eliminate 8-bit H.264 banding
    rng = np.random.default_rng(123)
    dither = rng.uniform(-0.6, 0.6, size=(H, W, 3)).astype(np.float32)
    return np.clip(bg + dither, 0, 255).astype(np.uint8)


# Worker globals (initialized once per process)
_BASE_BG = None
_FONT_VELDEZ = None
_FONT_MOBILE = None


def init_worker():
    global _BASE_BG, _FONT_VELDEZ, _FONT_MOBILE
    _BASE_BG = make_base_bg()
    _FONT_VELDEZ = ImageFont.truetype(FONT_BOLD, 84) if FONT_BOLD else ImageFont.load_default()
    _FONT_MOBILE = ImageFont.truetype(FONT_MED, 34) if FONT_MED else ImageFont.load_default()


# ---------- PyCairo Geometry Helpers ----------
def rounded_poly(ctx, pts, radius):
    n = len(pts)
    for i in range(n):
        p_prev = pts[(i - 1) % n]
        p_curr = pts[i]
        p_next = pts[(i + 1) % n]

        v1x, v1y = p_prev[0] - p_curr[0], p_prev[1] - p_curr[1]
        v2x, v2y = p_next[0] - p_curr[0], p_next[1] - p_curr[1]
        l1 = math.hypot(v1x, v1y)
        l2 = math.hypot(v2x, v2y)
        r = min(radius, l1 * 0.4, l2 * 0.4)

        p1 = (p_curr[0] + v1x / l1 * r, p_curr[1] + v1y / l1 * r)
        p2 = (p_curr[0] + v2x / l2 * r, p_curr[1] + v2y / l2 * r)

        if i == 0:
            ctx.move_to(p1[0], p1[1])
        else:
            ctx.line_to(p1[0], p1[1])
        ctx.curve_to(p_curr[0], p_curr[1], p_curr[0], p_curr[1], p2[0], p2[1])
    ctx.close_path()


def draw_soft_shadow(ctx, pts, radius, alpha):
    # Multi-layer feathered shadow for flagship Liquid Glass depth
    layers = [
        (0, 10, 1.00, 0.16),
        (0, 18, 1.02, 0.12),
        (0, 28, 1.045, 0.08),
    ]
    for ox, oy, sc, a in layers:
        ctx.save()
        ctx.translate(ox, oy)
        ctx.scale(sc, sc)
        rounded_poly(ctx, pts, radius)
        ctx.set_source_rgba(0.015, 0.025, 0.05, a * alpha)
        ctx.fill()
        ctx.restore()


# ---------- Cairo Vector & Liquid Glass Pass ----------
def draw_cairo_layer(t):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    ctx = cairo.Context(surf)
    ctx.set_antialias(cairo.ANTIALIAS_BEST)

    # Smooth outro dissolve (3.15s - 3.78s)
    outro_p = ease_in_quart(norm_t(t, 3.15, 3.78))
    global_alpha = 1.0 - outro_p
    global_scale = 1.0 + 0.028 * outro_p

    # Silky logo lift to frame typography (0.98s - 1.88s)
    lift_p = ease_in_out_quint(norm_t(t, 0.98, 1.88))
    # Ultra-gentle living float during hold phase
    float_env = ease_out_cubic(norm_t(t, 1.4, 2.1)) * (1.0 - outro_p)
    float_y = -4.5 * math.sin((t - 1.4) * 1.9) * float_env

    cx = W * 0.5
    cy = H * 0.455 - 86.0 * lift_p + float_y

    # 1. Ambient Mist Glass Bloom
    bloom_in = ease_out_cubic(norm_t(t, 0.10, 1.35))
    bloom_breath = 1.0 + 0.045 * math.sin(t * 2.0)
    bloom_a = bloom_in * global_alpha

    if bloom_a > 0.004:
        pat = cairo.RadialGradient(cx, cy, 12, cx, cy, 480 * bloom_breath)
        pat.add_color_stop_rgba(0.0, 0.25, 0.29, 0.37, 0.32 * bloom_a)
        pat.add_color_stop_rgba(0.48, 0.18, 0.21, 0.29, 0.13 * bloom_a)
        pat.add_color_stop_rgba(1.0, 0.10, 0.12, 0.16, 0.0)
        ctx.set_source(pat)
        ctx.rectangle(0, 0, W, H)
        ctx.fill()

        # Subtle Dusk Purple whisper around upper diamond
        pat_p = cairo.RadialGradient(cx, cy - 92, 4, cx, cy - 92, 240 * bloom_breath)
        pat_p.add_color_stop_rgba(0.0, 0.745, 0.682, 0.871, 0.15 * bloom_a)
        pat_p.add_color_stop_rgba(0.55, 0.420, 0.341, 0.561, 0.045 * bloom_a)
        pat_p.add_color_stop_rgba(1.0, 0.420, 0.341, 0.561, 0.0)
        ctx.set_source(pat_p)
        ctx.rectangle(0, 0, W, H)
        ctx.fill()

    # 2. Whisper-thin Mist Glass aperture ring (0.04s - 1.15s)
    ring_p = ease_out_expo(norm_t(t, 0.04, 1.15))
    if 0.0 < ring_p < 1.0:
        ring_r = 38.0 + 310.0 * ring_p
        ring_a = (1.0 - ring_p) ** 1.8 * 0.20 * global_alpha
        ctx.save()
        ctx.arc(cx, cy - 50.0 * (1.0 - lift_p), ring_r, 0, 2 * math.pi)
        ctx.set_source_rgba(0.745, 0.682, 0.871, ring_a)
        ctx.set_line_width(1.5 * (1.0 - 0.55 * ring_p))
        ctx.stroke()
        ctx.restore()

    # Center transform for architectural V mark
    ctx.save()
    ctx.translate(cx, cy)
    ctx.scale(global_scale, global_scale)

    # Refined sleeker geometric V proportions
    left_arm_pts = [
        (-178, -158),
        (-92, -158),
        (44, 156),
        (-42, 156),
    ]
    right_arm_pts = [
        (92, -158),
        (178, -158),
        (42, 156),
        (-44, 156),
    ]

    # Silky exponential glide + subtle angle convergence
    p_left = ease_out_expo(norm_t(t, 0.20, 1.12))
    p_right = ease_out_expo(norm_t(t, 0.28, 1.20))

    l_dx = -76.0 * (1.0 - p_left)
    l_dy = -96.0 * (1.0 - p_left)
    l_rot = -0.055 * (1.0 - p_left)
    l_alpha = clamp(ease_out_cubic(norm_t(t, 0.20, 0.62))) * global_alpha

    r_dx = 76.0 * (1.0 - p_right)
    r_dy = -96.0 * (1.0 - p_right)
    r_rot = 0.055 * (1.0 - p_right)
    r_alpha = clamp(ease_out_cubic(norm_t(t, 0.28, 0.70))) * global_alpha

    # Dual Liquid Glass specular sheen sweeps
    sheen1 = norm_t(t, 0.90, 1.65)
    sheen2 = norm_t(t, 2.25, 3.05)

    def draw_sheen(alpha_mul):
        for sh, strength in [(sheen1, 0.44), (sheen2, 0.22)]:
            if 0.0 < sh < 1.0:
                sp = ease_in_out_cubic(sh)
                sx = -350.0 + 700.0 * sp
                pat_s = cairo.LinearGradient(sx - 105, -185, sx + 105, 185)
                pat_s.add_color_stop_rgba(0.0, 1.0, 1.0, 1.0, 0.0)
                pat_s.add_color_stop_rgba(0.5, 1.0, 1.0, 1.0, strength * alpha_mul)
                pat_s.add_color_stop_rgba(1.0, 1.0, 1.0, 1.0, 0.0)
                ctx.set_source(pat_s)
                ctx.fill_preserve()

    # ---- Soft Multi-layer Shadows ----
    if r_alpha > 0.01:
        ctx.save()
        ctx.translate(r_dx, r_dy)
        ctx.rotate(r_rot)
        draw_soft_shadow(ctx, right_arm_pts, 15, r_alpha)
        ctx.restore()

    if l_alpha > 0.01:
        ctx.save()
        ctx.translate(l_dx, l_dy)
        ctx.rotate(l_rot)
        draw_soft_shadow(ctx, left_arm_pts, 15, l_alpha)
        ctx.restore()

    # ---- RIGHT ARM (Translucent Frosted Slate Glass) ----
    if r_alpha > 0.01:
        ctx.save()
        ctx.translate(r_dx, r_dy)
        ctx.rotate(r_rot)
        rounded_poly(ctx, right_arm_pts, 15)
        pat_r = cairo.LinearGradient(145, -158, -22, 156)
        pat_r.add_color_stop_rgba(0.0, 0.69, 0.74, 0.82, 0.78 * r_alpha)
        pat_r.add_color_stop_rgba(0.52, 0.54, 0.59, 0.69, 0.66 * r_alpha)
        pat_r.add_color_stop_rgba(1.0, 0.65, 0.71, 0.80, 0.78 * r_alpha)
        ctx.set_source(pat_r)
        ctx.fill_preserve()

        draw_sheen(r_alpha)

        pat_re = cairo.LinearGradient(178, -158, -44, 156)
        pat_re.add_color_stop_rgba(0.0, 0.97, 0.98, 1.0, 0.66 * r_alpha)
        pat_re.add_color_stop_rgba(0.5, 0.82, 0.86, 0.94, 0.24 * r_alpha)
        pat_re.add_color_stop_rgba(1.0, 0.93, 0.96, 1.0, 0.50 * r_alpha)
        ctx.set_source(pat_re)
        ctx.set_line_width(2.2)
        ctx.stroke()
        ctx.restore()

    # ---- LEFT ARM (Luminous Frosted Mist Glass) ----
    if l_alpha > 0.01:
        ctx.save()
        ctx.translate(l_dx, l_dy)
        ctx.rotate(l_rot)
        rounded_poly(ctx, left_arm_pts, 15)
        pat_l = cairo.LinearGradient(-165, -158, 40, 156)
        pat_l.add_color_stop_rgba(0.0, 0.96, 0.975, 0.995, 0.95 * l_alpha)
        pat_l.add_color_stop_rgba(0.52, 0.86, 0.89, 0.94, 0.87 * l_alpha)
        pat_l.add_color_stop_rgba(1.0, 0.73, 0.78, 0.86, 0.83 * l_alpha)
        ctx.set_source(pat_l)
        ctx.fill_preserve()

        draw_sheen(l_alpha)

        pat_le = cairo.LinearGradient(-178, -158, 44, 156)
        pat_le.add_color_stop_rgba(0.0, 1.0, 1.0, 1.0, 0.90 * l_alpha)
        pat_le.add_color_stop_rgba(0.52, 0.89, 0.92, 0.97, 0.38 * l_alpha)
        pat_le.add_color_stop_rgba(1.0, 0.96, 0.98, 1.0, 0.68 * l_alpha)
        ctx.set_source(pat_le)
        ctx.set_line_width(2.4)
        ctx.stroke()
        ctx.restore()

    # ---- Overlapping Glass Refraction Prism ----
    overlap_a = min(l_alpha, r_alpha) * ease_out_cubic(norm_t(t, 0.52, 1.08))
    if overlap_a > 0.01:
        ctx.save()
        ctx.save()
        ctx.translate(l_dx, l_dy)
        ctx.rotate(l_rot)
        rounded_poly(ctx, left_arm_pts, 15)
        ctx.restore()
        ctx.clip()

        ctx.save()
        ctx.translate(r_dx, r_dy)
        ctx.rotate(r_rot)
        rounded_poly(ctx, right_arm_pts, 15)
        ctx.restore()
        ctx.clip()

        pat_ov = cairo.LinearGradient(0, 32, 0, 156)
        pat_ov.add_color_stop_rgba(0.0, 0.76, 0.80, 0.88, 0.34 * overlap_a)
        pat_ov.add_color_stop_rgba(1.0, 0.94, 0.96, 1.0, 0.44 * overlap_a)
        ctx.set_source(pat_ov)
        ctx.paint()

        # Subtle internal refraction edge
        ctx.move_to(0, 48)
        ctx.line_to(-44, 156)
        ctx.set_source_rgba(1.0, 1.0, 1.0, 0.58 * overlap_a)
        ctx.set_line_width(1.8)
        ctx.stroke()
        ctx.restore()

    # ---- Faceted Dusk Purple Diamond Node (0.08s - 0.78s) ----
    d_p = norm_t(t, 0.08, 0.78)
    if d_p > 0.001:
        d_scale = ease_out_back_soft(d_p, s=0.95)
        d_rot = -0.26 * (1.0 - ease_out_expo(d_p))
        pulse = 1.0 + 0.028 * math.sin(max(0.0, t - 1.3) * 2.6) * norm_t(t, 1.3, 1.8)
        d_scale *= pulse
        d_alpha = clamp(ease_out_cubic(norm_t(t, 0.08, 0.42))) * global_alpha

        ctx.save()
        ctx.translate(0, -110)
        ctx.rotate(d_rot)
        ctx.scale(d_scale, d_scale)

        R = 33.0
        diamond_pts = [(0, -R), (R, 0), (0, R), (-R, 0)]

        # Soft purple shadow
        ctx.save()
        ctx.translate(0, 8)
        rounded_poly(ctx, diamond_pts, 4.5)
        ctx.set_source_rgba(0.04, 0.03, 0.09, 0.32 * d_alpha)
        ctx.fill()
        ctx.restore()

        # Dusk Purple crystal body (#BEAEDE)
        rounded_poly(ctx, diamond_pts, 4.5)
        pat_d = cairo.LinearGradient(-R, -R, R, R)
        pat_d.add_color_stop_rgba(0.0, 0.90, 0.86, 0.98, 0.98 * d_alpha)
        pat_d.add_color_stop_rgba(0.5, 0.745, 0.682, 0.871, 0.95 * d_alpha)
        pat_d.add_color_stop_rgba(1.0, 0.53, 0.45, 0.70, 0.95 * d_alpha)
        ctx.set_source(pat_d)
        ctx.fill()

        # Facets
        ctx.move_to(0, -R)
        ctx.line_to(0, 0)
        ctx.line_to(-R, 0)
        ctx.close_path()
        ctx.set_source_rgba(1.0, 1.0, 1.0, 0.34 * d_alpha)
        ctx.fill()

        ctx.move_to(R, 0)
        ctx.line_to(0, R)
        ctx.line_to(0, 0)
        ctx.close_path()
        ctx.set_source_rgba(0.28, 0.20, 0.44, 0.24 * d_alpha)
        ctx.fill()

        # Inner table facet
        ri = R * 0.42
        ctx.move_to(0, -ri)
        ctx.line_to(ri, 0)
        ctx.line_to(0, ri)
        ctx.line_to(-ri, 0)
        ctx.close_path()
        ctx.set_source_rgba(0.96, 0.93, 1.0, 0.36 * d_alpha)
        ctx.fill()

        # Specular rim
        rounded_poly(ctx, diamond_pts, 4.5)
        ctx.set_source_rgba(1.0, 0.98, 1.0, 0.66 * d_alpha)
        ctx.set_line_width(1.5)
        ctx.stroke()
        ctx.restore()

    ctx.restore()  # end center logo transform

    # ---- Razor-thin Mist Glass Hairline Divider ----
    line_p = ease_out_expo(norm_t(t, 1.08, 1.78))
    if line_p > 0.005:
        line_w = 132.0 * line_p
        line_y = cy + 228.0
        line_a = line_p * 0.52 * global_alpha
        pat_hl = cairo.LinearGradient(cx - line_w, line_y, cx + line_w, line_y)
        pat_hl.add_color_stop_rgba(0.0, 0.745, 0.682, 0.871, 0.0)
        pat_hl.add_color_stop_rgba(0.5, 0.745, 0.682, 0.871, line_a)
        pat_hl.add_color_stop_rgba(1.0, 0.745, 0.682, 0.871, 0.0)
        ctx.move_to(cx - line_w, line_y)
        ctx.line_to(cx + line_w, line_y)
        ctx.set_source(pat_hl)
        ctx.set_line_width(1.5)
        ctx.stroke()

    buf = np.frombuffer(surf.get_data(), dtype=np.uint8).reshape((H, W, 4)).copy()
    rgba = np.empty((H, W, 4), dtype=np.uint8)
    rgba[:, :, 0] = buf[:, :, 2]
    rgba[:, :, 1] = buf[:, :, 1]
    rgba[:, :, 2] = buf[:, :, 0]
    rgba[:, :, 3] = buf[:, :, 3]
    return rgba, cy, global_alpha


# ---------- Typography Pass (VELDEZ + mobile) ----------
def draw_tracked_text(draw, text, font, cx, y, tracking, fill):
    widths = [draw.textlength(ch, font=font) for ch in text]
    total_w = sum(widths) + tracking * (len(text) - 1)
    x = cx - total_w / 2.0
    for ch, w in zip(text, widths):
        draw.text((x, y), ch, font=font, fill=fill)
        x += w + tracking


def render_text_layer(t, logo_cy, global_alpha):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cx = W * 0.5

    # 1. "VELDEZ" (1.06s - 1.88s)
    pv = ease_out_expo(norm_t(t, 1.06, 1.88))
    if pv > 0.004:
        alpha_v = int(255 * clamp(ease_out_cubic(norm_t(t, 1.06, 1.56))) * global_alpha)
        tracking_v = 34.0 - 12.0 * pv
        base_y_v = logo_cy + 260.0
        cur_y_v = base_y_v + 30.0 * (1.0 - pv)

        strip = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(strip)
        draw_tracked_text(
            d, "VELDEZ", _FONT_VELDEZ, cx, cur_y_v, tracking_v, (232, 235, 242, alpha_v)
        )
        clip_mask = Image.new("L", (W, H), 0)
        ImageDraw.Draw(clip_mask).rectangle(
            [0, int(base_y_v - 16), W, int(base_y_v + 98)], fill=255
        )
        layer.paste(strip, (0, 0), clip_mask)

    # 2. "mobile" (1.26s - 2.08s) — small, airy, clearly legible
    pm = ease_out_expo(norm_t(t, 1.26, 2.08))
    if pm > 0.004:
        alpha_m = int(
            255 * clamp(ease_out_cubic(norm_t(t, 1.26, 1.78))) * 0.90 * global_alpha
        )
        tracking_m = 22.0 - 6.0 * pm
        base_y_m = logo_cy + 364.0
        cur_y_m = base_y_m + 20.0 * (1.0 - pm)

        strip_m = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        dm = ImageDraw.Draw(strip_m)
        draw_tracked_text(
            dm, "mobile", _FONT_MOBILE, cx, cur_y_m, tracking_m, (186, 195, 212, alpha_m)
        )
        clip_mask_m = Image.new("L", (W, H), 0)
        ImageDraw.Draw(clip_mask_m).rectangle(
            [0, int(base_y_m - 12), W, int(base_y_m + 52)], fill=255
        )
        layer.paste(strip_m, (0, 0), clip_mask_m)

    return np.array(layer, dtype=np.uint8)


def render_single_frame(frame_idx):
    t = frame_idx / FPS
    cairo_rgba, logo_cy, global_alpha = draw_cairo_layer(t)
    text_rgba = render_text_layer(t, logo_cy, global_alpha)

    out = _BASE_BG.astype(np.float32)

    # Premultiplied-over Cairo composite
    ca = cairo_rgba[:, :, 3:4].astype(np.float32) / 255.0
    out = cairo_rgba[:, :, :3].astype(np.float32) + out * (1.0 - ca)

    # Straight-over PIL text composite
    ta = text_rgba[:, :, 3:4].astype(np.float32) / 255.0
    out = text_rgba[:, :, :3].astype(np.float32) * ta + out * (1.0 - ta)

    return np.clip(out, 0, 255).astype(np.uint8).tobytes()


def main():
    print("Generating minimalist Mist Glass audio...")
    generate_audio(AUDIO_WAV)

    workers = max(1, min(os.cpu_count() or 2, 8))
    print(f"Rendering {TOTAL_FRAMES} frames ({W}x{H} @ {FPS}fps) using {workers} workers...")

    ffmpeg_cmd = [
        "ffmpeg",
        "-y",
        "-f", "rawvideo",
        "-vcodec", "rawvideo",
        "-pix_fmt", "rgb24",
        "-s", f"{W}x{H}",
        "-r", str(FPS),
        "-i", "-",
        "-i", AUDIO_WAV,
        "-c:v", "libx264",
        "-profile:v", "high",
        "-level:v", "5.1",
        "-preset", "medium",
        "-crf", "15",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac",
        "-b:a", "192k",
        "-movflags", "+faststart",
        "-shortest",
        VIDEO_OUT,
    ]
    proc = subprocess.Popen(ffmpeg_cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)

    with ProcessPoolExecutor(max_workers=workers, initializer=init_worker) as ex:
        for frame_bytes in ex.map(render_single_frame, range(TOTAL_FRAMES), chunksize=4):
            proc.stdin.write(frame_bytes)

    proc.stdin.close()
    err = proc.stderr.read().decode("utf-8", errors="ignore")
    ret = proc.wait()
    if ret != 0:
        raise RuntimeError(f"FFmpeg failed (code {ret}):\n{err}")

    size_kb = os.path.getsize(VIDEO_OUT) / 1024.0
    print(f"Done! Rendered {VIDEO_OUT} ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
