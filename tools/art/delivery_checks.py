"""整批美術交付的檢查：檔案、基礎立繪、表情、重複素材、缺圖與重組。需要 Pillow 與 numpy。

只讀取交付檔案。規格見 docs/CHARACTER_DELIVERY.md。表情的對齊由 experiments/align_expression.py 負責，覆蓋圖的檢查由 overlays.py 負責，
這裡只串接兩者，不另外定義門檻。圖片不通過時應退回重畫，不可為了通過而調整數值。
"""
from __future__ import annotations

import base64
import functools
import hashlib
import io
import json
import os
import pathlib
import re
import struct
import sys
import zlib
from dataclasses import asdict, dataclass, field

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, UnidentifiedImageError

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "experiments"))
import align_expression  # noqa: E402
import overlays  # noqa: E402
from build_official_art import ALPHA_CEILING, ALPHA_FLOOR, CANVAS, FOOT  # noqa: E402
from overlays import EXPRESSIONS, NEUTRAL, ROOT  # noqa: E402

ROSTER = ROOT / "tools/art/delivery_roster.json"
CHECKSUMS = [ROOT / "art_sources/p13b/SHA256SUMS", ROOT / "tools/art/source_archive.sha256"]
# 美術分支中 1024×1536 RGBA 底稿的縮圖，由 index_archive.py 產生。
ARCHIVED_PICTURES = ROOT / "tools/art/archive_pictures.json"
REFERENCE = "reference"
SIZE = (1024, 1536)
# 基礎立繪的定位，單位為原圖像素，見交付規格的「人物定位」。
HEAD_TOP, FOOT_BOTTOM, FOOT_CENTER = (6, 25), (1525, 1531), (440, 580)
# 人物高度，鞋底 y 減頭頂 y，目標 1510。全部藝人相同，沒有例外。遊戲中的身高差異另外處理。
HEIGHT = (1500, 1525)
MARGIN, SIDE = 4, 560
NOISE_SHARE = 0.02
# 離人物超過這個距離仍有內容，就是背景殘留或另一個物件。
REACH = 20
# 兩種表情之間，臉部改變的像素低於這個比例時視為同一張圖。與 align_expression 判斷「表情沒有改變」相同。
SAME_FACE = align_expression.UNCHANGED
# 覆蓋圖疊回立繪，與正確的完整表情在原尺寸與各層 mipmap 看得到的最大差。與 overlay_acceptance.py 的無損門檻相同。
RECOMPOSITION, LEVELS = 2, (2, 4, 8)
# 每一張正式交付圖都要由人逐項確認，包含自動檢查符合的圖。工具不認得五官，少了一條眉毛也可能判定為符合。左右以畫面為準。
FEATURE_CHECKS = {"brow-left": "畫面左眉完整", "brow-right": "畫面右眉完整", "eye-left": "畫面左眼完整", "eye-right": "畫面右眼完整", "mouth": "嘴巴完整"}
# 五官碰到人物輪廓的立繪，每一張表情都要由人逐項確認。工具分不出輪廓旁的改變是眨眼，還是色暈。
SIDE_CHECKS = {"halo": "遠側輪廓沒有色暈", "ghost": "沒有殘留原本的五官", "white-edge": "沒有白邊", "black-edge": "沒有黑邊", "truncation": "五官沒有被輪廓截斷"}
# 縮圖每格 8×8 像素，以最大的色階差比對。重新存檔的同一張圖：預乘透明度最多差 1，
# 有損壓縮（WebP 品質 85）在全部 7 張底稿最多差 7.2。
# 全規模演練中，同一套服裝的不同表情最少差 12.9。格子放大到 16×16 時兩者會重疊，不能使用。
THUMBNAIL = 8
SAME_PICTURE = 2
SIMILAR_PICTURE = 9

LOCKED = "locked-"
# 審核依據的規則。改變遮罩、對齊的合成方式、檢查或必須逐項確認的五官時，依舊規則核准的審核自動失效。
RULES = [list(FEATURE_CHECKS), overlays.RULES, overlays.FEATHER, overlays.INSET, overlays.SIDE_ROWS, overlays.LIMITS, align_expression.BLEND, align_expression.SPREAD, align_expression.CHANGED, align_expression.LIMITS]


