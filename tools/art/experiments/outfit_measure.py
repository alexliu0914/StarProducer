#!/usr/bin/env python3
"""量測造型稿與核准立繪的頭部差異。ART-OPT-009，只供研究，不修改任何素材。

造型稿是設計參考，人物只有正式立繪的一半大，因此結果只能說明「差多少」，**不能證明對得準到 1 像素**。精度由 self_test 以已知的答案量出。
用法：python3 tools/art/experiments/outfit_measure.py 美術分支解出的目錄，結果在 build/art/outfit/measure.json
"""
from __future__ import annotations

import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import delivery_checks as checks  # noqa: E402
import overlays  # noqa: E402

ROOT = overlays.ROOT
WORK = ROOT / "build/art/outfit"
SHEET = "art/source/outfits/yuan-v1.png"
OUTFITS = ("default", "growth2", "growth3", "growth4", "growth5")
# 造型稿上的頭部中心、鞋底最低點與雙腳中點，以放大圖目視讀取，誤差約 2 個稿上像素。
HEADS = {"default": (243, 91), "growth2": (553, 91), "growth3": (873, 91), "growth4": (1209, 92), "growth5": (1528, 92)}
FEET = {"default": (224, 838), "growth2": (566, 837), "growth3": (919, 832), "growth4": (1204, 837), "growth5": (1527, 837)}
TOPS = {"default": 19, "growth2": 19, "growth3": 17, "growth4": 17, "growth5": 18}
BACKDROP = (74, 82, 104)
FEATURES = ("brow_l", "brow_r", "eye_l", "eye_r", "nose", "mouth")


def luma(pixels: np.ndarray) -> np.ndarray:
    return pixels[..., :3].astype(np.float64) @ (0.299, 0.587, 0.114)


