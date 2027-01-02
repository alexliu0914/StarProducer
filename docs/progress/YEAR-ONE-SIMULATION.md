# 52 週規劃的模擬證據
2026-12-31。[YEAR_ONE_PLAN](../YEAR_ONE_PLAN.md) 引用的實測，記錄方法、參數、重現方式與限制。**只有文件**：腳本以文字保存在本頁，沒有加入 `tools/`，也不會打包進遊戲。
## 可以重現的程度
|項目|重現程度|說明|
|---|---|---|
|27,000 局全年平衡模擬|**已完整重現**|原本的腳本檔案在量測後刪除，之後由同一次工作的紀錄取回全文。以 main `07b028b` 的規則重跑全部 27,000 局，三份彙總與第一次的輸出逐行相同|
|52 週的存檔大小與時間|可以重跑，數字不會完全相同|正式工具 `tools/bench_saves.gd` 已包含第 52 週。時間受電腦忙碌程度影響，大小固定。文中「6 打工、9 堂課」的組合使用暫存腳本，**沒有保存**|
|寫死 4 週的測試，22 項|可以重跑|在副本把 `data/opening.json` 的 `final_week` 改為 52，再執行受影響的測試檔。每個檔案要使用各自的 `XDG_DATA_HOME`，共用時會互相干擾而多出失敗|
|每週的點擊次數|**只能依公式核對**|計數用的暫存測試沒有保存。公式：3 × 活動種類 ＋ 填入格數 ＋ 1 ＋ 3，以現在的畫面逐週核對過。全年數字由公式與假設計算|
|臉部偏移的檢查|**不能直接重跑**|暫存程式沒有保存。方法、範圍與結果寫在 [EXPRESSION_SHARING_PLAN](../EXPRESSION_SHARING_PLAN.md)，美術工作線進行研究時要重新實作並重新量測|
|劇情的字數與節點|可以重跑|直接統計 `data/story.json`。各版本的場景數量是假設|
## 平衡模擬
### 基準與參數
|項目|內容|
|---|---|
|第一次執行|本 PR 的分支，規則等同 main `3b38334`|
|重跑|main `07b028b`。兩者之間 `data/` 沒有改變，`src/domain` 只新增預覽相關的函式|
|引擎|Godot 4.7.2.stable.official.ed1daf0bf，Linux，無畫面|
|規則|正式的 `GameSession` 與 `WeekRules`，只在記憶體把 `final_week` 改為 52|
|藝人|`mu`、`yuan`|
|種子|1 到 300，每位藝人各 300 局，潛力與天賦由正式的規則產生|
|公司分成|50%、70%、85%|
|局數|15 種策略 × 2 位 × 3 種分成 × 300 個種子 ＝ 27,000|
|結果的 SHA-256|15 個結果檔依檔名順序接起來：`8c701459f39fde6ce8fb577cf41c84f1d1706135a8e5c9c40cc62ce1f9123241`|
### 策略
「自動」使用 `tests/support/training_lab.gd` 的排程：疲勞達 50 先休息，至少保留 16,000 元，付不起高階課就改上基礎課。「固定」每週填入相同的格子，不看疲勞與資金。打工每週最多 6 格。

