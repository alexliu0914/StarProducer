#!/usr/bin/env python3
"""把正式劇情轉成方便審稿的劇本與分支流程圖。

用法：build_story_script.py [--check]
輸出 docs/STORY_SCRIPT.md 與 docs/STORY_FLOW.md。--check 只確認兩份文件與劇情一致。
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FACES = {"neutral": "", "smile": "微笑", "surprised": "驚訝", "troubled": "為難", "determined": "堅定"}
ACTIONS = {"meet": "初次相遇", "observe": "觀察", "talk": "交談", "audition": "試演", "invite": "邀請簽約", "refuse": "暫時拒絕簽約", "terms": "開出條件", "concern": "詢問顧慮", "direction": "說明培養方向", "reply": "回應提案", "pause": "暫緩", "end_talks": "結束談判", "signed": "簽約成功", "chained": "接續上一段"}
MARKS = {"met": "見過面", "observed": "觀察過", "talked": "聊過", "auditioned": "試演過"}
MOVES = {"opened": "剛開出條件", "heard": "聽完條件", "accepted": "接受提高", "asked_why": "先問原因", "countered": "改提折衷", "held": "拒絕提高", "strained": "明顯不高興", "broke": "談判破裂", "conceded": "玩家讓利", "lowered": "收回部分條件", "ended": "玩家結束談判", "reopened": "重新接觸"}
TALKS = {"started": "談過合約", "open": "合約還在談", "closed_today": "今天剛破裂或結束", "again": "第二次以後開價", "last_counter": "反提案剩一次", "final": "反提案用完", "strained": "已經不耐煩", "broken_before": "曾經談判破裂", "plan_explained": "說明過培養規劃", "cannot_cover_rent": "公司分成付不出租金", "same_again": "今天已經這樣回應過", "today": "今天談過"}
PLACES = {"studio": "你的工作室", "riverside": "河岸廣場", "theatre": "小劇場"}
AXES = {"trust": "信任", "respect": "尊重", "support": "支持感", "wariness": "防備", "familiarity": "熟悉度", "interest": "合作意願"}


def describe(condition: dict) -> str:
    kind = condition["type"]
    who = NAMES.get(condition.get("artist", ""), "")
    text = {
        "chose": lambda: f"選過「{LABELS[condition['node'], condition['option']]}」",
        "setback": lambda: "有未修復的失望",
        "repaired": lambda: "失望過，已經修復",
        "did": lambda: f"做過「{APPROACHES[condition['approach']]}」",
        "read": lambda: f"看過 {SCENE_OF[condition['node']]}",
        "passed": lambda: f"看完 {SCENE_OF[condition['node']]} 至少 {condition['at_least']} 天",
        "visits": lambda: f"來過 {condition['at_least']} 天以上",
        "relation": lambda: f"{AXES.get(condition.get('axis'), condition.get('axis'))}達 {condition.get('at_least')}",
        "fact": lambda: f"知道「{FACTS[condition['artist'], condition['fact']]}」",
        "mark": lambda: f"和{who}{MARKS[condition['mark']]}",
        "signed": lambda: f"已簽下{who}",
        "rival": lambda: f"{who}加入對手",
        "away": lambda: f"距離上次拜訪 {condition['at_least']} 天以上",
        "refused": lambda: f"{who}暫時不願意簽約",
        "can_start_over": lambda: f"{who}暫時不願意簽約，而且今天還沒重新拿出誠意",
        "offer": lambda: f"公司分成談到 {condition['at_least']}% 以上",
        "asked": lambda: f"這次要求公司 {condition['at_least']}% 以上",
        "loyalty": lambda: f"{who}的忠誠度達 {condition['at_least']}",
        "last_move": lambda: MOVES[condition["move"]],
        "talks": lambda: TALKS[condition["state"]],
        "hurt_by": lambda: f"最近一次失望是因為「{APPROACHES[condition['approach']]}」",
    }[kind]()
    return text if condition.get("is", True) else f"還沒有「{text}」" if kind in ("read", "passed", "mark") else f"沒有「{text}」"


def effects(record: dict) -> list[str]:
    result = []
    for effect in record.get("effects", []):
        if effect["type"] == "act":
            result.append(f"做法：{APPROACHES[effect['approach']]}")
        elif effect["type"] == "start_over":
            result.append("重新拿出誠意，每天一次")
        elif effect["type"] == "learn":
            result.append(f"筆記新增「{FACTS[effect['artist'], effect['fact']]}」")
    return result


def target_of(node: dict, choice: dict) -> str:
    return choice.get("next", node.get("next", ""))


def header(scene: dict) -> list[str]:
    notes = [ACTIONS[scene["action"]]]
    if scene.get("daily"):
        notes.append("每天最多一段")
    if scene.get("place"):
        notes.append(f"地點：{PLACES[scene['place']]}")
    if scene.get("next_scene"):
        notes.append(f"接著播放 {scene['next_scene']}")
    return ["　".join(notes), ""] + (["出現條件：" + "、".join(map(describe, scene["when"])), ""] if scene.get("when") else [])


def script(scene: dict) -> list[str]:
    nodes = scene["nodes"]
    targets = {target["next"] for node in nodes for target in [node, *node.get("choices", [])] if "next" in target}
    origins = {}
    for node in nodes:
        for choice in node.get("choices", []):
            origins.setdefault(target_of(node, choice), []).append(choice["label"])
    lines = [f"## {scene['id']}", ""] + header(scene)
    for node in nodes:
        if node["id"] in origins:
            lines += [f"**▸ 選擇「{'／'.join(origins[node['id']])}」**", ""]
        elif node["id"] in targets:
            lines += ["**▸ 各路線會合**", ""]
        speaker = {"narrator": "旁白", "player": "你", "guest": node.get("name")}.get(node["speaker"], NAMES[scene["artist"]])
        face = FACES[node["expression"]]
        notes = [describe(condition) for condition in node.get("when", [])]
        prefix = f"〔{'、'.join(notes)}〕" if notes else ""
        text = f"*{node['text']}*" if speaker == "旁白" else f"**{speaker}**{f'（{face}）' if face else ''}：{node['text']}"
        suffix = "".join(f"　`{note}`" for note in effects(node))
        lines += [prefix + text + suffix, ""]
        for index, choice in enumerate(node.get("choices", [])):
            needs = f"〔{'、'.join(map(describe, choice['when']))}〕" if choice.get("when") else ""
            lines.append(f"{index + 1}. {needs}{choice['label']}" + "".join(f"　`{note}`" for note in effects(choice)))
        if "choices" in node:
            lines.append("")
    return lines


people = json.loads((ROOT / "data/people.json").read_text())
opening = json.loads((ROOT / "data/opening.json").read_text())
story = json.loads((ROOT / "data/story.json").read_text())
NAMES = {artist["id"]: artist["name"] for artist in opening["artists"]}
APPROACHES = {approach["id"]: approach["label"] for approach in people["approaches"]}
FACTS = {(person["artist"], fact["id"]): fact["text"] for person in people["people"] for fact in person["facts"]}
LABELS = {(node["id"], choice["id"]): choice["label"] for scene in story["scenes"] for node in scene["nodes"] for choice in node.get("choices", [])}


def shorten(text: str) -> str:
    return text if len(text) <= 16 else text[:15] + "…"


def quote(text: str) -> str:
    return '"' + text.replace('"', "'") + '"'


def chapters(artist: str) -> list[str]:
    """章節之間的關係：前一段讀過才會出現的下一段。"""
    scenes = [scene for scene in story["scenes"] if scene["artist"] == artist]
    lines = ["```mermaid", "flowchart TD"]
    for scene in scenes:
        shape = ("([", "])") if scene.get("next_scene") or scene["action"] == "chained" else ("[", "]")
        lines.append(f"  {scene['id']}{shape[0]}{quote(TITLES.get(scene['id'], scene['id']))}{shape[1]}")
    for scene in scenes:
        for other in ([scene["next_scene"]] if scene.get("next_scene") else []):
            lines.append(f"  {scene['id']} ==> {other}")
        before = [condition for condition in scene.get("when", []) if condition["type"] in ("read", "passed") and condition.get("is", True)]
        needs = [describe(condition) for condition in scene.get("when", []) if condition["type"] in ("relation", "setback", "signed", "rival") and condition.get("is", True)]
        if not before and scene["action"] in ("talk", "audition", "invite") and any(condition["type"] in ("mark", "signed") and condition.get("is", True) for condition in scene.get("when", [])):
            origin = {"talked": f"{artist}_again", "auditioned": f"{artist}_review", "met": f"{artist}_first"}
            before = [{"scene": origin.get(condition.get("mark"), f"{artist}_signed")} for condition in scene["when"] if condition["type"] in ("mark", "signed") and condition.get("is", True)][:1]
        for condition in before:
            source = condition.get("scene") or SCENE_IDS[condition["node"]]
            if source != scene["id"]:
                label = f"|{quote('、'.join(needs))}|" if needs else ""
                lines.append(f"  {source} -->{label} {scene['id']}")
    return lines + ["```", ""]


def branches(scene: dict) -> list[str]:
    """一段劇情內的選擇與會合。連續的台詞合併成一格。"""
    nodes = scene["nodes"]
    index = {node["id"]: position for position, node in enumerate(nodes)}
    starts = {nodes[0]["id"]}
    for position, node in enumerate(nodes):
        for target in [node, *node.get("choices", [])]:
            if "next" in target:
                starts.add(target["next"])
        if ("next" in node or "exit" in node or "choices" in node) and position + 1 < len(nodes):
            starts.add(nodes[position + 1]["id"])
    lines = ["```mermaid", "flowchart LR"]
    for start in [node["id"] for node in nodes if node["id"] in starts]:
        position = index[start]
        while True:
            node = nodes[position]
            following = nodes[position + 1]["id"] if position + 1 < len(nodes) else ""
            if "choices" in node or "next" in node or "exit" in node or not following or following in starts:
                break
            position += 1
        head = shorten(nodes[index[start]]["text"])
        if "choices" in node and node["id"] != start:
            head += "<br/>⋯<br/>" + shorten(node["text"])
        lines.append(f"  {start}[{quote(head)}]")
        if "choices" in node:
            for choice in node["choices"]:
                goal = choice.get("next") or (node.get("next") if not choice.get("exit") else "") or f"exit_{choice.get('exit') or 'end'}"
                lines.append(f"  {start} -->|{quote(choice['label'])}| {goal}")
        elif node.get("next") or (following and "exit" not in node):
            lines.append(f"  {start} --> {node.get('next') or following}")
    return lines + ["```", ""]


TITLES = json.loads((ROOT / "docs/story_titles.json").read_text())
SCENE_OF = {node["id"]: f"{TITLES[scene['id']]}（{scene['id']}）" for scene in story["scenes"] for node in scene["nodes"]}
SCENE_IDS = {node["id"]: scene["id"] for scene in story["scenes"] for node in scene["nodes"]}


def count(artist: str) -> str:
    scenes = [scene for scene in story["scenes"] if scene["artist"] == artist]
    nodes = [node for scene in scenes for node in scene["nodes"]]
    questions = [node for node in nodes if "choices" in node]
    effective = [node for node in questions if any(choice.get("effects") for choice in node["choices"])]
    options = sum(len(node["choices"]) for node in effective)
    return f"|{NAMES[artist]}|{len(scenes)}|{len(nodes)}|{len(questions)}|{len(effective)}|{options}|{sum(len(node['text']) for node in nodes)}|"


script_lines = ["# 完整劇本", "", "由 `tools/build_story_script.py` 依 `data/story.json` 產生，請修改 JSON 而不是這份文件。",
    "灰底與〔〕內的文字只給審稿者看，遊戲內不會顯示。", "",
    "|角色|段落|對話節點|選擇|有影響的選擇|有影響的選項|總字數|", "|---|---|---|---|---|---|---|", *map(count, NAMES), ""]
flow_lines = ["# 劇情分支流程圖", "", "由 `tools/build_story_script.py` 依 `data/story.json` 產生，請修改 JSON 而不是這份文件。",
    "圓角方塊是緊接著播放的段落。箭頭上的文字是額外條件或玩家的選擇。沒有寫條件的每日段落，會在前一段看完後的下一天出現。", ""]
for artist in NAMES:
    script_lines += [f"# {NAMES[artist]}", ""]
    flow_lines += [f"## {NAMES[artist]}：章節", "", *chapters(artist)]
    for scene in story["scenes"]:
        if scene["artist"] == artist:
            script_lines += [line.replace(f"## {scene['id']}", f"## {TITLES[scene['id']]}（{scene['id']}）") if line.startswith("## ") else line for line in script(scene)]
            if any("choices" in node for node in scene["nodes"]):
                flow_lines += [f"### {TITLES[scene['id']]}（{scene['id']}）", "", *branches(scene)]
stale = []
for name, lines in (("STORY_SCRIPT.md", script_lines), ("STORY_FLOW.md", flow_lines)):
    text = "\n".join(lines).rstrip() + "\n"
    path = ROOT / "docs" / name
    if "--check" not in sys.argv:
        path.write_text(text)
    elif not path.exists() or path.read_text() != text:
        stale.append(name)
if stale:
    sys.exit(f"文件與劇情不一致，請重新執行 tools/build_story_script.py：{'、'.join(stale)}")
