#!/usr/bin/env python3
"""把劇情 JSON 轉成方便審稿的劇本。用法：build_story_script.py 劇情.json 輸出.md"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FACES = {"neutral": "", "smile": "微笑", "surprised": "驚訝", "troubled": "為難", "determined": "堅定"}


def describe(condition: dict) -> str:
    kind = condition["type"]
    text = {
        "chose": lambda: f"選過「{LABELS[condition['node'], condition['option']]}」",
        "setback": lambda: "有未修復的失望",
        "repaired": lambda: "失望過，已經修復",
        "did": lambda: f"做過「{APPROACHES[condition['approach']]}」",
        "read": lambda: f"讀過 {condition['node']}",
        "revisits": lambda: f"認識後第 {condition['at_least']} 次再訪起",
        "mark": lambda: f"已達成 {condition['mark']}",
    }[kind]()
    return text if condition.get("is", True) else f"不是「{text}」"


def effects(record: dict) -> list[str]:
    result = []
    for effect in record.get("effects", []):
        if effect["type"] == "act":
            result.append(f"做法：{APPROACHES[effect['approach']]}")
        elif effect["type"] == "learn":
            result.append(f"筆記新增「{FACTS[effect['artist'], effect['fact']]}」")
    return result


def script(scene: dict) -> list[str]:
    nodes = scene["nodes"]
    targets = {target["next"] for node in nodes for target in [node, *node.get("choices", [])] if "next" in target}
    origins = {}
    for node in nodes:
        for index, choice in enumerate(node.get("choices", [])):
            origins.setdefault(choice["next"], []).append(choice["label"])
    lines = [f"## {scene['id']}：{NAMES[scene['artist']]}", ""]
    if scene.get("when"):
        lines += ["出現條件：" + "、".join(map(describe, scene["when"])), ""]
    for node in nodes:
        if node["id"] in origins:
            lines += [f"### 選擇「{'／'.join(origins[node['id']])}」", ""]
        elif node["id"] in targets:
            lines += ["### 各路線會合", ""]
        speaker = {"narrator": "旁白", "player": "你"}.get(node["speaker"], NAMES[scene["artist"]])
        face = FACES[node["expression"]]
        notes = [describe(condition) for condition in node.get("when", [])]
        prefix = f"〔{'、'.join(notes)}〕" if notes else ""
        text = f"*{node['text']}*" if speaker == "旁白" else f"**{speaker}**{f'（{face}）' if face else ''}：{node['text']}"
        suffix = "".join(f"　`{note}`" for note in effects(node))
        lines += [prefix + text + suffix, ""]
        for index, choice in enumerate(node.get("choices", [])):
            lines.append(f"{index + 1}. {choice['label']}" + "".join(f"　`{note}`" for note in effects(choice)))
        if "choices" in node:
            lines.append("")
    return lines


people = json.loads((ROOT / "data/people.json").read_text())
opening = json.loads((ROOT / "data/opening.json").read_text())
story = json.loads(Path(sys.argv[1]).read_text())
NAMES = {artist["id"]: artist["name"] for artist in opening["artists"]}
APPROACHES = {approach["id"]: approach["label"] for approach in people["approaches"]}
FACTS = {(person["artist"], fact["id"]): fact["text"] for person in people["people"] for fact in person["facts"]}
LABELS = {(node["id"], choice["id"]): choice["label"] for scene in story["scenes"] for node in scene["nodes"] for choice in node.get("choices", [])}
output = [
    "# P1.3E 相遇劇情樣章", "",
    f"由 `tools/build_story_script.py` 依 `{sys.argv[1]}` 產生，請修改 JSON 而不是這份文件。",
    "灰底文字只給審稿者看，遊戲內不會顯示。", "",
]
for scene in story["scenes"]:
    output += script(scene)
Path(sys.argv[2]).write_text("\n".join(output).rstrip() + "\n")