|代號|方式|每週打工|每週課程|選課|YEAR_ONE_PLAN 的稱呼|
|---|---|---:|---:|---|---|
|`std2b`|自動|6|2|主能力，基礎|標準|
|`main2h`|自動|6|2|主能力，可上的最高等級|6 打工、2 最高課|
|`main3h`|自動|6|3|主能力，最高|專精|
|`pair6h`|自動|6|6|兩項招牌能力，最高||
|`all6h`|自動|6|6|六項能力各一，最高|六項平均|
|`seq3h`|自動|6|3|一項練滿再換下一項||
|`max9h`|自動|6|9|同時三項||
|`shift4main3h`|自動|4|3|主能力，最高||
|`shift2pair6h`|自動|2|6|兩項招牌能力，最高|2 打工、6 堂高階課|
|`fix2b`|固定|6|2|主能力，基礎|重複同一週|
|`fix3b`|固定|6|3|主能力，基礎|重複同一週|
|`fix3h`|固定|6|3|主能力，最高|重複同一週|
|`fix4s2b`|固定|4|2|主能力，基礎|重複同一週|
|`fix6h`|固定|6|6|兩項招牌能力，最高|明顯超支|
|`fix15h`|固定|6|15|五項能力，最高|明顯超支|
### 結果摘要
|項目|結果|
|---|---|
|`fix2b`、`fix3b`、`fix3h`、`fix4s2b`|各 1,800 局，都沒有破產|
|主能力到 600，中位數，分成 70%|標準第 13 週，2 最高課第 10 週，專精第 7 週，六項平均第 20 週|
|主能力到 850，同上|標準第 40 週，2 最高課第 23 週，專精第 15 週，六項平均 84% 整年到不了|
|專精練滿|中位數第 25 週，江沐禾第 25 週、許知遠第 26 週|
|標準玩法的年底現金，中位數|50% 為 268,000 元，70% 為 580,000 元，85% 為 814,000 元|
|破產|`shift2pair6h` 在 50% 與 70% 全部破產（第 10～11 週、第 21～23 週），85% 沒有。`fix6h` 與 `fix15h` 全部破產（第 8～20 週、第 6～20 週）。其他策略沒有破產|

70% 的標準玩法年底現金與 [ECONOMY_LONG_TERM](../ECONOMY_LONG_TERM.md) 相同，兩份程式各自獨立。
### 限制
* **只有打工收入。** 徵選、通告、演出、人氣、對手與事件都還沒有實作，因此不能用來判斷首發的平衡，只能看出現在的規則缺什麼。
* 排程由程式決定，不會犯錯，也不代表真正的玩家。
* 只有江沐禾與許知遠。唐心妍與周以辰沒有能力範圍，結果未知。
* 「重複同一週是最佳策略」**沒有被證實**，只證實它安全。加入機會之後才能比較。
* 文中徵選收入照抄 13 次的影響是計算，不是模擬。
* 規則或資料改變之後，結果與上面的 SHA-256 都會不同。
### 重現方式
在版本庫的**暫存副本**執行，不要加入正式的 `tools/`。三個行程同時執行約 4 分鐘。
```bash
git clone . /tmp/year && cd /tmp/year && ln -s "$OLDPWD/.toolchain" .toolchain
# 把下方的 year.gd 存為 tools/year.gd，三個 Python 檔存到 /tmp/year
.toolchain/godot-4.7.2-stable/godot --headless --import     # 第一次匯入可能中斷，再執行一次即可
mkdir -p out
printf '%s\n' std2b main3h pair6h all6h max9h seq3h main2h fix2b fix3b fix3h fix6h fix15h fix4s2b shift4main3h shift2pair6h |
  xargs -P 3 -I{} sh -c 'XDG_DATA_HOME=/tmp/year/xdg_{} .toolchain/godot-4.7.2-stable/godot --headless --path . \
    --script res://tools/year.gd -- "$PWD/out/o_{}.csv" 1 301 {} 50,70,85'
cat $(ls out/o_*.csv | sort) | sha256sum
python3 an.py out && python3 an2.py out && python3 an3.py out
```
素材沒有匯入完成時，會出現找不到字型的訊息，不影響規則的計算。
<details><summary>year.gd，模擬</summary>

