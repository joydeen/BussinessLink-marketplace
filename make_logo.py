# Makes the BusinessLink logo files and app icons from brand-source.jpg (the poster).
# Run: py -3 make_logo.py
from PIL import Image

src = Image.open('brand-source.jpg').convert('RGB')

# The B + chain link mark at the top left of the poster.
m = src.crop((50, 14, 354, 298))
w, h = m.size
out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
px, op = m.load(), out.load()
for y in range(h):
    for x in range(w):
        r, g, b = px[x, y]
        if r > 230 and g > 230 and b > 230:
            continue                      # white paper
        if abs(g - b) < 42 and g > 105 and r < 120:
            continue                      # teal wave from the next poster band
        if y > h - 26 and x < 150:
            continue                      # bottom-left wave bits
        if y >= h - 9:
            continue                      # thin blue line under the poster band
        op[x, y] = (r, g, b, 255)
mark = out.crop(out.getbbox())
mw, mh = mark.size


def square(mark, canvas_side, fill_ratio, dest):
    """Put the mark in the centre of a white square. fill_ratio = how much of the square it takes."""
    target = int(canvas_side * fill_ratio)
    scale = min(target / mark.width, target / mark.height)
    m2 = mark.resize((max(1, int(mark.width * scale)), max(1, int(mark.height * scale))), Image.LANCZOS)
    canvas = Image.new('RGBA', (canvas_side, canvas_side), (255, 255, 255, 255))
    canvas.alpha_composite(m2, ((canvas_side - m2.width) // 2, (canvas_side - m2.height) // 2))
    canvas.convert('RGB').save(dest)


# Transparent logo mark for the hero and the header.
side = max(mw, mh)
sq = Image.new('RGBA', (side, side), (0, 0, 0, 0))
sq.alpha_composite(mark, ((side - mw) // 2, (side - mh) // 2))
sq.resize((512, 512), Image.LANCZOS).save('logo-mark.png')

# Regular app icons: white background, mark about 78% of the square.
square(mark, 512, 0.78, 'icon-512.png')
square(mark, 192, 0.78, 'icon-192.png')
square(mark, 180, 0.78, 'apple-touch-icon.png')

# Maskable icon: mark stays inside the safe circle (about 62% of the square).
square(mark, 512, 0.62, 'icon-maskable-512.png')

print('done', mark.size)
