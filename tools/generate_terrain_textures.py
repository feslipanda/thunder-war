"""Generate seamless terrain detail tiles. Requires numpy, scipy and Pillow."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[1] / "assets" / "terrain"
SIZE = 1024


def normalized(a):
    a = a - a.mean()
    return a / max(float(a.std()), 1e-8)


def noise(rng, sigma):
    return normalized(gaussian_filter(rng.standard_normal((SIZE, SIZE)), sigma, mode="wrap"))


def save(name, height):
    height = np.clip(height, -3.0, 3.0)
    pixels = np.round((height + 3.0) * (255.0 / 6.0)).astype(np.uint8)
    Image.fromarray(pixels).save(OUT / f"{name}_height.png", optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(8021)
    grass = noise(rng, 1.2) * 0.27 + noise(rng, 5.0) * 0.36 + noise(rng, 28.0) * 0.28
    blades = Image.new("L", (SIZE, SIZE), 128)
    draw = ImageDraw.Draw(blades)
    for _ in range(65000):
        x, y = rng.integers(0, SIZE, size=2)
        dx, dy = rng.integers(-4, 5, size=2)
        tone = int(rng.integers(65, 195))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                if -6 <= x + ox < SIZE + 6 and -6 <= y + oy < SIZE + 6:
                    draw.line((x + ox, y + oy, x + ox + dx, y + oy + dy), fill=tone, width=1)
    grass += normalized(np.asarray(blades, dtype=float)) * 0.34
    save("grass", grass)

    soil = noise(rng, 1.0) * 0.22 + noise(rng, 4.0) * 0.32 + noise(rng, 18.0) * 0.30
    for _ in range(11500):
        x, y = rng.integers(0, SIZE, size=2)
        rx, ry = rng.uniform(1.2, 5.8, size=2)
        radius = int(max(rx, ry) * 2) + 1
        d = np.arange(-radius, radius + 1)
        xx, yy = np.meshgrid(d, d)
        angle = rng.uniform(0, np.pi)
        u = (xx * np.cos(angle) + yy * np.sin(angle)) / rx
        v = (-xx * np.sin(angle) + yy * np.cos(angle)) / ry
        pebble = np.maximum(0, 1 - u * u - v * v) ** 0.65
        soil[np.ix_((y + d) % SIZE, (x + d) % SIZE)] += pebble * rng.uniform(0.6, 1.8)
    save("soil", soil)

    snow = noise(rng, 0.8) * 0.15 + noise(rng, 3.0) * 0.16
    snow += noise(rng, (2.0, 19.0)) * 0.45 + noise(rng, (6.0, 42.0)) * 0.31
    save("snow", snow)


if __name__ == "__main__":
    main()