```gdscript
extends SceneTree
# args: out.csv from to plans(comma) shares(comma)
const ORDER := {"mu": ["sing","create","charm","speech","dance","act"], "yuan": ["act","speech","charm","create","dance","sing"]}
# name: [fixed?, shifts, lessons, pick(0 basic 1 high), mode, careful]
const PLANS := {
 "std2b": [false,6,2,0,"main",true],
 "main2h": [false,6,2,1,"main",true],
 "main3h": [false,6,3,1,"main",true],
 "pair6h": [false,6,6,1,"core",true],
 "all6h": [false,6,6,1,"all",true],
 "seq3h": [false,6,3,1,"seq1",true],
 "max9h": [false,6,9,1,"seq3",true],
 "shift4main3h": [false,4,3,1,"main",true],
 "shift2pair6h": [false,2,6,1,"core",true],
 "fix2b": [true,6,2,0,"main",false],
 "fix3b": [true,6,3,0,"main",false],
 "fix3h": [true,6,3,1,"main",false],
 "fix6h": [true,6,6,1,"core",false],
 "fix15h": [true,6,15,1,"five",false],
 "fix4s2b": [true,4,2,0,"main",false],
}
var lab := TrainingLab.new()
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var f := FileAccess.open(a[0], FileAccess.WRITE)
	lab.catalog.final_week = 52
	for plan: String in a[3].split(","):
		for id: String in ["mu","yuan"]:
			for share: String in a[4].split(","):
				for s: int in range(int(a[1]), int(a[2])):
					f.store_line(JSON.stringify(one(plan, id, int(share), s)))
	f.close()
	quit()
func one(plan: String, id: String, share: int, s: int) -> Dictionary:
	var p: Array = PLANS[plan]
	var g := GameSession.new_game(lab.catalog, s)
	Scout.sign(g, id, share)
	assert(g.state.artist != null)
	var caps: Dictionary = g.state.candidates[id].potential.caps
	var main: String = TrainingLab.MAIN[id]
	var o := {"p":plan,"a":id,"s":share,"seed":s,"contract":g.state.artist.contract.company_share,"start":g.state.artist.abilities.duplicate(),"caps":caps.duplicate(),"m":[],"cash":[],"sum":[],"fee":[],"fend":[],"fmax":[],"rest":[],"lessons":[],"ex":0,"nc":0,"capd":0,"lim":0,"tired":0,"bank":0,"bad":0,"sec":[],"cheap":[]}
	var setup := TrainingLab.Setup.new()
	setup.artist = id; setup.share = share; setup.shifts = p[1]; setup.lessons = p[2]; setup.pick = p[3]; setup.is_careful = p[5]; setup.weeks = 52
	while g.state.phase != GameState.Phase.FINISHED:
		var ab: Dictionary = g.state.artist.abilities
		var open: Array = ORDER[id].filter(func(x: String) -> bool: return ab[x] < caps[x])
		var t: Array = {"main":[main],"core":TrainingLab.PAIR[id],"all":Abilities.IDS,"seq1":open.slice(0,1),"seq3":open.slice(0,3),"five":ORDER[id].slice(0,5)}[p[4]]
		if t.is_empty(): t = [main]
		setup.targets.assign(t)
		if p[0]:
			var slots: Array = [1,4,7,10,13,16] if p[2] <= 6 else [1,2,4,5,7,8,10,11,13,14,16,17,18,19,20]
			for i: int in p[1]: g.set_slot(i*3,"shift")
			for i: int in p[2]:
				var tg: String = t[i % t.size()]
				g.set_slot(slots[i], lab.best(tg, ab[tg], p[3], 0, TrainingLab.UNLIMITED).id)
		else:
			lab._plan(g, setup, null, 0)
		if g.commit_week(g.state.plan) != GameSession.Outcome.OK: o.bad += 1; break
		var w: int = g.state.week
		var fee := 0; var fm := 0; var r := 0; var n := 0; var cheap := 0
		for e: LedgerEntry in g.state.ledger[w]:
			if e.reason == LedgerEntry.Reason.RENT: continue
			fm = maxi(fm, e.fatigue_after)
			if e.stat:
				n += 1; fee += e.expense; o.tired += int(e.condition < 100)
				if p[3] == 1 and e.expense < lab.best(e.stat, e.ability_before, 1, 0, TrainingLab.UNLIMITED).cost: cheap += 1
			if e.action_id == "rest": r += 1
			match e.reason:
				LedgerEntry.Reason.EXHAUSTED: o.ex += 1
				LedgerEntry.Reason.NO_CASH: o.nc += 1
				LedgerEntry.Reason.CAPPED: o.capd += 1
				LedgerEntry.Reason.WEEKLY_LIMIT: o.lim += 1
		o.m.append(g.state.artist.abilities[main]); o.sec.append(g.state.artist.abilities[TrainingLab.PAIR[id][1]])
		var sum := 0
		for x: String in Abilities.IDS: sum += g.state.artist.abilities[x]
		o.sum.append(sum); o.cash.append(g.state.cash); o.fee.append(fee); o.fend.append(g.state.artist.fatigue); o.fmax.append(fm); o.rest.append(r); o.lessons.append(n); o.cheap.append(cheap)
		if g.is_bankrupt(): o.bank = w
		g.close_report()
		g.state.ledger.erase(w)
	return o
```