def fingerprint(*basis) -> str:
    """審核依據的指紋。依舊規則核准的審核，指紋不同，因此要重新確認。"""
    return hashlib.sha256(json.dumps([RULES, *basis]).encode()).hexdigest()


PASS, REVIEW, REJECT, WAITING = "pass", "review", "reject", "waiting"


class InvalidBatch(ValueError):
    """批次目錄、名冊或設定不能使用，無法開始檢查。"""


@dataclass(frozen=True)
class Note:
    level: str  # reject、review 或 info
    code: str
    message: str


@dataclass
class Item:
    """一張交付圖的結果。decision 只代表量測，是否採用另由人工審核決定。"""

    path: str
    body: str  # 角色/服裝
    name: str  # reference 或表情 ID
    sha256: str = ""
    decision: str = PASS
    notes: list[Note] = field(default_factory=list)
    values: dict = field(default_factory=dict)
    # 人工審核時看到的依據：登記的立繪、定位、覆蓋範圍與臉部輪廓。任何一項改變，審核就失效。
    context: str = ""
    # 人工審核時必須逐項確認的項目，鍵為 FEATURE_CHECKS、SIDE_CHECKS 的名稱或 locked-編號，值為說明。空的代表這張圖還沒有檢查過。
    confirm: dict[str, str] = field(default_factory=dict)
    # 縮圖，只用來找出相同的畫面，不寫進報告。
    picture: str = ""

    def add(self, level: str, code: str, message: str) -> None:
        self.notes.append(Note(level, code, message))
        # 無法檢查排在需人工確認之後：還沒有檢查過的圖，不會因為另有一項要人確認就能核准。
        order = [PASS, REVIEW, WAITING, REJECT]
        if level in order and order.index(level) > order.index(self.decision):
            self.decision = level

    def report(self) -> dict:
        return {key: value for key, value in asdict(self).items() if key != "picture"}


def load_roster(path: pathlib.Path = ROSTER) -> dict:
    try:
        roster = json.loads(path.read_text(encoding="utf-8"))
        ids = [[record["id"] for record in roster[name]] for name in ("characters", "outfits")]
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError, TypeError) as error:
        raise InvalidBatch(f"無法讀取名冊：{error}") from error
    if any(not names or len(names) != len(set(names)) for names in ids) or set(roster) != {"schema", "characters", "outfits"} or roster["schema"] != 1:
        raise InvalidBatch("名冊的版本不符，或 ID 空白、重複")
    return roster


def body_id(body: str) -> str:
    """角色/服裝 換成美術清單的 ID。"""
    return "char_{}_{}_body".format(*body.split("/"))


def known_drafts() -> dict[str, str]:
    """核准原圖與底稿的校驗碼。交付圖與它們相同，代表誤用了設計稿或重複交付。"""
    known = {}
    for path in CHECKSUMS:
        for line in filter(str.strip, path.read_text(encoding="utf-8").splitlines()):
            digest, _, name = line.partition("  ")
            known[digest] = name
    return known


def is_formal_source(item: Item, archived: str) -> bool:
    """美術分支同時存放設計稿與正式交付的圖，因此清單中的檔案不一定是設計稿。

    只有兩種算正式交付：同一位藝人的單人普通立繪，以及依規格的目錄存放、位置與名稱完全相同的圖。
    其餘一律視為設計稿或退件，例如表情對照圖與已退件的試產。
    """
    character, outfit = item.body.split("/")
    neutral = re.fullmatch(rf"art/source/characters/{re.escape(character)}-neutral-v\d+\.png", archived)
    return bool(neutral and outfit == "default" and item.name == REFERENCE) or archived.endswith(f"/{item.path}")


def is_own_base(item: Item, archived: str) -> bool:
    """這張表情所依據的，同一位藝人的初始造型立繪。"""
    character, outfit = item.body.split("/")
    neutral = rf"art/source/characters/{re.escape(character)}-neutral-v\d+\.png|art_sources/\w+/characters/{re.escape(character)}/reference\.png"
    return outfit == "default" and item.name != REFERENCE and bool(re.fullmatch(neutral, archived))


