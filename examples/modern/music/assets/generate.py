"""Rebuild the Music example's original album art and short WAV recordings.

Run this script with Python and Pillow. The demo executable reads the bundled
outputs directly and does not need Python.
"""

from array import array
import math
from pathlib import Path
import random
import sys
import wave

from PIL import Image, ImageDraw, ImageFilter, ImageOps


ASSETS = Path(__file__).resolve().parent
SIZE = (720, 440)
SAMPLE_RATE = 12000

ALBUMS = (
    {
        'name': 'after-rain',
        'sky': ((25, 30, 61), (204, 124, 146)),
        'water': ((102, 82, 120), (14, 25, 50)),
        'ridges': ((114, 86, 120), (77, 67, 105), (44, 47, 78), (25, 36, 59)),
        'sun': (239, 172, 170),
        'disc': (433, 151, 69),
        'shore': 245,
        'tracks': (
            ('soft-signal', 18, (48, 55, 58, 62)),
            ('blue-window', 16, (51, 58, 62, 65)),
            ('rain-garden', 21, (46, 53, 57, 60)),
        ),
    },
    {
        'name': 'tideglass',
        'sky': ((16, 54, 63), (154, 199, 163)),
        'water': ((58, 124, 112), (10, 45, 55)),
        'ridges': ((98, 150, 123), (58, 110, 99), (34, 79, 80), (17, 62, 70)),
        'sun': (222, 232, 175),
        'disc': (315, 139, 42),
        'shore': 220,
        'tracks': (
            ('soundings', 20, (43, 50, 55, 59)),
            ('tide-table', 17, (45, 52, 57, 60)),
            ('green-hour', 19, (40, 47, 52, 55)),
        ),
    },
    {
        'name': 'last-light',
        'sky': ((64, 43, 58), (213, 127, 86)),
        'water': ((156, 89, 68), (53, 34, 51)),
        'ridges': ((160, 96, 76), (129, 70, 66), (93, 52, 61), (64, 43, 54)),
        'sun': (251, 196, 114),
        'disc': (371, 156, 86),
        'shore': 244,
        'tracks': (
            ('westbound', 17, (41, 48, 52, 57)),
            ('amber-plain', 19, (46, 53, 56, 60)),
            ('night-mile', 15, (43, 50, 53, 58)),
        ),
    },
)


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def make_cover(album, seed):
    rng = random.Random(seed)
    width, height = SIZE
    horizon = album['shore']
    gradient = Image.new('RGB', SIZE)
    draw = ImageDraw.Draw(gradient)
    for y in range(height):
        if y < horizon:
            color = mix(*album['sky'], (y / horizon) ** 1.33)
        else:
            color = mix(*album['water'], (y - horizon) / (height - horizon))
        draw.line((0, y, width, y), fill=color)

    sun_x, sun_y, radius = album['disc']
    glow = Image.new('RGBA', SIZE)
    glow_draw = ImageDraw.Draw(glow)
    glow_draw.ellipse((sun_x - radius, sun_y - radius,
                       sun_x + radius, sun_y + radius), fill=(*album['sun'], 114))
    gradient = Image.alpha_composite(gradient.convert('RGBA'),
                                     glow.filter(ImageFilter.GaussianBlur(36)))

    draw = ImageDraw.Draw(gradient)
    draw.ellipse((sun_x - radius, sun_y - radius, sun_x + radius, sun_y + radius),
                 fill=album['sun'])
    for y in range(sun_y + radius // 4, sun_y + radius, 5):
        chord = int(math.sqrt(radius ** 2 - (y - sun_y) ** 2))
        draw.line((sun_x - chord, y, sun_x + chord, y),
                  fill=mix(album['sun'], album['sky'][1], 0.42))

    # Far ridges break open around the reflected light.
    for layer, color in enumerate(album['ridges']):
        left = []
        right = []
        for x in range(0, width + 6, 6):
            dip = abs(x - sun_x) / width
            roughness = (0.6 + layer / 8) * (
                18 * math.sin(x / (53 - layer * 5) + seed + layer)
                + 8 * math.sin(x / 13 + layer)
                + 4 * math.cos(x / 5 + seed))
            edge = horizon - round(dip ** 1.35 * (150 + 12 * layer) + roughness)
            edge += 12 * layer
            if x < sun_x - 36 - layer * 12:
                left.append((x, min(edge, horizon + layer * 7)))
            if x > sun_x + 55 + layer * 10:
                right.append((x, min(edge, horizon + layer * 7)))
        for profile in (left, right):
            shore = horizon + layer * 7 + 5
            draw.polygon(profile + [(profile[-1][0], shore), (profile[0][0], shore)],
                         fill=color)

    for ripple in range(370):
        y = rng.randrange(horizon + 4, height - 3)
        depth = (y - horizon) / (height - horizon)
        x = int(rng.gauss(sun_x, 34 + depth * 73))
        length = rng.randrange(3, 11) + int(95 * depth * rng.random())
        tint = mix(album['water'][0], album['sun'], rng.uniform(0.10, 0.71) * (1 - depth / 2))
        draw.line((x - length // 2, y, x + length // 2, y), fill=tint)
        if ripple % 4 == 0:
            offset = rng.randrange(width)
            draw.line((offset, y, offset + rng.randrange(8, 68), y),
                      fill=mix(*album['water'], min(depth + 0.12, 1)))

    base = gradient.convert('RGB')
    pixels = []
    for index, color in enumerate(base.getdata()):
        x, y = index % width, index // width
        shade = int(rng.gauss(0, 2.7)) - int(14 * ((x - width / 2) / width) ** 2)
        shade -= int(14 * ((y - height / 2) / height) ** 2)
        pixels.append(tuple(max(0, min(255, component + shade)) for component in color))
    base.putdata(pixels)
    base.save(ASSETS / (album['name'] + '.jpg'), quality=92, optimize=True)
    ImageOps.fit(base, (112, 112), Image.Resampling.LANCZOS).save(
        ASSETS / (album['name'] + '-thumb.jpg'), quality=91, optimize=True)


def make_recording(name, duration, notes, take):
    voices = tuple(440 * 2 ** ((note - 69) / 12) for note in notes)
    samples = array('h')
    for frame in range(duration * SAMPLE_RATE):
        t = frame / SAMPLE_RATE
        fade = min(1, t / 1.3, (duration - t) / 2.0)
        drift = 0.06 * math.sin(t * 0.51 + take)
        pad = sum(
            math.sin(math.tau * f * t + drift * (index + 1))
            * (0.56 + 0.26 * math.sin(t * (0.29 + index * 0.12) - index))
            for index, f in enumerate(voices)
        )
        beat = t / (1.35 + take * 0.047)
        attack = beat % 1
        bell_f = voices[(int(beat) + take) % len(voices)] * 4
        bell = math.sin(math.tau * bell_f * t) * math.sin(math.pi * attack) ** 3
        samples.append(round(fade * (pad * 410 + bell * 460)))
    if sys.byteorder != 'little':
        samples.byteswap()
    with wave.open(str(ASSETS / (name + '.wav')), 'wb') as audio:
        audio.setparams((1, 2, SAMPLE_RATE, 0, 'NONE', 'not compressed'))
        audio.writeframes(samples.tobytes())


if __name__ == '__main__':
    for index, record in enumerate(ALBUMS):
        make_cover(record, index + 512)
        for track, (name, seconds, chord) in enumerate(record['tracks']):
            make_recording(name, seconds, chord, 3 * index + track)
