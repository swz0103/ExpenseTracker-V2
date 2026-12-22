"""Frame README screenshots as commit 14bb791 did: each screen in a dark
phone bezel with rounded corners and a soft shadow, side by side on a
diagonal coloured ground with rounded corners.

usage: frame_readme.py OUT WIDTH HEIGHT C1 C2 BEZEL SHOT...
C1, C2 (the ground, top left to bottom right) and BEZEL as r,g,b; each
SHOT a page of `flutter test tool/screenshots` (SHOTS_ONLY, SHOTS_OUT).

The README's images (docs/images), from apps/expense_tracker, with
R=build/screenshots and `light`/`dark` the shade of each page:
  hero.png      1800 772  217,226,226 230,233,229 30,37,41
                01 首頁, 60 記一筆, 13 報表 收支, 17 投資 持股, 25 預算管理
  daily.png     1400 984  232,222,213 242,237,230 30,37,41
                02 紀錄, 14 報表 分類, 16 報表 習慣
  accounts.png  1400 984  215,224,232 234,239,242 30,37,41
                06 帳戶, 07 信用卡, 20 代墊與借貸
  investing.png 1400 984  221,222,238 237,239,245 30,37,41
                17 投資 持股, 19 一檔持股, 18 投資 股息
  planning.png  1400 984  217,232,224 235,242,238 30,37,41
                25 預算管理, 28 定期交易, 29 定期交易 全部項目
  dark.png      1400 984  42,50,55 30,37,41 14,18,21 (the dark pages)
                01 首頁, 13 報表 收支, 19 一檔持股
Needs Pillow.
"""
import sys
from PIL import Image, ImageDraw, ImageFilter

out, W, H, c1, c2, bezel, *shots = sys.argv[1:]
W, H = int(W), int(H)
rgb = lambda s: tuple(int(v) for v in s.split(','))
c1, c2, bezel = rgb(c1), rgb(c2), rgb(bezel)

S = 2  # drawn at twice the size, then reduced, for smooth edges
w, h = W * S, H * S
ground = Image.new('RGBA', (w, h))
px = ground.load()
for y in range(h):
    for x in range(w):
        t = (x / w + y / h) / 2
        px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(c1, c2)) + (255,)

margin = 49 * S
rim = 8 * S
phone_h = h - 2 * margin
screen_h = phone_h - 2 * rim
screen_w = round(screen_h * 360 / 800)
phone_w = screen_w + 2 * rim
n = len(shots)
gap = (w - 2 * margin - n * phone_w) / max(n - 1, 1)
radius_screen = round(screen_w * 0.09)
radius_phone = radius_screen + rim

shadow = Image.new('RGBA', (w, h), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
for i in range(n):
    x = round(margin + i * (phone_w + gap))
    sd.rounded_rectangle(
        (x, margin + 6 * S, x + phone_w, margin + phone_h + 6 * S),
        radius_phone, fill=(0, 0, 0, 60))
shadow = shadow.filter(ImageFilter.GaussianBlur(10 * S))
ground.alpha_composite(shadow)

draw = ImageDraw.Draw(ground)
for i, path in enumerate(shots):
    x = round(margin + i * (phone_w + gap))
    draw.rounded_rectangle((x, margin, x + phone_w - 1, margin + phone_h - 1),
                           radius_phone, fill=bezel + (255,))
    shot = Image.open(path).convert('RGBA').resize((screen_w, screen_h),
                                                   Image.LANCZOS)
    mask = Image.new('L', (screen_w, screen_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, screen_w - 1, screen_h - 1),
                                           radius_screen, fill=255)
    ground.paste(shot, (x + rim, margin + rim), mask)

corners = Image.new('L', (w, h), 0)
ImageDraw.Draw(corners).rounded_rectangle((0, 0, w - 1, h - 1), 44 * S,
                                          fill=255)
ground.putalpha(corners)
ground.resize((W, H), Image.LANCZOS).save(out, optimize=True)