# ---- 檔案 ----

def collect(batch: pathlib.Path, roster: dict) -> tuple[list[Item], list[Note]]:
    """列出批次內的圖片，並核對位置、名稱與校驗碼。回傳每張圖與整批的問題。"""
    if not batch.is_dir():
        raise InvalidBatch(f"批次目錄不存在：{batch}")
    characters, outfits = ({record["id"] for record in roster[name]} for name in ("characters", "outfits"))
    items, notes = [], []
    for path in sorted(batch.rglob("*")):
        relative = path.relative_to(batch)
        # 壓縮檔中的檔名可能不是 UTF-8，直接寫進報告會中斷。
        name = os.fsencode(relative.as_posix()).decode("utf-8", "backslashreplace")
        if path.is_symlink():
            notes.append(Note(REJECT, "symlink", f"{name} 是符號連結，不讀取"))
        elif path.is_dir() or name in ("SHA256SUMS", ".gdignore", "delivery.json"):
            continue
        elif len(relative.parts) == 4 and relative.parts[0] == "characters" and relative.parts[1] in characters and relative.parts[2] in outfits \
                and path.suffix == ".png" and path.stem in (REFERENCE, *EXPRESSIONS[1:]):
            items.append(Item(name, "/".join(relative.parts[1:3]), path.stem, hashlib.sha256(path.read_bytes()).hexdigest()))
        else:
            notes.append(Note(REJECT, "unknown-file", f"{name} 的位置或檔名不符規格"))
    if not items:
        notes.append(Note(REJECT, "empty", "沒有任何可以檢查的圖片"))
    notes += _check_sums(batch, items)
    drafts = known_drafts()
    seen: dict[str, Item] = {}
    for item in items:
        if item.sha256 in drafts and is_formal_source(item, drafts[item.sha256]):
            item.add("info", "source", f"來自美術分支的 {drafts[item.sha256]}")
        elif item.sha256 in drafts:
            item.add(REJECT, "draft", f"內容就是 {drafts[item.sha256]}，設計稿與既有原圖不可重複交付")
        if item.sha256 in seen:
            # 看不出哪一個名稱才對，因此兩張都退件。
            for one, other in ((item, seen[item.sha256]), (seen[item.sha256], item)):
                one.add(REJECT, "duplicate-file", f"與 {other.path} 是同一個檔案")
        seen.setdefault(item.sha256, item)
    return items, notes


def _check_sums(batch: pathlib.Path, items: list[Item]) -> list[Note]:
    path = batch / "SHA256SUMS"
    if not path.is_file() or path.is_symlink():
        return [Note(REJECT, "checksums", "缺少 SHA256SUMS")]
    listed, notes = {}, []
    for line in filter(str.strip, path.read_text(encoding="utf-8", errors="replace").splitlines()):
        digest, _, name = line.partition("  ")
        if len(digest) != 64 or not name or name in listed:
            notes.append(Note(REJECT, "checksums", f"SHA256SUMS 有格式錯誤或重複的行：{line[:120]}"))
            continue
        listed[name.removeprefix("./")] = digest.lower()
    # 這兩個檔案可以列出，也可以省略。列出時同樣要相符。
    for name in ("delivery.json", ".gdignore"):
        digest, other = listed.pop(name, None), batch / name
        if digest and not (other.is_file() and hashlib.sha256(other.read_bytes()).hexdigest() == digest):
            notes.append(Note(REJECT, "checksums", f"{name} 與 SHA256SUMS 不符"))
    delivered = {item.path for item in items}
    notes += [Note(REJECT, "checksums", f"SHA256SUMS 列出但沒有交付：{name}") for name in sorted(set(listed) - delivered)]
    for item in items:
        if listed.get(item.path) != item.sha256:
            item.add(REJECT, "checksum", "沒有列在 SHA256SUMS" if item.path not in listed else "內容與 SHA256SUMS 不符")
    return notes


