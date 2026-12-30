"""核准試作的藝人：可以用正式工具驗收表情，但不在遊戲的美術清單，也不是可簽約的人物。

立繪放在美術分支，因此要指定解出的目錄，並核對校驗碼。座標取自 base_proposals.json，登記檔記錄核准當時的指紋。
"""
from __future__ import annotations

import datetime
import hashlib
import json
import pathlib

import overlays
from overlays import InvalidSets, ROOT

TRIALS = ROOT / "tools/art/trial_artists.json"
PROPOSALS = ROOT / "tools/art/base_proposals.json"
BOUND = ("source", "sha256", "foot", "patch", "face", "features", "locked")


def fingerprint(proposal: dict) -> str:
    """核准的依據：立繪、定位、覆蓋範圍、臉部輪廓、五官位置，以及不可改變的物件。"""
    return hashlib.sha256(json.dumps({key: proposal[key] for key in BOUND}, ensure_ascii=False, sort_keys=True).encode()).hexdigest()


def body_id(name: str) -> str:
    return "char_{}_{}_body".format(*name.split("/"))


def load(path: pathlib.Path = TRIALS, proposals: pathlib.Path = PROPOSALS, manifest: pathlib.Path = overlays.MANIFEST) -> dict[str, dict]:
    """核准試作的服裝，鍵為 角色/服裝。只讀登記檔，不需要立繪。"""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        known = json.loads(proposals.read_text(encoding="utf-8"))["bodies"]
        official = {asset["id"] for asset in json.loads(manifest.read_text(encoding="utf-8"))["assets"]}
        overlays._require(set(data) == {"schema", "note", "bodies"} and data["schema"] == 1, "試作登記的欄位或版本不符")
        for name, record in data["bodies"].items():
            overlays._require(set(record) == {"approved", "proposal", "expressions"} and name.count("/") == 1, f"{name} 的試作欄位不符")
            datetime.date.fromisoformat(record["approved"])
            overlays._require(name in known, f"{name} 沒有建議座標")
            overlays._require(record["proposal"] == fingerprint(known[name]), f"{name} 的立繪或座標與核准時不同，必須重新核准")
            chosen = record["expressions"]
            overlays._require(bool(chosen) and len(set(chosen)) == len(chosen) and set(chosen) <= set(overlays.EXPRESSIONS) - {overlays.NEUTRAL}, f"{name} 的試作表情重複、未定義或是空的")
            overlays._require(body_id(name) not in official, f"{name} 已經登記到遊戲，請移除試作登記")
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError, TypeError, ValueError, AttributeError) as error:
        if isinstance(error, InvalidSets):
            raise
        raise InvalidSets(f"試作登記無法使用：{error}") from error
    return {name: record | {"base": known[name]} for name, record in data["bodies"].items()}


def as_set(name: str, record: dict, archive: pathlib.Path) -> dict:
    """換成與 expression_sets.json 相同的格式，座標改為遊戲畫布。立繪與核准的不同就拒絕。"""
    base = record["base"]
    path = archive / base["source"]
    if path.is_symlink() or not path.is_file():
        raise InvalidSets(f"找不到 {name} 核准的立繪：{path}")
    if hashlib.sha256(path.read_bytes()).hexdigest() != base["sha256"]:
        raise InvalidSets(f"{path} 不是 {name} 核准的立繪")
    dx, dy = (round(size * ratio) - at for size, ratio, at in zip(overlays.CANVAS, overlays.FOOT, base["foot"]))
    result = {"id": name.replace("/", "_"), "patch": base["patch"], "face": [[x + dx, y + dy] for x, y in base["face"]],
              "features": {key: [value["box"][0] + dx, value["box"][1] + dy, value["box"][2] + dx, value["box"][3] + dy] for key, value in base["features"].items()},
              "patches": [], "full": {}, "bodies": {body_id(name): {"reference": str(path.resolve()), "foot": base["foot"]}}, "trial": record["expressions"], "locked": [item["label"] for item in base.get("locked", [])]}
    overlays._check_area(result["patch"], name)
    overlays._check_face(result["face"], result["patch"], name)
    overlays._check_features(result["features"], result["patch"], name)
    return result