</details>
<details><summary>an.py，到達週次、現金、破產、疲勞</summary>

```python
import json,sys,glob
from statistics import median
def q(v,p):
    v=sorted(v);return v[min(len(v)-1,int(p*len(v)))]
R=[json.loads(l) for f in glob.glob(sys.argv[1]+'/o_*.csv') for l in open(f)]
G={}
for r in R:G.setdefault((r['p'],r['a'],r['s']),[]).append(r)
def reach(r,g):
    return next((i+1 for i,v in enumerate(r['m']) if v>=g),99)
def capw(r):
    c=r['caps']['sing' if r['a']=='mu' else 'act'];return reach(r,c)
def free(r):
    # first week after which remaining fees+rent payable with no more income
    n=len(r['cash'])
    if r['bank']:return 99
    need=0;w=99
    for i in range(n-1,-1,-1):
        if r['cash'][i]>=need:w=i+1
        else:break
        need+=r['fee'][i]+8000
    return w
f=lambda x:'--' if x==99 else str(x)
def t(v):return '/'.join(f(q(v,p)) for p in(.1,.5,.9))
print('p10/50/90; -- not reached | main weeks 400 550 600 700 850 cap | main12 26 52 | cash 12 26 52 med | bank%,med wk | ex nc cap lim per run | tired | rest/wk | fmax | free wk | sum52 | sec52')
for k,v in sorted(G.items()):
    n=len(v);b=[r['bank'] for r in v if r['bank']];ok=[r for r in v if not r['bank']]
    at=lambda s,w:(int(median(r[s][w-1] for r in v if len(r[s])>=w)) if any(len(r[s])>=w for r in v) else None)
    print(k,n,'|',*[t([reach(r,g) for r in v]) for g in(400,550,600,700,850)],t([capw(r) for r in v]),'|',at('m',12),at('m',26),at('m',52),'|',at('cash',12),at('cash',26),at('cash',52),'min',min(min(r['cash']) for r in v),'| bank %.0f%% %s'%(100*len(b)/n,(min(b),median(b),max(b)) if b else ''),'|',*['%.1f'%(sum(r[x] for r in v)/n) for x in('ex','nc','capd','lim','tired')],'| rest %.1f fmax %d'%(sum(map(lambda r:sum(r['rest'])/len(r['rest']),v))/n,max(max(r['fmax']) for r in v)),'| free',t([free(r) for r in v]),'|',at('sum',52),at('sec',52),'cheap %.1f bad %d'%(sum(sum(r['cheap']) for r in v)/n,sum(r['bad'] for r in v)))
```

</details>
<details><summary>an2.py，每週成長與門檻落在哪些週次，分成 70%</summary>

