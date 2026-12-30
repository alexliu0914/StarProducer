"""側臉表情覆蓋圖的原型：顏色延伸到人物輪廓，輪廓由立繪的 Alpha 決定。ART-OPT-005，正式工具沒有使用。

現行的遮罩在離輪廓 4 像素以內為 0，側臉遠側的五官因此蓋不滿。原型的著色器一次畫完立繪與覆蓋圖，輸出的
Alpha 一律是立繪的，所以覆蓋圖不需要避開輪廓。這裡只改遮罩與透明處的顏色，不改著色器、檢查項目與門檻。
"""
from __future__ import annotations

import numpy as np

import overlays

# 與 Godot 的 Image::fix_alpha_edges 相同：Alpha 低於 20 的像素，改用 4 像素內最近的顏色。
BORDER_ALPHA, BORDER_REACH = 20, 4
# 五官碰到人物輪廓時，上下多少列以內可以改變輪廓旁的像素。模擬的八種表情最多影響到 12 列。
SIDE_ROWS = 12
# 紋理最外圈完全不畫，羽化從這裡開始。立繪縮小到 1/7 時，貼圖邊緣的取樣會混入羽化帶，現行遮罩在矩形邊緣因此差 3～6 階。
# 合計 16 像素，臉部輪廓離紋理邊緣至少要這麼遠。
INSET = 6
REACH = INSET + overlays.FEATHER

# 臉部輪廓以內的膚色偏移，逐色版取中位數。與現行的羽化帶使用相同的門檻。
SKIN_DRIFT = overlays.LIMITS["ring_mean"]