def sample(plane: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """雙線性取樣。座標是像素中心。"""
    x, y = x.clip(0, plane.shape[1] - 1.001), y.clip(0, plane.shape[0] - 1.001)
    left, top = x.astype(int), y.astype(int)
    fx, fy = x - left, y - top
    return (plane[top, left] * (1 - fx) + plane[top, left + 1] * fx) * (1 - fy) + (plane[top + 1, left] * (1 - fx) + plane[top + 1, left + 1] * fx) * fy


def blurred(plane: np.ndarray, sigma: float) -> np.ndarray:
    radius = int(np.ceil(sigma * 3))
    kernel = np.exp(-(np.arange(-radius, radius + 1) ** 2) / (2 * sigma**2))
    kernel /= kernel.sum()
    for axis in (0, 1):
        plane = np.apply_along_axis(lambda line: np.convolve(np.pad(line, radius, "edge"), kernel, "valid"), axis, plane)
    return plane


def move(points: np.ndarray, values: np.ndarray, centre: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """立繪座標換成造型稿座標。values 為倍率、角度（度）與中心的落點。"""
    scale, angle, x, y = values
    turn = np.radians(angle)
    dx, dy = points[:, 0] - centre[0], points[:, 1] - centre[1]
    return x + scale * (np.cos(turn) * dx - np.sin(turn) * dy), y + scale * (np.sin(turn) * dx + np.cos(turn) * dy)


def fit(reference: np.ndarray, target: np.ndarray, points: np.ndarray, start: tuple, free: tuple[bool, ...] = (True,) * 4) -> tuple[np.ndarray, float]:
    """高斯－牛頓法，同時解出明暗的倍率與位移。回傳變換與相關係數。"""
    centre, values = points.mean(axis=0), np.array(start, dtype=float)
    wanted = reference[points[:, 1].astype(int), points[:, 0].astype(int)]
    steps = np.array([0.002, 0.1, 0.25, 0.25])
    for sigma in (3.0, 1.5, 0.0):
        plane = blurred(target, sigma) if sigma else target
        goal = blurred(reference, sigma / values[0]) if sigma else reference
        wanted = goal[points[:, 1].astype(int), points[:, 0].astype(int)]
        for _ in range(40):
            seen = sample(plane, *move(points, values, centre))
            columns = [np.ones_like(seen), wanted]
            chosen = [index for index in range(4) if free[index]]
            for index in chosen:
                later, earlier = values.copy(), values.copy()
                later[index] += steps[index]
                earlier[index] -= steps[index]
                columns.append(-(sample(plane, *move(points, later, centre)) - sample(plane, *move(points, earlier, centre))) / (2 * steps[index]))
            solved = np.linalg.lstsq(np.stack(columns, axis=1), seen, rcond=None)[0]
            change = solved[2:].clip(-8 * steps[chosen], 8 * steps[chosen])
            values[chosen] += change
            if (np.abs(change) < steps[chosen] * 0.002).all():
                break
    return values, float(np.corrcoef(sample(target, *move(points, values, centre)), wanted)[0, 1])


def grid(mask: np.ndarray) -> np.ndarray:
    rows, columns = np.nonzero(mask)
    return np.stack([columns, rows], axis=1).astype(float)


class Head:
    """核准立繪的頭部，原圖座標。"""

    def __init__(self) -> None:
        self.body = checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
        source = Image.open(self.body.reference).convert("RGBA")
        flat = Image.new("RGBA", source.size, (*BACKDROP, 255))
        flat.alpha_composite(source)
        self.rgb = np.asarray(flat.convert("RGB")).astype(np.float64)
        self.grey = luma(self.rgb)
        self.face = overlays.face_mask([list(point) for point in self.body.outline], self.grey.shape)
        dx, dy = self.body.offset
        boxes = [[left - dx, top - dy, right - dx, bottom - dy] for left, top, right, bottom in self.body.boxes]
        self.boxes = dict(zip(("brow_l", "brow_r", "eye_l", "eye_r", "mouth"), boxes)) | {"nose": [488, 128, 520, 168]}

    def region(self, name: str, grow: int = 3) -> np.ndarray:
        left, top, right, bottom = self.boxes[name]
        mask = np.zeros(self.grey.shape, bool)
        mask[top - grow:bottom + grow, left - grow:right + grow] = True
        return mask


def measure(head: Head, target: np.ndarray, centre: tuple[float, float], rgb: np.ndarray | None = None) -> dict:
    """整張臉的倍率、角度與位置，再量每個五官離這個位置多遠，單位換回立繪像素。"""
    points = grid(head.face)
    middle = points.mean(axis=0)
    values, correlation = max((fit(head.grey, target, points, (scale, angle, centre[0] + x, centre[1] + y)) for scale in (0.52, 0.56) for angle in (-3.0, 3.0) for x in (-3, 3) for y in (0, 8)), key=lambda item: item[1])
    result = {"scale": values[0], "angle": values[1], "x": values[2], "y": values[3], "correlation": correlation, "features": {}}
    for name in FEATURES:
        part = grid(head.region(name))
        x, y = move(part.mean(axis=0)[None], values, middle)
        found, score = fit(head.grey, target, part, (values[0], values[1], x[0], y[0]), (False, False, True, True))
        turn = np.radians(-values[1])
        dx, dy = (found[2] - x[0]) / values[0], (found[3] - y[0]) / values[0]
        result["features"][name] = {"dx": np.cos(turn) * dx - np.sin(turn) * dy, "dy": np.sin(turn) * dx + np.cos(turn) * dy, "correlation": score}
    if rgb is not None:
        result["skin"] = skin(head, rgb, values, middle)
    return rounded(result)


# 沒有髮絲與五官的皮膚，原圖座標。用來比較膚色與光的方向。
SKIN = {"forehead": (488, 104, 500, 112), "cheek_l": (462, 152, 474, 164), "cheek_r": (528, 140, 542, 154), "chin": (500, 200, 514, 208)}


def skin(head: Head, rgb: np.ndarray, values: np.ndarray, middle: np.ndarray) -> dict:
    result = {}
    for name, (left, top, right, bottom) in SKIN.items():
        mask = np.zeros(head.grey.shape, bool)
        mask[top:bottom, left:right] = True
        part = grid(mask)
        x, y = move(part, values, middle)
        result[name] = {"reference": [head.rgb[..., index][mask].mean() for index in range(3)], "found": [sample(rgb[..., index], x, y).mean() for index in range(3)]}
    return result


def rounded(value):
    if isinstance(value, dict):
        return {key: rounded(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [rounded(item) for item in value]
    return round(float(value), 3) if isinstance(value, (float, np.floating)) else value


def self_test(head: Head, cases: tuple = ((0.54, 0.0, 0.3, -0.4), (0.53, 1.5, -0.7, 0.2), (0.55, -2.0, 0.5, 0.6))) -> dict:
    """把核准的立繪縮成造型稿的大小，加上已知的平移與旋轉再量一次。誤差就是這個方法能分辨的極限。"""
    errors, feature_errors = [], []
    random = np.random.default_rng(9)
    for scale, angle, x, y in cases:
        size, centre = (240, 240), grid(head.face).mean(axis=0)
        turn = np.radians(-angle)
        # Pillow 的仿射變換由輸出座標求輸入座標。縮小時先模糊，避免鋸齒。
        soft = Image.fromarray(head.rgb.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.5 / scale))
        a, b = np.cos(turn) / scale, -np.sin(turn) / scale
        place = np.array([120 + x, 120 + y])
        small = soft.transform(size, Image.AFFINE, (a, b, centre[0] + 0.5 - a * (place[0] + 0.5) - b * (place[1] + 0.5), -b, a, centre[1] + 0.5 + b * (place[0] + 0.5) - a * (place[1] + 0.5)), Image.BICUBIC)
        noisy = np.asarray(small).astype(np.float64) + random.normal(0, 2, (*size, 3))
        found = measure(head, luma(noisy), (120, 120))
        errors.append([abs(found["scale"] / scale - 1) * 100, abs(found["angle"] - angle), np.hypot(found["x"] - place[0], found["y"] - place[1]) / scale])
        feature_errors += [np.hypot(item["dx"], item["dy"]) for item in found["features"].values()]
    return rounded({"scale_percent": max(row[0] for row in errors), "angle": max(row[1] for row in errors), "position_px": max(row[2] for row in errors), "feature_px": max(feature_errors)})


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    head = Head()
    sheet = np.asarray(Image.open(archive / SHEET).convert("RGB")).astype(np.float64)
    base = checks.measure_base(np.asarray(Image.open(head.body.reference).convert("RGBA")))
    points = grid(head.face).mean(axis=0)
    report = {"note": "造型稿是設計參考，不是正式立繪。單位除另外說明外，已換算為正式立繪的像素。", "self_test": self_test(head), "reference": rounded(base), "outfits": {}}
    for name in OUTFITS:
        row = measure(head, luma(sheet), HEADS[name], sheet)
        # 以頭的大小換算。頭與核准立繪一樣大時，整個人會是多高，頭離雙腳中點多遠。
        row["figure_height"] = round((FEET[name][1] - TOPS[name]) / row["scale"])
        row["head_x"], row["head_y"] = round((row["x"] - FEET[name][0]) / row["scale"], 1), round((row["y"] - FEET[name][1]) / row["scale"], 1)
        report["outfits"][name] = row
    report["reference"] |= {"head_x": round(points[0] - head.body.foot[0], 1), "head_y": round(points[1] - head.body.foot[1], 1)}
    WORK.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    (WORK / "measure.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("方法的極限", report["self_test"], "\n核准立繪", report["reference"])
    for name, row in report["outfits"].items():
        print(name, {key: value for key, value in row.items() if key not in ("features", "skin")})
        print("   五官", {key: (item["dx"], item["dy"], item["correlation"]) for key, item in row["features"].items()})
        print("   膚色", {key: (np.round(item["reference"]).astype(int).tolist(), np.round(item["found"]).astype(int).tolist()) for key, item in row["skin"].items()})
    return 0


if __name__ == "__main__":
    sys.exit(main())
