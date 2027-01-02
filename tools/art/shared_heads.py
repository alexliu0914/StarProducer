"""固定頭部（方案 D）的兩道正式比對：新立繪的頭，以及沿用的表情。

固定頭部的成品只有一個正確答案，因此兩道都是逐像素相同，沒有門檻可調，也不取代任何現有的檢查。只用在 head_templates.json 登記的造型：
* 頭部鎖定區：新的基礎立繪，臉部輪廓往外 LOCK 像素以內必須與核准的 default 相同，而且不可殘留舊服裝。
* 表情來源：交付圖必須等於「新的基礎立繪，臉部輪廓以內換成已核准的表情」，整張圖的每一個像素。
"""
from __future__ import annotations

import hashlib
import json
import pathlib

import numpy as np
from PIL import Image

import delivery_checks as checks
import head_template
import overlays
from delivery_checks import REJECT, REVIEW, WAITING, InvalidBatch, Item

REVIEWS = overlays.ROOT / "docs/images"


def load(path: pathlib.Path = head_template.DATA, reviews: pathlib.Path = REVIEWS) -> dict[str, dict]:
    """登記為固定頭部的造型。沿用的每一張都必須有正式核准的紀錄，而且校驗碼相同。"""
    data, sets = json.loads(path.read_text(encoding="utf-8")), {}
    for outfit, record in data["outfits"].items():
        character, _, name = outfit.partition("/")
        shift, expressions = record["shift"], record.get("expressions", {})
        if name in ("", "default") or character not in data["heads"] or len(shift) != 2 or not all(type(value) is int for value in shift):
            raise InvalidBatch(f"{outfit} 的固定頭部登記不正確，平移必須是整數")
        for expression, source in expressions.items():
            file = f"characters/{character}/default/{expression}.png"
            try:
                review = json.loads((reviews / source["batch"] / "reviews.json").read_text(encoding="utf-8"))["items"][file]
            except (OSError, KeyError) as error:
                raise InvalidBatch(f"{outfit} 沿用的 {expression} 沒有核准紀錄") from error
            if expression not in overlays.EXPRESSIONS[1:] or review["status"] != "APPROVED" or review["sha256"] != source["sha256"]:
                raise InvalidBatch(f"{outfit} 沿用的 {expression} 不是正式核准的那一張")
        sets[outfit] = {"shift": tuple(shift), "expressions": expressions}
    return sets


def context(outfit: str, record: dict, expression: str) -> str:
    """人工審核的依據。頭部、平移或來源改變，先前的審核就失效。"""
    head = json.loads(head_template.DATA.read_text(encoding="utf-8"))["heads"][outfit.split("/")[0]]
    return checks.fingerprint(head, record["shift"], record["expressions"].get(expression, {}))


def visible(first: np.ndarray, second: np.ndarray) -> np.ndarray:
    """任何一個色版不同就算，差 1 階也算。只有兩邊都完全透明時不算。"""
    return (first != second).any(axis=-1) & ((first[..., 3] > 0) | (second[..., 3] > 0))


def where(mask: np.ndarray) -> str:
    rows, columns = np.nonzero(mask)
    return f"{rows.size} 個像素，x {columns.min()}～{columns.max()}、y {rows.min()}～{rows.max()}"


def check_head(item: Item, pixels: np.ndarray, head: head_template.Head, shift: tuple[int, int]) -> None:
    """新的基礎立繪。"""
    place = lambda mask: head_template.shifted(mask, shift)
    approved = place(head.reference)
    lock = visible(approved, pixels) & place(head.lock)
    # 鎖定區以外由人判斷。立繪的背景有 Alpha 1 階、看不見的雜訊，與真正的差異分開列出，才看得出要確認哪裡。
    rest = (overlays.difference(approved, pixels) > 0) & place(head.kept & ~head.blend & ~head.lock)
    faint = rest & (np.maximum(approved[..., 3], pixels[..., 3]) <= head_template.CLEAR)
    shown = rest & ~faint
    old, hard = head_template.residue(head, pixels, shift), head_template.hard_edges(head, pixels, shift)
    item.values["shared_head"] = {"shift": list(shift), "locked": int(lock.sum()), "head": int(shown.sum()), "background": int(faint.sum()), "old_clothes": int(old.sum()), "hard_edges": int(hard.sum())}
    if lock.any():
        item.add(REJECT, "head-lock", f"臉部鎖定區與核准的 default 不同：{where(lock)}。頭部必須原樣平移 {shift}，不可移動、縮放、調色或重畫")
    if old.any():
        item.add(REJECT, "old-clothes", f"殘留 default 的舊服裝：{where(old)}")
    if rest.any():
        parts = ([f"頭髮、耳朵或脖子 {where(shown)}"] if shown.any() else []) + ([f"背景的雜訊 {faint.sum()} 個像素，Alpha 不超過 {head_template.CLEAR}"] if faint.any() else [])
        item.add(REVIEW, "head-changed", f"鎖定區以外與 default 不同：{'；'.join(parts)}。請確認是造型需要的改變")
    if hard.any():
        item.add(REVIEW, "hard-edge", f"脖子附近的輪廓沒有柔邊：{where(hard)}，請放大確認")


def expected(base: np.ndarray, approved: np.ndarray, head: head_template.Head, shift: tuple[int, int]) -> np.ndarray:
    """唯一的正確答案，原圖座標。輪廓用 default 核准當時的，不用新造型登記的，因此新造型加寬輪廓不會放寬這項比對。"""
    face = head_template.shifted(head.face, shift)
    result = base.copy()
    result[face, :3] = head_template.shifted(approved, shift)[face, :3]
    return result


def check_source(item: Item, pixels: np.ndarray, base: np.ndarray, head: head_template.Head, record: dict, archive: pathlib.Path | None) -> None:
    """沿用的表情。base 是這個造型已登記的基礎立繪。"""
    source = record["expressions"].get(item.name)
    if source is None:
        item.add(REVIEW, "independent", "這套造型登記為固定頭部，但這種表情沒有登記來源，只以獨立製作的圖驗收，請確認不是漏了登記")
        return
    character = item.body.split("/")[0]
    path = archive / source["batch"] / f"characters/{character}/default/{item.name}.png" if archive else None
    if path is None or not path.is_file():
        item.add(WAITING, "source-archive", f"沿用的表情在美術分支的 {source['batch']}，請以 --archive 指定解出的目錄")
        return
    if hashlib.sha256(path.read_bytes()).hexdigest() != source["sha256"]:
        raise InvalidBatch(f"{path} 不是核准的 {item.name}")
    if (moved := visible(head_template.shifted(head.reference, record["shift"]), base) & head_template.shifted(head.lock, record["shift"])).any():
        item.add(REJECT, "base-head", f"已登記的基礎立繪，臉部鎖定區與 default 不同：{where(moved)}，不能沿用表情")
        return
    approved = np.asarray(Image.open(path).convert("RGBA"))
    wrong = visible(expected(base, approved, head, record["shift"]), pixels)
    item.values["source"] = {"batch": source["batch"], "sha256": source["sha256"], "different": int(wrong.sum()), "changed": int(visible(base, pixels).sum())}
    if wrong.any():
        item.add(REJECT, "source", f"與「新立繪加上 {source['batch']} 核准的表情」不同：{where(wrong)}")