def edge_masks(alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """只在紋理四邊羽化。與立繪的 Alpha 無關，因此相同尺寸的遮罩都一樣。"""
    height, width = alpha.shape
    weight = np.zeros(alpha.shape, np.uint8)
    weight[INSET:-INSET, INSET:-INSET] = overlays.feather_mask((width - 2 * INSET, height - 2 * INSET))
    return np.full(alpha.shape, 255, np.uint8), weight


def fix_border(pixels: np.ndarray) -> np.ndarray:
    """重現 Godot 匯入立繪時對透明邊緣的修補。

    縮小顯示時，透明像素的顏色會混進輪廓。覆蓋圖的 Alpha 是遮罩，Godot 沒辦法替它修補，因此要先算好。
    """
    clear = pixels[..., 3] < BORDER_ALPHA
    result, missing = pixels.copy(), clear.copy()
    height, width = clear.shape
    steps = [(dy, dx) for dy in range(-BORDER_REACH, BORDER_REACH + 1) for dx in range(-BORDER_REACH, BORDER_REACH + 1)]
    # 由近到遠。距離相同時，Godot 取先掃描到的，也就是由上而下、由左而右。
    for dy, dx in sorted(steps, key=lambda step: step[0] ** 2 + step[1] ** 2):
        rows, columns = np.nonzero(missing)
        y, x = rows + dy, columns + dx
        inside = (y >= 0) & (y < height) & (x >= 0) & (x < width)
        rows, columns, y, x = (values[inside] for values in (rows, columns, y, x))
        found = ~clear[y, x]
        result[rows[found], columns[found], :3] = pixels[y[found], x[found], :3]
        missing[rows[found], columns[found]] = False
    return result


def target(base: np.ndarray, full: np.ndarray, face: np.ndarray) -> np.ndarray:
    """應該看到的完整立繪：臉部輪廓以內換成表情，其餘與 Alpha 完全沿用立繪。"""
    result = base.copy()
    result[face, :3] = full[face, :3]
    return result


def build_patch(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray) -> np.ndarray:
    # 多取一圈再裁切，範圍邊緣的像素才找得到外側的顏色。
    left, top, width, height = area
    x, y = max(0, left - BORDER_REACH), max(0, top - BORDER_REACH)
    wide = np.s_[y:top + height + BORDER_REACH, x:left + width + BORDER_REACH]
    fixed = fix_border(target(base[wide], full[wide], face[wide]))[top - y:top - y + height, left - x:left - x + width]
    return np.dstack([fixed[..., :3], edge_masks(fixed[..., 3])[1]])


def current_weight(base: np.ndarray, area: list[int]) -> np.ndarray:
    """現行遮罩，放回整張畫布。"""
    weight = np.zeros(base.shape[:2], np.uint8)
    weight[overlays.region(area)] = overlays.patch_masks(base[overlays.region(area)][..., 3])[1]
    return weight


def side_zones(base: np.ndarray, area: list[int], face: np.ndarray, boxes) -> list[np.ndarray]:
    """現行遮罩蓋不滿的五官，各自可以改變的輪廓旁像素。boxes 是五官在畫布上的左、上、右、下。

    正面的臉沒有這種五官，結果是空的，檢查就與現行完全相同。
    """
    partial, zones = face & (current_weight(base, area) < 255), []
    for left, top, right, bottom in boxes:
        if partial[top:bottom, left:right].any():
            zone = np.zeros(face.shape, bool)
            zone[max(0, top - SIDE_ROWS):bottom + SIDE_ROWS] = True
            zones.append(zone & partial)
    return zones


def check_expression(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray, boxes=()) -> overlays.Check:
    """全部照現行遮罩檢查，只有一個例外：碰到輪廓的五官旁邊，明顯改變的像素。

    沒有用到例外時，結果包含現行檢查的每一項問題。因此現行會退件、這裡卻通過的圖，side_pixels 一定大於 0，
    human_review 一定為真。工具分不出那裡的改變是眨眼，還是去背的殘色。
    """
    check = overlays.check_expression(base, full, area, face, edge_masks)
    if base.shape != full.shape:
        return check
    zones = side_zones(base, area, face, boxes)
    excused = np.any(zones, axis=0) & overlays.changed_pixels(base, full) if zones else np.zeros(face.shape, bool)
    judged = full.copy()
    judged[excused, :3] = base[excused, :3]
    found = {item.code for item in check.problems}
    check.problems += [item for item in overlays.check_expression(base, judged, area, face).problems if item.code not in found]
    drift = full[..., :3].astype(int) - base[..., :3]
    beside = np.any(zones, axis=0) if zones else np.zeros(face.shape, bool)
    # 五官旁只要有任何改變就要由人看，包含不到「改變」定義的淡色暈。
    check.values["side_pixels"], check.values["human_review"] = int(excused.sum()), bool(drift[beside].any())
    # 現行遮罩完全不畫的像素，現行檢查不看 12 階以內的差異。新遮罩會畫出來，因此五官旁以外套用羽化帶的上限。
    exposed = np.abs(drift[face & (current_weight(base, area) == 0) & ~beside]).max(axis=-1, initial=0)
    for name, value in (("ring_mean", exposed.mean() if exposed.size else 0), ("ring_p99", np.percentile(exposed, 99) if exposed.size else 0)):
        check.values[f"exposed_{name}"] = round(float(value), 3)
        if value > overlays.LIMITS[name]:
            check.problems.append(overlays.Problem("outline-colour", f"輪廓旁不應改變的像素，色差 {value:.3g} 階，上限 {overlays.LIMITS[name]}"))
    # 羽化帶不再經過臉部，因此膚色要直接量。表情只動到少數像素，中位數不受影響。
    middle, _ = typical(drift[face & (base[..., 3] == 255)])
    check.values["skin_drift"] = middle
    # 例外的範圍另外看是不是整片一起變色。五官移動時改變的方向不一，膚色或色暈則幾乎一致。
    uniform = max((middle for middle, spread in map(typical, (drift[zone] for zone in zones)) if spread < middle / 2), default=0.0)
    check.values["side_drift"] = uniform
    if max(middle, uniform) > SKIN_DRIFT:
        check.problems.append(overlays.Problem("skin-colour", f"臉部的膚色偏移 {max(middle, uniform):.3g} 階，上限 {SKIN_DRIFT}"))
    return check


def typical(drift: np.ndarray) -> tuple[float, float]:
    """偏移最大的色版：中位數的大小，以及各像素離中位數多遠。"""
    if not len(drift):
        return 0.0, 0.0
    middle = np.median(drift, axis=0)
    channel = int(np.abs(middle).argmax())
    return float(abs(middle[channel])), float(np.median(np.abs(drift[:, channel] - middle[channel])))


def check_delivered(base: np.ndarray, patches: dict[str, np.ndarray], area: list[int], face: np.ndarray, boxes=()) -> tuple[list[overlays.Problem], list[str]]:
    """一組已產生的覆蓋圖是否正確。以圖中臉部輪廓以內的顏色重新產生一次，任何像素不同就是輪廓以外被改過。

    回傳問題，以及必須由人確認的表情。沒有問題不代表可以直接使用。
    """
    review = []
    problems = [] if not patches or overlays.NEUTRAL in patches else [overlays.Problem("neutral-missing", "有其他表情的覆蓋圖，但沒有 neutral")]
    crop = overlays.region(area)
    weight = edge_masks(base[crop][..., 3])[1]
    for name, patch in patches.items():
        if name not in overlays.EXPRESSIONS:
            problems.append(overlays.Problem("unknown-expression", f"{name} 不是定義的表情"))
        elif patch.shape != base[crop].shape:
            problems.append(overlays.Problem("size", f"{name} 必須是 {area[2]}×{area[3]} 的 RGBA"))
        elif (patch[..., 3] != weight).any():
            problems.append(overlays.Problem("mask", f"{name} 的遮罩不是固定的羽化遮罩"))
        else:
            full = base.copy()
            if name != overlays.NEUTRAL:
                # 透明處的顏色在產生時修補過，不是美術的改變，因此不抄回來比較。
                seen = face[crop] & (base[crop][..., 3] >= BORDER_ALPHA)
                full[crop][seen, :3] = patch[seen, :3]
            if (build_patch(base, full, area, face) != patch).any():
                problems.append(overlays.Problem("neutral-differs" if name == overlays.NEUTRAL else "outside-change", f"{name} 在臉部輪廓以外與基礎立繪不同"))
            check = check_expression(base, full, area, face, boxes)
            problems += [overlays.Problem(item.code, f"{name}：{item.message}") for item in check.problems]
            review += [name] if check.values["human_review"] else []
    return problems, review


def coverage(box: tuple[int, int, int, int], weight: np.ndarray, visible: np.ndarray) -> tuple[float, float]:
    """範圍內看得到的像素，完全蓋住與完全畫不到的比例。座標為畫布的左、上、右、下。"""
    left, top, right, bottom = box
    drawn = weight[top:bottom, left:right][visible[top:bottom, left:right]]
    return float((drawn == 255).mean()), float((drawn == 0).mean())
