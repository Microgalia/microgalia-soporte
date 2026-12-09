"""Genera todos los iconos y logos de Microgalia Soporte a partir del isotipo.

Uso (desde la raiz del repositorio):  python -I microgalia/generar_recursos.py
Requiere Pillow. Sobrescribe los recursos graficos de RustDesk en res/, flutter/...
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(ROOT, "microgalia", "fuente", "isotipo.png")
NAVY = (0x17, 0x16, 0x95)
CYAN = (0x00, 0xA6, 0xD6)
FONT_BOLD_ITALIC = r"C:\Windows\Fonts\arialbi.ttf"
FONT_REGULAR = r"C:\Windows\Fonts\segoeui.ttf"


def p(*parts):
    path = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    return path


def unwhite(img):
    """Convierte fondo blanco en transparencia conservando el antialias."""
    img = img.convert("RGBA")
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            alpha = max(255 - r, 255 - g, 255 - b)
            if alpha == 0:
                px[x, y] = (255, 255, 255, 0)
                continue
            f = alpha / 255.0
            rr = round((r - 255 * (1 - f)) / f)
            gg = round((g - 255 * (1 - f)) / f)
            bb = round((b - 255 * (1 - f)) / f)
            px[x, y] = (max(0, min(255, rr)), max(0, min(255, gg)), max(0, min(255, bb)), alpha * a // 255)
    return img.crop(img.getbbox())


def square(mark, size, scale=1.0, bg=None, radius=0, circle=False):
    """Centra el isotipo en un lienzo cuadrado. scale = fraccion del lado ocupada."""
    big = size * 4
    canvas = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    if bg is not None:
        d = ImageDraw.Draw(canvas)
        if circle:
            d.ellipse((0, 0, big - 1, big - 1), fill=bg)
        else:
            d.rounded_rectangle((0, 0, big - 1, big - 1), radius=radius * 4, fill=bg)
    box = int(big * scale)
    k = box / max(mark.width, mark.height)
    m = mark.resize((max(1, round(mark.width * k)), max(1, round(mark.height * k))), Image.LANCZOS)
    canvas.alpha_composite(m, ((big - m.width) // 2, (big - m.height) // 2))
    return canvas.resize((size, size), Image.LANCZOS)


def circle_icon(mark, size):
    """v6: isotipo dentro de un circulo blanco con borde azul marino (como Supremo).
    Se distingue en la barra de tareas clara y oscura."""
    big = size * 4
    c = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(c)
    w = max(4, big // 22)
    d.ellipse((w // 2, w // 2, big - 1 - w // 2, big - 1 - w // 2),
              fill=(255, 255, 255, 255), outline=(13, 43, 82, 255), width=w)
    m = square(mark, int(big * 0.64), 0.98)
    c.alpha_composite(m, ((big - m.width) // 2, (big - m.height) // 2))
    return c.resize((size, size), Image.LANCZOS)


def silhouette(mark, size, scale, color):
    """Version monocroma (para notificaciones Android y bandeja de macOS)."""
    s = square(mark, size, scale)
    alpha = s.getchannel("A")
    solid = Image.new("RGBA", s.size, color + (255,))
    solid.putalpha(alpha)
    return solid


def text_logo(mark, height, dark=False):
    """Logo horizontal: isotipo + MICROGALIA + 'Soporte remoto'. Relacion ~5:1."""
    h = height * 2
    m = mark.copy()
    m.thumbnail((h * 2, int(h * 0.92)), Image.LANCZOS)
    title = ImageFont.truetype(FONT_BOLD_ITALIC, int(h * 0.46))
    sub = ImageFont.truetype(FONT_REGULAR, int(h * 0.24))
    tmp = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    tw = tmp.textbbox((0, 0), "MICROGALIA", font=title)
    sw = tmp.textbbox((0, 0), "Soporte remoto", font=sub)
    gap = int(h * 0.12)
    width = m.width + gap + max(tw[2], sw[2]) + int(h * 0.05)
    img = Image.new("RGBA", (width, h), (0, 0, 0, 0))
    img.alpha_composite(m, (0, (h - m.height) // 2))
    d = ImageDraw.Draw(img)
    x = m.width + gap
    title_color = (255, 255, 255) if dark else NAVY
    d.text((x, int(h * 0.04) - tw[1] + int(h * 0.04)), "MICROGALIA", font=title, fill=title_color)
    d.text((x + int(h * 0.02), int(h * 0.62) - sw[1]), "Soporte remoto", font=sub, fill=CYAN)
    img = img.crop(img.getbbox())
    return img


def stacked_logo(mark, width, dark=False):
    """Logo vertical para la columna izquierda: isotipo centrado y debajo MICROGALIA."""
    w = width * 2
    m = mark.copy()
    m.thumbnail((int(w * 0.46), int(w * 0.46)), Image.LANCZOS)
    title = ImageFont.truetype(FONT_BOLD_ITALIC, int(w * 0.135))
    sub = ImageFont.truetype(FONT_REGULAR, int(w * 0.075))
    tmp = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    tb = tmp.textbbox((0, 0), "MICROGALIA", font=title)
    sb = tmp.textbbox((0, 0), "Soporte remoto", font=sub)
    gap = int(w * 0.05)
    th, sh = tb[3] - tb[1], sb[3] - sb[1]
    h = m.height + gap + th + int(w * 0.04) + sh + 4
    width_px = max(w, tb[2] - tb[0] + 8)
    img = Image.new("RGBA", (width_px, h), (0, 0, 0, 0))
    img.alpha_composite(m, ((width_px - m.width) // 2, 0))
    d = ImageDraw.Draw(img)
    y = m.height + gap
    d.text(((width_px - (tb[2] - tb[0])) // 2 - tb[0], y - tb[1]), "MICROGALIA", font=title,
           fill=(255, 255, 255) if dark else NAVY)
    y += th + int(w * 0.04)
    d.text(((width_px - (sb[2] - sb[0])) // 2 - sb[0], y - sb[1]), "Soporte remoto", font=sub, fill=CYAN)
    return img.crop(img.getbbox())


def recolor_dark(mark):
    """Isotipo para tema oscuro: el azul marino pasa a blanco."""
    out = mark.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a and b > 100 and g < 90:  # tonos azul marino
                px[x, y] = (255, 255, 255, a)
    return out


def main():
    if not os.path.exists(SRC):
        sys.exit("Falta " + SRC)
    mark = unwhite(Image.open(SRC))
    white = (255, 255, 255, 255)

    # --- Iconos de escritorio (transparente, isotipo a sangre) ---
    full = lambda s: circle_icon(mark, s)  # v6: circulo blanco
    full(1024).save(p("res", "mac-icon.png"))
    full(512).save(p("res", "icon.png"))
    full(32).save(p("res", "32x32.png"))
    full(64).save(p("res", "64x64.png"))
    full(128).save(p("res", "128x128.png"))
    full(256).save(p("res", "128x128@2x.png"))
    ico_sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    full(256).save(p("res", "icon.ico"), sizes=ico_sizes)
    full(256).save(p("flutter", "windows", "runner", "resources", "app_icon.ico"), sizes=ico_sizes)
    full(256).save(p("flutter", "assets", "icon.ico"), sizes=ico_sizes)  # accesos directos (cliente personalizado)
    full(64).save(p("res", "tray-icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64)])

    # macOS: icono con fondo blanco redondeado (estilo Big Sur) y bandeja monocroma
    mac = square(mark, 1024, 0.80, bg=white, radius=185)
    padded = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    padded.alpha_composite(mac.resize((824, 824), Image.LANCZOS), (100, 100))
    padded.save(p("flutter", "macos", "Runner", "AppIcon.icns"))
    for name, color in (("mac-tray-light-x2.png", (0, 0, 0)), ("mac-tray-dark-x2.png", (255, 255, 255))):
        silhouette(mark, 48, 0.9, color).convert("LA").save(p("res", name))

    # --- Flutter (interfaz) ---
    square(mark, 256, 0.96).save(p("flutter", "assets", "icon.png"))
    text_logo(mark, 120).save(p("flutter", "assets", "logo.png"))
    text_logo(recolor_dark(mark), 120, dark=True).save(p("flutter", "assets", "logo_dark.png"))
    stacked_logo(mark, 200).save(p("flutter", "assets", "logo_vertical.png"))
    stacked_logo(recolor_dark(mark), 200, dark=True).save(p("flutter", "assets", "logo_vertical_dark.png"))

    # --- Android ---
    dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for d, k in dens.items():
        base = os.path.join("flutter", "android", "app", "src", "main", "res", "mipmap-" + d)
        square(mark, int(48 * k), 0.70, bg=white, radius=int(10 * k)).save(p(base, "ic_launcher.png"))
        square(mark, int(48 * k), 0.62, bg=white, circle=True).save(p(base, "ic_launcher_round.png"))
        square(mark, int(108 * k), 0.50).save(p(base, "ic_launcher_foreground.png"))
        silhouette(mark, int(24 * k), 0.92, (255, 255, 255)).convert("LA").save(p(base, "ic_stat_logo.png"))

    # Vista previa para revision
    preview = Image.new("RGBA", (900, 330), (240, 240, 240, 255))
    preview.alpha_composite(Image.open(p("res", "128x128.png")), (20, 20))
    preview.alpha_composite(Image.open(p("res", "64x64.png")), (170, 52))
    preview.alpha_composite(Image.open(p("res", "32x32.png")), (255, 68))
    preview.alpha_composite(square(mark, 128, 0.62, bg=white, circle=True), (310, 20))
    preview.alpha_composite(padded.resize((128, 128)), (460, 20))
    preview.alpha_composite(silhouette(mark, 48, 0.9, (0, 0, 0)), (610, 60))
    lg = Image.open(p("flutter", "assets", "logo.png")); lg.thumbnail((400, 80))
    preview.alpha_composite(lg, (20, 170))
    darkbox = Image.new("RGBA", (440, 120), (40, 40, 48, 255))
    lgd = Image.open(p("flutter", "assets", "logo_dark.png")); lgd.thumbnail((400, 80))
    darkbox.alpha_composite(lgd, (20, 20))
    preview.alpha_composite(darkbox, (440, 160))
    preview.save(p("microgalia", "vista_previa_recursos.png"))
    print("Recursos generados.")


if __name__ == "__main__":
    main()
