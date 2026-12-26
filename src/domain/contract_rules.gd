class_name ContractRules
extends RefCounted
## 合約談判的純規則。沒有亂數，相同的狀態與提案一定得到相同的回應。

## 分成的調整單位。
const STEP: int = 5
## 要求超出上限時失去的耐心。離譜的要求算兩次。
const STRAIN: Dictionary[ContractTalks.Kind, int] = {
	ContractTalks.Kind.COUNTERED: 1,
	ContractTalks.Kind.HELD: 1,
	ContractTalks.Kind.STRAINED: 2,
}


## 八種合法分成之一。
static func is_share(people: People, share: int) -> bool:
	return share != People.REFUSED and people.bands.any(func(band: People.Band) -> bool: return band.company_share == share)


static func lowest_share(people: People) -> int:
	return people.bands.filter(func(band: People.Band) -> bool: return band.company_share != People.REFUSED)[-1].company_share


static func highest_share(people: People) -> int:
	return people.bands[0].company_share


## 一開始的報價。低於願意接受的上限，差距依個性與目前的關係而定，因此留有談判空間。
static func opening(people: People, artist_id: String, state: RelationshipState) -> int:
	var style: People.TalkStyle = people.persons[artist_id].talk_style
	var score: int = RelationshipRules.score(people, state)
	var top: int = People.AXIS_MAX
	for band: People.Band in people.bands:
		if score >= band.score:
			@warning_ignore("integer_division")
			var step: int = (top - score) * style.gaps.size() / (top - band.score + 1)
			if state.value(style.open_axis) < style.open_until:
				step = style.gaps.size() - 1
			return clampi(band.company_share - style.gaps[step], lowest_share(people), band.company_share)
		top = band.score - 1
	return lowest_share(people)


## 關係變差而必須收回條件時的分成。留一點距離，才不會直接說出現在的上限。
static func lowered(people: People, ceiling: int) -> int:
	return clampi(ceiling - STEP, lowest_share(people), ceiling)


## 還能提出幾次更高的分成。破裂後重新接觸，只會多一次機會，而且每輪只有一次。
static func counters_left(people: People, talks: ContractTalks) -> int:
	var left: int = 0
	var had_second_chance: bool = false
	var is_broken: bool = false
	for move: ContractTalks.Move in talks.this_round():
		match move.kind:
			ContractTalks.Kind.OPENED:
				left = people.max_counters
			ContractTalks.Kind.BROKE:
				left = 0
				is_broken = true
			ContractTalks.Kind.REOPENED:
				if is_broken and not had_second_chance:
					left = people.second_chance
					had_second_chance = true
				is_broken = false
			_:
				if move.kind in ContractTalks.REPLIES and move.kind != ContractTalks.Kind.CONCEDED:
					left -= 1
	return maxi(left, 0)


## 這一輪累積失去的耐心。重新接觸後從頭算起。
static func strain(talks: ContractTalks) -> int:
	var total: int = 0
	for move: ContractTalks.Move in talks.this_round():
		if move.kind == ContractTalks.Kind.REOPENED:
			total = 0
		total += STRAIN.get(move.kind, 0)
	return total


## 對一個提案的回應。asked 必須是與目前條件不同的合法分成。has_plan 為玩家說明過培養方向。
static func respond(people: People, artist_id: String, talks: ContractTalks, ceiling: int, asked: int, has_plan: bool, day: int) -> ContractTalks.Move:
	var style: People.TalkStyle = people.persons[artist_id].talk_style
	var offer: int = talks.offer()
	if asked < offer:
		return ContractTalks.Move.new(day, ContractTalks.Kind.CONCEDED, asked, asked)
	if asked <= ceiling:
		if asked - offer > STEP and not has_plan:
			return ContractTalks.Move.new(day, ContractTalks.Kind.ASKED_WHY, offer + STEP, asked)
		return ContractTalks.Move.new(day, ContractTalks.Kind.ACCEPTED, asked, asked)
	var kind: ContractTalks.Kind = ContractTalks.Kind.HELD
	if asked - ceiling >= style.greedy_over:
		kind = ContractTalks.Kind.STRAINED
	elif offer < ceiling:
		kind = ContractTalks.Kind.COUNTERED
	if strain(talks) + STRAIN[kind] >= people.patience:
		return ContractTalks.Move.new(day, ContractTalks.Kind.BROKE, offer, asked)
	return ContractTalks.Move.new(day, kind, mini(offer + style.meet_step, ceiling) if kind == ContractTalks.Kind.COUNTERED else offer, asked)


## 目前的工作排到每週上限時，公司一週最多能分到多少。沒有次數限制的工作以整週的格數計算。
static func best_weekly_income(catalog: Catalog, share: int) -> int:
	var best: int = 0
	for action: Catalog.Action in catalog.actions.values():
		if action.gross > 0 and not action.event_only:
			best += RevenueShare.company_part(action.gross, share) * (action.weekly_limit if action.weekly_limit > 0 else WeekPlan.SLOT_COUNT)
	return best


## 就算把工作排滿，公司分到的錢也付不出每週租金。
static func cannot_cover_rent(catalog: Catalog, share: int) -> bool:
	return best_weekly_income(catalog, share) < catalog.rent