```python
import json,glob,sys
from statistics import median
R=[json.loads(l) for f in glob.glob(sys.argv[1]+'/o_*.csv') for l in open(f)]
def reach(v,g):return next((i+1 for i,x in enumerate(v) if x>=g),99)
P=['std2b','main2h','main3h','pair6h','all6h','max9h','seq3h']
S=[r for r in R if r['s']==70]
print('== share70 both artists: % of runs first reaching X in wk8-16 / before8 / never;  36-48 / before36 / never')
for p in P:
    v=[r for r in S if r['p']==p]
    if not v: continue
    n=len(v)
    print(p,n)
    for g in (500,525,550,575,600,650,700,750,800,850,875,900,920,950):
        w=[reach(r['m'],g) for r in v]
        pc=lambda c:'%3.0f'%(100*sum(map(c,w))/n)
        print('  ',g,'med',median(w),'|8-16',pc(lambda x:8<=x<=16),'<8',pc(lambda x:x<8),'|36-48',pc(lambda x:36<=x<=48),'<36',pc(lambda x:x<36),'never',pc(lambda x:x==99))
    # gains
    gain=[median([ (r['m'][i]-(r['m'][i-1] if i else r['start']['sing' if r['a']=='mu' else 'act'])) for r in v if len(r['m'])>i]) for i in range(52)]
    print('   median weekly gain wk1..52',[int(x) for x in gain])
    for th in (4,8):print('   last week with gain>%d per run p10/50/90'%th,sorted([max([i+1 for i in range(len(r['m'])) if r['m'][i]-(r['m'][i-1] if i else 320)>th] or [0]) for r in v])[n//10::int(n*.4)][:3])
    q=[sorted(r['m'][w-1] for r in v if len(r['m'])>=w) for w in(2,4,8,12,16,26,36,48,52)]
    print('   main at 2 4 8 12 16 26 36 48 52 p10/50/90',['%d/%d/%d'%(x[len(x)//10],x[len(x)//2],x[int(len(x)*.9)]) for x in q])
    a=[100*sum(r['m'][w-1]+30-(r['fend'][w-1]//2)>riv for r in v if len(r['m'])>=w)/n for w,riv in((2,380),(4,440),(6,440),(8,440))]
    print('   win% (2 rehearsals) wk2@380 wk4@440 wk6@440 wk8@440',['%.0f'%x for x in a])
    # when sum/secondary
    print('   second ability wk12/26/52 med',[int(median(r['sec'][w-1] for r in v if len(r['sec'])>=w)) for w in(12,26,52)],'n abilities>=600 @26,52')
```

</details>
<details><summary>an3.py，多項能力組合的條件</summary>

```python
import json,glob,sys
R=[json.loads(l) for f in glob.glob(sys.argv[1]+'/o_*.csv') for l in open(f)]
q=lambda v,p:sorted(v)[min(len(v)-1,int(p*len(v)))]
def first(r,c):
    return next((i+1 for i in range(len(r['m'])) if c(r['m'][i],r['sec'][i],r['sum'][i])),99)
C={'L3 main>=600':lambda m,s,t:m>=600,'L3 main>=650':lambda m,s,t:m>=650,'L3 main600+sum1800':lambda m,s,t:m>=600 and t>=1800,
'L5 main>=850':lambda m,s,t:m>=850,'L5 main850+sec600':lambda m,s,t:m>=850 and s>=600,'L5 main850+sec700':lambda m,s,t:m>=850 and s>=700,'L5 main850+sum2600':lambda m,s,t:m>=850 and t>=2600,'L5 main850+sum3000':lambda m,s,t:m>=850 and t>=3000,'L5 main900':lambda m,s,t:m>=900}
for n,c in C.items():
  print(n)
  for p in ('std2b','main2h','main3h','pair6h','seq3h','max9h','all6h'):
    o=[]
    for s in(50,70,85):
      w=[first(r,c) for r in R if r['p']==p and r['s']==s]
      o.append('/'.join('--' if q(w,x)==99 else str(q(w,x)) for x in(.1,.5,.9))+' never%.0f%%'%(100*w.count(99)/len(w)))
    print('  ',p,' | '.join(o))
for a in('mu','yuan'):
  v=[r for r in R if r['p']=='std2b' and r['a']==a and r['s']==70]
  print(a,'cap<900: %.1f%%'%(100*sum(r['caps']['sing' if a=='mu' else 'act']<900 for r in v)/len(v)))
b={}
for r in R:
  if r['p'].startswith('fix'):b.setdefault((r['p'],r['s']),[]).append(r['bank'])
print({k:(sum(x>0 for x in v),len(v)) for k,v in b.items()})
```

</details>

腳本是當時的量測程式，照原樣保存，只修正了型別標示與輸入路徑，沒有整理成正式工具。
