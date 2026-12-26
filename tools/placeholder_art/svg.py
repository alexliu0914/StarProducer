"""產生 SVG 的小工具。座標一律使用素材的原始像素。"""
import math
import random
from pathlib import Path


class Svg:
    def __init__(self, width: int, height: int):
        self.width, self.height = width, height
        self.defs: list[str] = []
        self.items: list[str] = []

    def linear(self, x1, y1, x2, y2, *stops) -> str:
        """stops 為 (位置, 顏色, 不透明度)。"""
        return self._gradient(f'linearGradient gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"', stops)

    def radial(self, cx, cy, r, *stops) -> str:
        return self._gradient(f'radialGradient gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r}"', stops)

    def _gradient(self, tag: str, stops) -> str:
        name = f"g{len(self.defs)}"
        body = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
        self.defs.append(f'<{tag} id="{name}">{body}</{tag.split()[0]}>')
        return f"url(#{name})"

    def add(self, text: str) -> None:
        self.items.append(text)

    def rect(self, x, y, w, h, fill, opacity=1.0, rx=0) -> None:
        self.add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}"'
                 f'{f" rx={chr(34)}{rx}{chr(34)}" if rx else ""} fill="{fill}"{self._opacity(opacity)}/>')

    def circle(self, x, y, r, fill, opacity=1.0) -> None:
        self.add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{fill}"{self._opacity(opacity)}/>')

    def ellipse(self, x, y, rx, ry, fill, opacity=1.0) -> None:
        self.add(f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{rx:.1f}" ry="{ry:.1f}" fill="{fill}"{self._opacity(opacity)}/>')

    def poly(self, points, fill, opacity=1.0) -> None:
        text = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
        self.add(f'<polygon points="{text}" fill="{fill}"{self._opacity(opacity)}/>')

    def path(self, d, fill="none", opacity=1.0, stroke=None, width=0) -> None:
        line = f' stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
        self.add(f'<path d="{d}" fill="{fill}"{line}{self._opacity(opacity)}/>')

    def glow(self, x, y, r, color, strength=0.6) -> None:
        self.circle(x, y, r, self.radial(x, y, r, (0, color, strength), (0.35, color, strength * 0.35), (1, color, 0)))

    def soft_ellipse(self, x, y, rx, ry, color, strength) -> None:
        """邊緣完全淡出的橢圓光暈。漸層依圖形外框縮放，因此不會出現硬邊。"""
        fill = self._gradient('radialGradient cx="0.5" cy="0.5" r="0.5"',
                              [(0, color, strength), (0.45, color, strength * 0.4), (1, color, 0)])
        self.ellipse(x, y, rx, ry, fill)

    @staticmethod
    def _opacity(value: float) -> str:
        return "" if value >= 1 else f' opacity="{value:.3f}"'

    def save(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.width}" height="{self.height}" '
            f'viewBox="0 0 {self.width} {self.height}"><defs>{"".join(self.defs)}</defs>\n'
            + "\n".join(self.items) + "\n</svg>\n", encoding="utf-8")


def skyline(svg: Svg, rng: random.Random, base: float, low: float, high: float, width: tuple, fill: str,
            light: str, density: float, light_opacity: float, start=-40, end=None) -> None:
    """一排樓房，含少量屋頂水塔與零星亮燈。"""
    x = start
    end = svg.width + 40 if end is None else end
    while x < end:
        w = rng.uniform(*width)
        h = rng.uniform(low, high)
        top = base - h
        svg.rect(x, top, w + 1, h + 4, fill)
        roof = rng.random()
        if roof < 0.25:
            svg.rect(x + w * 0.2, top - 34, w * 0.22, 36, fill)
        elif roof < 0.4:
            svg.rect(x + w * 0.6, top - 70, 7, 72, fill)
        elif roof < 0.55:
            svg.poly([(x + w * 0.1, top), (x + w * 0.1, top - 26), (x + w * 0.7, top - 26), (x + w * 0.7, top)], fill)
        cell_w, cell_h = 34, 46
        for row in range(int((h - 40) / cell_h)):
            for column in range(int((w - 24) / cell_w)):
                if rng.random() < density:
                    svg.rect(x + 16 + column * cell_w, top + 24 + row * cell_h, 15, 22, light, light_opacity * rng.uniform(0.45, 1))
        x += w + rng.choice([0, 0, 8, 26])


def wave(x0: float, x1: float, y: float, amplitude: float, length: float) -> str:
    parts = [f"M{x0:.0f},{y:.0f}"]
    x = x0
    sign = 1
    while x < x1:
        parts.append(f"q{length / 2:.0f},{sign * amplitude:.0f} {length:.0f},0")
        x += length
        sign = -sign
    return " ".join(parts)


def person(svg: Svg, x: float, ground: float, height: float, fill: str, opacity=1.0, lean=0.0, arm=False) -> None:
    """遠處人群用的背影剪影。"""
    head = height * 0.075
    shoulder = height * 0.13
    top = ground - height
    svg.circle(x + lean, top + head, head, fill, opacity)
    svg.path(f"M{x - shoulder + lean:.0f},{top + head * 3.6:.0f} q{shoulder:.0f},{-head * 2.1:.0f} {shoulder * 2:.0f},0 "
             f"l{shoulder * 0.12:.0f},{height * 0.34:.0f} L{x + shoulder * 0.72:.0f},{ground:.0f} "
             f"L{x - shoulder * 0.72:.0f},{ground:.0f} L{x - shoulder * 1.12 + lean:.0f},{top + head * 3.6 + height * 0.34:.0f} Z", fill, opacity)
    if arm:
        svg.path(f"M{x + shoulder * 0.8 + lean:.0f},{top + head * 4:.0f} L{x + shoulder * 1.7:.0f},{top - head * 0.6:.0f}",
                 opacity=opacity, stroke=fill, width=height * 0.05)