def read_png(path: pathlib.Path, item: Item) -> np.ndarray | None:
    """只接受 8 位元 RGBA 的 PNG。Pillow 會默默轉換 16 位元，因此直接看檔頭。"""
    data = path.read_bytes()
    # 審核綁定的是開始時算出的校驗碼。大批次要跑幾分鐘，期間換掉的圖不可掛在原本的核准之下。
    if item.sha256 and hashlib.sha256(data).hexdigest() != item.sha256:
        raise InvalidBatch(f"執行期間 {item.path} 被修改，請重新執行")
    if data[:8] != b"\x89PNG\r\n\x1a\n" or len(data) < 33:
        item.add(REJECT, "format", "不是 PNG")
        return None
    width, height, depth, colour = struct.unpack(">IIBB", data[16:26])
    if (width, height) != SIZE:
        item.add(REJECT, "size", f"必須是 {SIZE[0]}×{SIZE[1]}，實際為 {width}×{height}")
    if (depth, colour) != (8, 6):
        item.add(REJECT, "format", f"必須是 8 位元 RGBA，實際為 {depth} 位元、色彩類型 {colour}")
    if b"iCCP" in data[:data.find(b"IDAT")]:
        item.add(REJECT, "icc", "附有色彩描述檔，轉換後的顏色會不同")
    if item.decision == REJECT:
        return None
    try:
        with Image.open(io.BytesIO(data)) as image:
            image.load()
            return np.asarray(image)
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, SyntaxError, ValueError) as error:
        item.add(REJECT, "unreadable", f"無法解碼：{error}")
        return None


def thumbnail(pixels: np.ndarray) -> str:
    """畫面的縮圖，每格 8×8 像素的平均，合成到灰底並保留透明度。

    重新存檔會改變校驗碼，有些繪圖軟體還會讓每個像素差 1 階，因此比對畫面時要有容差，不能用雜湊。
    """
    alpha = pixels[..., 3:].astype(np.float64)
    alpha[alpha < ALPHA_FLOOR] = 0
    shown = np.dstack([pixels[..., :3] * (alpha / 255) + 128 * (1 - alpha / 255), alpha])
    rows, columns = shown.shape[0] // THUMBNAIL, shown.shape[1] // THUMBNAIL
    cells = shown.reshape(rows, THUMBNAIL, columns, THUMBNAIL, 4).mean(axis=(1, 3))
    return base64.b64encode(zlib.compress(np.rint(cells).astype(np.uint8).tobytes(), 9)).decode("ascii")


def difference(first: str, second: str) -> int:
    """兩張縮圖的最大色階差。"""
    return int(np.abs(decoded(first) - decoded(second)).max())


@functools.lru_cache(maxsize=512)
def decoded(text: str) -> np.ndarray:
    return np.frombuffer(zlib.decompress(base64.b64decode(text)), np.uint8).astype(np.int16)


def known_pictures() -> dict[str, str]:
    """美術分支中尺寸與格式符合正式素材的底稿，包含核准的人物原圖與退件稿。鍵為路徑，值為縮圖。"""
    return json.loads(ARCHIVED_PICTURES.read_text(encoding="utf-8"))


def check_same_pictures(items: list[Item], known: dict[str, str]) -> None:
    """重新存檔的設計稿、退件稿、其他藝人的圖或重複交付，校驗碼不同但畫面相同。

    與底稿相近就退件。同一批的兩張圖，或表情與它依據的立繪，只有相同才退件，相近時由人確認，避免誤退差異很小的表情。
    """
    seen: list[Item] = []
    for item in (item for item in items if item.picture):
        for path, picture in known.items():
            gap = difference(item.picture, picture)
            if gap > SIMILAR_PICTURE or is_formal_source(item, path) or "draft" in [note.code for note in item.notes]:
                continue
            if gap > SAME_PICTURE and is_own_base(item, path):
                item.add(REVIEW, "similar-picture", f"畫面與依據的立繪 {path} 幾乎相同，請確認表情有改變")
            else:
                item.add(REJECT, "draft", f"畫面與 {path} 相同，不可當成這張圖的正式素材")
        for other in (other for other in seen if other.sha256 != item.sha256):
            gap = difference(item.picture, other.picture)
            if gap <= SIMILAR_PICTURE:
                level, code, text = (REJECT, "duplicate-picture", "相同") if gap <= SAME_PICTURE else (REVIEW, "similar-picture", "幾乎相同，請確認不是同一張圖重新存檔")
                for one, two in ((item, other), (other, item)):
                    one.add(level, code, f"畫面與 {two.path} {text}")
        seen.append(item)


# ---- 基礎立繪 ----

def main_figure(alpha: np.ndarray, step: int = 4) -> tuple[np.ndarray, np.ndarray]:
    """人物本體，以及本體周圍 REACH 像素。由最厚實的地方往外填滿，沒有相連的物件不算在內。以縮小的格子計算，誤差不到兩格。"""
    def cells(mask: np.ndarray) -> np.ndarray:
        return mask.reshape(mask.shape[0] // step, step, mask.shape[1] // step, step).any(axis=(1, 3))

    def enlarge(mask: np.ndarray) -> np.ndarray:
        return np.repeat(np.repeat(mask, step, axis=0), step, axis=1)

    solid = cells(alpha >= 128)
    depth = np.asarray(Image.fromarray(solid).convert("L").filter(ImageFilter.BoxBlur(12))).astype(int) * solid
    row, column = np.unravel_index(int(depth.argmax()), depth.shape)
    filled = Image.fromarray(cells(alpha >= ALPHA_FLOOR)).convert("L")
    ImageDraw.floodfill(filled, (int(column), int(row)), 128)
    body = np.asarray(filled) == 128
    around = np.asarray(Image.fromarray(body).convert("L").filter(ImageFilter.MaxFilter(2 * (REACH // step) + 1))) > 0
    return enlarge(body), enlarge(around)


def measure_base(pixels: np.ndarray) -> dict:
    alpha = pixels[..., 3]
    if not (alpha >= ALPHA_CEILING).any():
        return {"empty": True}
    # 只量相連的人物本體。否則空白處的一個小點就能讓頭頂或鞋底看起來符合規格。
    body, near = main_figure(alpha)
    shape, solid = (alpha >= ALPHA_FLOOR), (alpha >= 128) & body
    rows, columns = np.flatnonzero((shape & body).any(axis=1)), np.flatnonzero((shape & body).any(axis=0))
    feet_rows = np.flatnonzero(solid.any(axis=1))
    feet = np.flatnonzero(solid[max(0, feet_rows[-1] - 60):feet_rows[-1] + 1].any(axis=0))
    return {"empty": False, "left": int(columns[0]), "right": int(columns[-1]), "top": int(rows[0]), "bottom": int(rows[-1]), "height": int(rows[-1] - rows[0]),
            "foot_center": round((int(feet[0]) + int(feet[-1])) / 2, 1), "transparent_share": round(float((alpha == 0).mean()), 4),
            "noise_share": round(float(((alpha > 0) & (alpha < ALPHA_FLOOR)).mean()), 4), "stray_pixels": int((shape & ~near).sum())}


def check_base(item: Item, pixels: np.ndarray) -> None:
    """所有藝人與服裝使用相同的規格，不接受例外。"""
    values = item.values = measure_base(pixels)
    if values["empty"]:
        item.add(REJECT, "empty-picture", "沒有不透明的內容")
        return

    def place(code: str, value: float, limits: tuple[int, int], label: str) -> None:
        if not limits[0] <= value <= limits[1]:
            item.add(REJECT, code, f"{label}為 {value}，應為 {limits[0]}～{limits[1]}")

    if values["transparent_share"] < 0.05:
        item.add(REJECT, "background", "沒有去背")
    if min(values["left"], values["top"], SIZE[0] - 1 - values["right"], SIZE[1] - 1 - values["bottom"]) < MARGIN:
        item.add(REJECT, "margin", f"內容離畫布邊緣不到 {MARGIN} 像素，可能被切掉")
    if values["noise_share"] > NOISE_SHARE:
        item.add(REJECT, "noise", f"空白處的雜訊占 {values['noise_share']:.1%}，上限 {NOISE_SHARE:.0%}")
    if values["stray_pixels"]:
        item.add(REVIEW, "stray", f"離人物 {REACH} 像素以外有 {values['stray_pixels']} 個像素的內容")
    place("head-top", values["top"], HEAD_TOP, "頭頂的 y ")
    place("foot-bottom", values["bottom"], FOOT_BOTTOM, "鞋底的 y ")
    place("height", values["height"], HEIGHT, "人物高度")
    place("foot-center", values["foot_center"], FOOT_CENTER, "雙腳中點的 x ")
    if max(values["foot_center"] - values["left"], values["right"] - values["foot_center"]) > SIDE:
        item.add(REJECT, "side", f"左右超出雙腳中點 {SIDE} 像素，放進遊戲畫布時會被切掉")
    item.add("info", "look", "神情、長相與方向必須由人確認")


# ---- 表情 ----

@dataclass(frozen=True)
class Body:
    """一套已登記的服裝：核准的立繪、定位、覆蓋範圍、臉部輪廓與五官位置。

    trial 是核准試作的藝人目前可以交付的表情。已登記到遊戲的服裝沒有這個限制，為 None。
    """

    name: str
    reference: pathlib.Path
    foot: tuple[int, int]
    patch: tuple[int, ...]
    face: tuple[tuple[int, int], ...]
    boxes: tuple[tuple[int, int, int, int], ...] = ()
    trial: tuple[str, ...] | None = None
    # 在臉部輪廓以內、但每種表情都必須相同的物件，例如眼鏡。工具無法與五官分開。
    locked: tuple[str, ...] = ()

    def context(self) -> str:
        return fingerprint(hashlib.sha256(self.reference.read_bytes()).hexdigest(), self.foot, self.patch, self.face, self.boxes, self.locked)

    @property
    def offset(self) -> tuple[int, int]:
        return tuple(round(size * ratio) - at for size, ratio, at in zip(CANVAS, FOOT, self.foot))

    @property
    def outline(self) -> tuple[tuple[int, int], ...]:
        """原圖座標的臉部輪廓。"""
        return tuple((x - self.offset[0], y - self.offset[1]) for x, y in self.face)

    @property
    def alignment_box(self) -> tuple[int, int, int, int]:
        """對齊時不看的矩形，原圖座標。由覆蓋範圍往內縮，並完整包含臉部輪廓。"""
        left, top = self.patch[0] - self.offset[0], self.patch[1] - self.offset[1]
        columns, rows = [x for x, _ in self.outline], [y for _, y in self.outline]
        return (min(left + 26, min(columns) - 4), min(top + 20, min(rows) - 4), max(left + self.patch[2] - 26, max(columns) + 4), max(top + self.patch[3] - 20, max(rows) + 4))


def registered_bodies(sets: dict) -> dict[str, Body]:
    return {name: Body(name, ROOT / source["reference"], tuple(source["foot"]), tuple(record["patch"]), tuple(map(tuple, record["face"])),
                       tuple(map(tuple, record["features"].values())), tuple(record["trial"]) if "trial" in record else None, tuple(record.get("locked", ())))
            for record in sets["sets"] for name, source in record["bodies"].items()}


@dataclass
class Prepared:
    """核准立繪在原圖與畫布上的像素，同一套服裝的九種表情共用。"""

    body: Body
    source: np.ndarray
    canvas: np.ndarray
    face: np.ndarray
    # 有五官碰到人物輪廓，也就是側臉。
    side: bool = False

    @classmethod
    def load(cls, body: Body) -> Prepared:
        with Image.open(body.reference) as image:
            canvas = overlays.to_canvas(image, list(body.foot))
            face = overlays.face_mask([list(point) for point in body.face], canvas.shape[:2])
            return cls(body, np.asarray(image.convert("RGBA")), canvas, face, bool(overlays.side_zones(canvas, list(body.patch), face, body.boxes)))


def on_canvas(pixels: np.ndarray, prepared: Prepared) -> np.ndarray:
    """與 overlays.to_canvas 的結果相同。Alpha 與核准立繪完全一樣時，清理後的 Alpha 也一樣，不必重算，快三倍。"""
    if (pixels[..., 3] != prepared.source[..., 3]).any():
        return overlays.to_canvas(Image.fromarray(pixels), list(prepared.body.foot))
    placed = Image.new("RGBA", CANVAS)
    placed.paste(Image.fromarray(pixels), prepared.body.offset)
    result = np.asarray(placed).copy()
    result[..., 3] = prepared.canvas[..., 3]
    return result


def check_expression(item: Item, pixels: np.ndarray, prepared: Prepared) -> np.ndarray | None:
    """回傳可以做成覆蓋圖的完整表情（畫布座標），退件時為 None。

    先直接檢查。不合格時才嘗試對齊並只取臉部，這種圖即使通過也一律需要人工確認。
    """
    canvas = on_canvas(pixels, prepared)
    area = list(prepared.body.patch)
    item.confirm |= FEATURE_CHECKS
    if prepared.side:
        # 以立繪判斷，不看這張圖改了什麼。沒有用到例外或只有很淡的改變時，同樣要由人看過遠側的輪廓。
        item.confirm |= SIDE_CHECKS
        item.add(REVIEW, "side-outline", f"五官碰到人物輪廓，請放大確認遠側：{'、'.join(SIDE_CHECKS.values())}")
    for number, label in enumerate(prepared.body.locked, 1):
        item.confirm[f"{LOCKED}{number}"] = f"{label}的位置、形狀與反光和立繪相同"
        item.add(REVIEW, "locked", f"{label}在臉部輪廓以內，工具無法與五官分開，請確認與立繪相同")
    check = overlays.check_expression(prepared.canvas, canvas, area, prepared.face, prepared.body.boxes)
    item.values["overlay"] = check.values
    if not check.problems:
        if check.values["changed_pixels"] < SAME_FACE * prepared.face.sum():
            item.add(REVIEW, "face-unchanged", "臉部幾乎沒有改變，可能交錯檔案")
        item.values["aligned"] = False
        item.add("info", "look", "神情、長相與五官位置必須由人確認")
        return canvas
    item.values["direct_problems"] = [problem.message for problem in check.problems]
    reasons = align_expression.inspect(Image.fromarray(prepared.source), Image.fromarray(pixels))
    if reasons:
        for found in reasons:
            item.add(REJECT, found["code"], found["message"])
        return None
    result = align_expression.analyse(prepared.source, pixels, prepared.body.alignment_box, prepared.body.outline)
    item.values["aligned"], item.values["alignment"] = True, align_expression.finite(result["measured"])
    for found in align_expression.judge(result["measured"]):
        item.add(REJECT, found["code"], f"{found['message']}（{_number(found['value'])}，上限或下限 {found['limit']}）")
    if item.decision == REJECT:
        return None
    item.add(REVIEW, "aligned", "不是只改臉部的圖。已對齊並只採用臉部，其餘沿用核准的立繪")
    for found in align_expression.remarks(result["measured"]):
        item.add(REVIEW if found["review"] else "info", found["code"], f"{found['message']}（{_number(found['value'])}）")
    canvas = on_canvas(result["composite"], prepared)
    check = overlays.check_expression(prepared.canvas, canvas, area, prepared.face, prepared.body.boxes)
    item.values["overlay"] = check.values
    for problem in check.problems:
        item.add(REJECT, problem.code, f"對齊後：{problem.message}")
    return None if check.problems else canvas


def _number(value) -> str:
    return f"{value:.3g}" if isinstance(value, float) else str(value)


def check_different_faces(items: dict[str, Item], faces: dict[str, np.ndarray], prepared: Prepared) -> None:
    """九種表情互不替代。兩種表情的臉幾乎相同時，兩張都要由人確認。"""
    names, minimum = list(faces), SAME_FACE * prepared.face.sum()
    crop = overlays.region(list(prepared.body.patch))
    for index, first in enumerate(names):
        for second in names[index + 1:]:
            if overlays.changed_pixels(faces[first][crop], faces[second][crop]).sum() < minimum:
                for one, other in ((first, second), (second, first)):
                    items[one].add(REVIEW, "same-face", f"與 {other} 的臉幾乎相同，兩種表情不可互相替代")


# ---- 重組 ----

def recompose(prepared: Prepared, full: np.ndarray, patch: np.ndarray) -> dict[str, int]:
    """覆蓋圖疊回立繪，與正確的完整表情比較。正確的畫面直接由表情圖得到，不經過覆蓋圖。

    兩邊都先修補透明邊緣，與 Godot 匯入立繪時相同。色差乘上不透明度，因此完全看不見的像素不計，半透明的邊緣照實際看得到的程度計算。
    各層 mipmap 分別縮小顏色與 Alpha，與 Godot 相同：透明處的顏色不對時，縮小後會滲入可見的畫面，在這裡就會超過門檻。
    """
    area = list(prepared.body.patch)
    crop = overlays.region(area)
    below, wanted = (overlays.fixed_crop(pixels, area).astype(np.float64) for pixels in (prepared.canvas, overlays.target(prepared.canvas, full, prepared.face)))
    top, face = patch.astype(np.float64), prepared.face[crop]

    def gap(below: np.ndarray, top: np.ndarray, wanted: np.ndarray) -> np.ndarray:
        weight = top[..., 3:] / 255
        shown = np.rint(below[..., :3] * (1 - weight) + top[..., :3] * weight)
        return np.abs(shown - np.rint(wanted[..., :3])).max(axis=-1) * below[..., 3] / 255

    def shrink(pixels: np.ndarray, factor: int) -> np.ndarray:
        return pixels.reshape(pixels.shape[0] // factor, factor, pixels.shape[1] // factor, factor, -1).mean(axis=(1, 3))

    seen = gap(below, top, wanted)
    result = {"1": _levels(seen[face]), "outside": int((seen[~face] > 0).sum()), "ghost": int((seen[face] > overlays.CHANGED).sum()),
              "alpha": int((overlays.compose(prepared.canvas, patch, area)[..., 3] != prepared.canvas[..., 3]).sum())}
    return result | {str(factor): _levels(gap(*(shrink(pixels, factor) for pixels in (below, top, wanted)))) for factor in LEVELS}


def recomposed(error: dict[str, int]) -> bool:
    """重組是否正確。輪廓以外、Alpha 與殘影都不允許任何像素，其餘在每一層都要在門檻以內。"""
    return not error["outside"] and not error["alpha"] and not error["ghost"] and max(error[level] for level in ("1", *map(str, LEVELS))) <= RECOMPOSITION


def _levels(gap: np.ndarray) -> int:
    """最大差，不足 1 階進位，不可捨去。"""
    return int(np.ceil(gap.max(initial=0)))


def coverage(roster: dict, sets: dict, items: list[Item], states: dict[str, str] | None = None) -> dict:
    """四位藝人、五套服裝與九種表情的缺圖表。退件的圖以最後結果為準，包含人工退件。已登記的服裝視為已有基礎立繪，試作的另外標示。"""
    bodies = registered_bodies(sets)
    trials = {name for name, body in bodies.items() if body.trial is not None}
    patches = {name: set(record["patches"]) for record in sets["sets"] for name in record["bodies"]}
    decisions = {(item.body, NEUTRAL if item.name == REFERENCE else item.name): REJECT if states and states[item.path] == "rejected" else item.decision for item in items}
    table = {}
    for character in roster["characters"]:
        for outfit in roster["outfits"]:
            body = f"{character['id']}/{outfit['id']}"
            row = {}
            for expression in EXPRESSIONS:
                existing = body_id(body) in bodies if expression == NEUTRAL else expression in patches.get(body_id(body), ())
                state = ("trial" if body_id(body) in trials else "existing") if existing else "missing"
                row[expression] = decisions.get((body, expression)) or state
            table[body] = row
    states = [state for row in table.values() for state in row.values()]
    return {"table": table, "total": len(states), "missing": states.count("missing")}
