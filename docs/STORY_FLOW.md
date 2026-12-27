# 劇情分支流程圖

由 `tools/build_story_script.py` 依 `data/story.json` 產生，請修改 JSON 而不是這份文件。
圓角方塊是緊接著播放的段落。箭頭上的文字是額外條件或玩家的選擇。沒有寫條件的每日段落，會在前一段看完後的下一天出現。

## 江沐禾：章節

```mermaid
flowchart TD
  mu_first["初次相遇"]
  mu_rival_first["第一次見面就是對手"]
  mu_rival["對手的藝人"]
  mu_partner["旗下藝人的閒聊"]
  mu_repair["修復"]
  mu_repair_again["再一次修復"]
  mu_repair_late["最後一次修復"]
  mu_repair_last["不必再道歉"]
  mu_again["再訪"]
  mu_company(["公司的事"])
  mu_offer(["隱藏故事：五萬元"])
  mu_rumor["衝突：流言"]
  mu_record(["主動邀約：去你的工作室"])
  mu_studio(["隱藏故事：在工作室錄音"])
  mu_stop["隱藏故事：公車站與歌名"]
  mu_interview["換她面試你"]
  mu_shut["還不想說"]
  mu_start_over["重新來過"]
  mu_idle_rain["閒聊：雨天"]
  mu_idle_late["閒聊：錄音之後"]
  mu_idle["平常的閒聊"]
  mu_observe_rain["觀察：雨天"]
  mu_observe_late["觀察：錄音之後"]
  mu_observe["觀察"]
  mu_observe_far["觀察：遠處的婦人"]
  mu_observe_again["平常的觀察"]
  mu_audition(["試演"])
  mu_review(["試演評價"])
  mu_talks_closed["談判：當天不再談"]
  mu_talks_broke["談判：破裂後重新接觸"]
  mu_talks_ended["談判：結束後重新提起"]
  mu_talks_resume["談判：接著上次談"]
  mu_pitch(["提出邀請"])
  mu_invite["簽約邀請"]
  mu_signed["簽約成功"]
  mu_refuse["暫時拒絕簽約"]
  mu_terms["談判：開出條件"]
  mu_terms_again["談判：重新開價"]
  mu_worry_song["顧慮：歌賣不出去"]
  mu_worry_share["顧慮：學費與進度"]
  mu_worry_credit["顧慮：作者的名字"]
  mu_worry_time["顧慮：咖啡店的工作"]
  mu_worry_more["顧慮：都問完了"]
  mu_plan_shape["方向：哪一種歌手"]
  mu_plan_stage["方向：第一場演出"]
  mu_plan_money["方向：多拿的那一份"]
  mu_plan_more["方向：都說完了"]
  mu_yes_top["回應：同意 85%"]
  mu_yes_high["回應：同意 75%～80%"]
  mu_yes_mid["回應：同意 65%～70%"]
  mu_yes_again["回應：再次同意提高"]
  mu_why_again["回應：再次問原因"]
  mu_meet_again["回應：再次折衷"]
  mu_no_again["回應：再次拒絕"]
  mu_less_again["回應：再次讓利"]
  mu_yes_warm["回應：同意提高（熟悉）"]
  mu_yes_cold["回應：同意提高（冷淡）"]
  mu_yes["回應：同意提高"]
  mu_why["回應：先問原因"]
  mu_meet_warm["回應：提出折衷（熟悉）"]
  mu_meet_cold["回應：提出折衷（冷淡）"]
  mu_meet["回應：提出折衷"]
  mu_no_warm["回應：拒絕提高（熟悉）"]
  mu_no["回應：拒絕提高"]
  mu_hurt["回應：不高興"]
  mu_break["回應：談判破裂"]
  mu_less["回應：對方讓利"]
  mu_pause["談判：暫緩"]
  mu_stop_talks["談判：玩家結束"]
  mu_signed -->|"已簽下江沐禾"| mu_partner
  mu_again -->|"有未修復的失望"| mu_repair
  mu_repair -->|"有未修復的失望"| mu_repair_again
  mu_repair_again -->|"有未修復的失望"| mu_repair_late
  mu_repair_late -->|"有未修復的失望"| mu_repair_last
  mu_first --> mu_again
  mu_company ==> mu_offer
  mu_again -->|"信任達 64"| mu_company
  mu_again --> mu_rumor
  mu_record ==> mu_studio
  mu_rumor -->|"信任達 64"| mu_record
  mu_studio -->|"信任達 76"| mu_stop
  mu_rumor --> mu_interview
  mu_again --> mu_shut
  mu_offer --> mu_idle_rain
  mu_studio --> mu_idle_late
  mu_offer --> mu_observe_rain
  mu_studio --> mu_observe_late
  mu_observe --> mu_observe_far
  mu_audition ==> mu_review
  mu_again --> mu_audition
  mu_pitch ==> mu_invite
  mu_review --> mu_pitch
  mu_review --> mu_invite
  mu_plan_shape --> mu_plan_money
  mu_plan_stage --> mu_plan_money
```

### 初次相遇（mu_first）

```mermaid
flowchart LR
  mu_first_open1["最後一個和弦落下，河堤上的人慢…<br/>⋯<br/>該不會是附近住戶吧？太吵的話，…"]
  mu_first_open1 -->|"我是特地留下來聽妳唱完的。"| mu_first_stay1
  mu_first_open1 -->|"最後那首歌，是妳自己寫的嗎？"| mu_first_song1
  mu_first_open1 -->|"妳唱得很好。要不要簽我們公司？"| mu_first_scout1
  mu_first_open1 -->|"妳在這裡唱一晚，能賺多少？"| mu_first_money1
  mu_first_stay1["……全部？<br/>⋯<br/>中間有一首我忘詞，直接用哼的混…"]
  mu_first_stay1 -->|"在。我還以為那段本來就是用哼的。"| mu_first_hum1
  mu_first_stay1 -->|"在。妳後來把整段都放慢了。"| mu_first_slow1
  mu_first_hum1["你這個人，稱讚人的方式好怪。"]
  mu_first_hum1 --> mu_first_wrap1
  mu_first_slow1["……你聽出來了。"]
  mu_first_slow1 --> mu_first_wrap1
  mu_first_song1["……你怎麼知道？<br/>⋯<br/>……你不要跟點歌的那位講喔。"]
  mu_first_song1 -->|"好，不講。……妳說還沒寫完？"| mu_first_part1
  mu_first_song1 -->|"這首歌，有給公司聽過嗎？"| mu_first_company1
  mu_first_song1 -->|"不講。歌也不急，寫完再說。"| mu_first_wait1
  mu_first_part1["最後一段。寫到末班車那裡，我就…"]
  mu_first_part1 --> mu_first_wrap1
  mu_first_company1["……有。一次。"]
  mu_first_company1 --> mu_first_wrap1
  mu_first_wait1["通常這時候，大家都會說「我幫妳…"]
  mu_first_wait1 --> mu_first_wrap1
  mu_first_scout1["……你們現在都這麼直接喔？<br/>⋯<br/>你們公司……應該沒有這種規定吧？"]
  mu_first_scout1 -->|"沒有。公司剛開，連我的椅子都是二手的。"| mu_first_small1
  mu_first_scout1 -->|"三萬八？我們收三萬九，附便當。"| mu_first_bento1
  mu_first_scout1 -->|"沒有。公司先放一邊，我是聽完歌才問的。"| mu_first_later1
  mu_first_small1["她愣了一下，眼睛往你手上那疊名…"]
  mu_first_small1 --> mu_first_wrap1
  mu_first_bento1["她沒有笑。過了三秒，你才發現她…<br/>⋯<br/>……我那時候差一點就去繳了。所…"]
  mu_first_bento1 -->|"對不起。這件事不該拿來開玩笑。"| mu_first_sorry1
  mu_first_bento1 -->|"開玩笑的啦，我們又不是那種公司。"| mu_first_relax1
  mu_first_sorry1["……嗯。"]
  mu_first_sorry1 --> mu_first_wrap1
  mu_first_relax1["我知道是開玩笑。"]
  mu_first_relax1 --> mu_first_wrap1
  mu_first_later1["真的？那最後一首，我哪裡唱錯了？"]
  mu_first_later1 --> mu_first_wrap1
  mu_first_money1["……啊？<br/>⋯<br/>你是好奇，還是在估價？"]
  mu_first_money1 -->|"估價。公司要先算過，才能幫妳排工作。"| mu_first_price1
  mu_first_money1 -->|"好奇。我公司剛開，也快要數零錢了。"| mu_first_same1
  mu_first_money1 -->|"抱歉，這樣問不好。我應該先問歌的。"| mu_first_redo1
  mu_first_price1["喔。"]
  mu_first_price1 --> mu_first_wrap1
  mu_first_same1["你也在數啊。"]
  mu_first_same1 --> mu_first_wrap1
  mu_first_redo1["……那你現在問。"]
  mu_first_redo1 --> mu_first_wrap1
  mu_first_wrap1["巡堤的阿伯騎腳踏車經過，按了兩…"]
```

### 修復（mu_repair）

```mermaid
flowchart LR
  mu_repair_almost_same["你走近的時候，她差一點就笑了。…<br/>⋯<br/>她看到你，點了一下頭，繼續唱。…"]
  mu_repair_almost_same -->|"站在最後面，把整場聽完。"| mu_repair_stay1
  mu_repair_almost_same -->|"等這首唱完，過去道歉。"| mu_repair_talk1
  mu_repair_almost_same -->|"買一包新的弦，放進吉他盒。"| mu_repair_gift1
  mu_repair_stay1["你站了一個多小時。最後一首唱完…<br/>⋯<br/>你今天，一句話都沒有講。"]
  mu_repair_stay1 -->|"我想講的是對不起，怕打斷妳。"| mu_repair_stay_sorry1
  mu_repair_stay1 -->|"今天只是來聽歌。"| mu_repair_stay_quiet1
  mu_repair_stay_sorry1["……那你等得滿久的。"]
  mu_repair_stay_sorry1 --> mu_repair_ending
  mu_repair_stay_quiet1["嗯。那有聽到就好。"]
  mu_repair_stay_quiet1 --> mu_repair_ending
  mu_repair_talk1["之前我講了不該講的話。對不起。"]
  mu_repair_talk1 --> mu_repair_ending
  mu_repair_gift1["她把弦拿出來看了看，走過來，放…<br/>⋯<br/>你想講什麼，用講的就好。"]
  mu_repair_gift1 -->|"對不起。我不知道怎麼開口。"| mu_repair_gift_sorry1
  mu_repair_gift1 -->|"我以為妳會喜歡。"| mu_repair_gift_why1
  mu_repair_gift_sorry1["你剛剛就開口了啊。也沒有很難吧。"]
  mu_repair_gift_sorry1 --> mu_repair_ending
  mu_repair_gift_why1["我喜歡的事，你應該有聽我講過。"]
  mu_repair_gift_why1 --> mu_repair_ending
  mu_repair_ending["我不是要你每次都講對。講錯了，…"]
```

### 再一次修復（mu_repair_again）

```mermaid
flowchart LR
  mu_repair_again_open["你又來了。這一次，她先把音箱關…"]
  mu_repair_again_open -->|"我想清楚了。那天是我不對，對不起。"| mu_repair_again_sorry1
  mu_repair_again_open -->|"我那天也有我的難處。"| mu_repair_again_reason1
  mu_repair_again_sorry1["……好。我收到了。"]
  mu_repair_again_sorry1 --> mu_repair_again_end
  mu_repair_again_reason1["有難處，跟把難處丟給別人，是兩…"]
  mu_repair_again_reason1 --> mu_repair_again_end
  mu_repair_again_end["音箱重新打開的時候，發出很小聲…"]
```

### 最後一次修復（mu_repair_late）

```mermaid
flowchart LR
  mu_repair_late_open["你今天走到一半，停下來站了很久。"]
  mu_repair_late_open -->|"因為我又說錯話了。對不起。"| mu_repair_late_sorry1
  mu_repair_late_open -->|"我在想，還是少講一點比較好。"| mu_repair_late_less1
  mu_repair_late_sorry1["你啊，每次都學得很慢。"]
  mu_repair_late_sorry1 --> mu_repair_late_seat
  mu_repair_late_seat["她把音箱往旁邊挪了一格，空出來…"]
  mu_repair_late_seat --> mu_repair_late_end
  mu_repair_late_less1["不要不講啦。講錯跟不講，我比較…"]
  mu_repair_late_less1 --> mu_repair_late_end
  mu_repair_late_end["橋上的車燈一台接一台過去，在水…"]
```

### 不必再道歉（mu_repair_last）

```mermaid
flowchart LR
  mu_repair_last_open["先說好。今天不用道歉，也不用解…"]
  mu_repair_last_open -->|"好。那我用做的，妳慢慢看。"| mu_repair_last_do1
  mu_repair_last_open -->|"可是我還是想說。對不起。"| mu_repair_last_still1
  mu_repair_last_do1["嗯。我會看。"]
  mu_repair_last_do1 --> mu_repair_last_end
  mu_repair_last_still1["……好啦。收到了。"]
  mu_repair_last_still1 --> mu_repair_last_end
  mu_repair_last_end["她把歌詞本翻到新的一頁，沒有再…"]
```

### 再訪（mu_again）

```mermaid
flowchart LR
  mu_again_open["她正在調音。看到你，手沒有停。<br/>⋯<br/>換我問你。你以前就是做這行的嗎？"]
  mu_again_open -->|"不是。以前幫別人跑腿，跑了六年。"| mu_again_errand1
  mu_again_open -->|"不是，第一次做。我常常不知道自己在幹嘛。"| mu_again_rookie1
  mu_again_open -->|"說來話長，先聊妳吧。"| mu_again_later1
  mu_again_errand1["六年？那你應該很會買便當。"]
  mu_again_errand1 --> mu_again_why
  mu_again_rookie1["你們公司的人都這麼老實嗎？"]
  mu_again_rookie1 --> mu_again_why
  mu_again_later1["你問我的時候，我可沒有說來話長。"]
  mu_again_later1 --> mu_again_why
  mu_again_why["那你晚上不回家，跑來這裡做什麼？"]
  mu_again_why -->|"工作室太安靜了，我會一直算錢。"| mu_again_quiet1
  mu_again_why -->|"我在找想簽的人。妳是其中一個。"| mu_again_scout1
  mu_again_why -->|"妳那首歌還差一點，我想聽到最後。"| mu_again_ending1
  mu_again_quiet1["我數零錢的時候也會這樣。越安靜…"]
  mu_again_quiet1 --> mu_again_kids
  mu_again_scout1["其中一個啊。"]
  mu_again_scout1 --> mu_again_kids
  mu_again_ending1["……你真的在等喔？"]
  mu_again_ending1 --> mu_again_kids
  mu_again_kids["遠處有媽媽喊小孩回家。她跟著轉…"]
  mu_again_kids -->|"妳家人知道妳在這裡唱嗎？"| mu_again_family1
  mu_again_kids -->|"妳晚餐吃了沒？"| mu_again_dinner1
  mu_again_kids -->|"下一首要唱什麼？"| mu_again_next1
  mu_again_family1["知道啊。<br/>⋯<br/>……這題我不想答。可以吧？"]
  mu_again_family1 -->|"可以。當我沒問。"| mu_again_ok1
  mu_again_family1 -->|"我只是想多了解妳。"| mu_again_push1
  mu_again_ok1["謝啦。那這題換我欠你。"]
  mu_again_ok1 --> mu_again_talked
  mu_again_push1["想了解我，可以從聽歌開始。"]
  mu_again_push1 --> mu_again_talked
  mu_again_dinner1["……這個時間，算晚餐嗎？我把它…"]
  mu_again_dinner1 --> mu_again_talked
  mu_again_next1["一首自己寫的。還沒有名字。"]
  mu_again_next1 --> mu_again_talked
  mu_again_talked["後半場比較多人點歌，我要收心了…"]
```

### 公司的事（mu_company）

```mermaid
flowchart LR
  mu_company_open1["剛下過雨。河堤上只剩你們兩個，…<br/>⋯<br/>如果有人很喜歡你寫的東西，可是…"]
  mu_company_open1 -->|"要看他為什麼想換。"| mu_company_why1
  mu_company_open1 -->|"不會。那他真的有喜歡嗎？"| mu_company_no1
  mu_company_open1 -->|"好記的名字，會有比較多人聽到。"| mu_company_sell1
  mu_company_why1["他說，原本的名字沒有人會去搜尋。"]
  mu_company_why1 --> mu_company_said
  mu_company_no1["……對吧。"]
  mu_company_no1 --> mu_company_said
  mu_company_sell1["他們也是這樣講的。連順序都一樣。"]
  mu_company_sell1 --> mu_company_said
  mu_company_said["總之我說不要。他們說好，那不改…"]
```

### 隱藏故事：五萬元（mu_offer）

```mermaid
flowchart LR
  mu_offer_deal1["五萬塊。詞跟曲都賣給他們，作者…<br/>⋯<br/>四個月的房租。我那天真的有拿計…"]
  mu_offer_deal1 -->|"可是妳沒有賣。"| mu_offer_kept1
  mu_offer_deal1 -->|"換作是我，可能就賣了。"| mu_offer_same1
  mu_offer_deal1 -->|"在我這裡，作者只會寫妳的名字。"| mu_offer_credit1
  mu_offer_deal1 -->|"哪一間公司？我去找他們理論。"| mu_offer_fight1
  mu_offer_kept1["對。然後下個月，我連吉他弦都買…"]
  mu_offer_kept1 --> mu_offer_after
  mu_offer_same1["你是第一個這樣講的。"]
  mu_offer_same1 --> mu_offer_after
  mu_offer_credit1["她看著你，看得有點久。"]
  mu_offer_credit1 --> mu_offer_after
  mu_offer_fight1["不要。"]
  mu_offer_fight1 --> mu_offer_after
  mu_offer_after["從那之後，我就不太跟人講那首歌…<br/>⋯<br/>雨又開始下了。她把那把傘撐開，…"]
  mu_offer_after -->|"那歌名，本來叫什麼？"| mu_offer_ask1
  mu_offer_after -->|"哪天妳想講，再告訴我。"| mu_offer_wait1
  mu_offer_ask1["先不要。你今天已經聽很多了。"]
  mu_offer_ask1 --> mu_offer_end
  mu_offer_wait1["……你怎麼知道我正要說不要。"]
  mu_offer_wait1 --> mu_offer_end
  mu_offer_end["傘不大。她往你這邊移了一點，自…"]
```

### 衝突：流言（mu_rumor）

```mermaid
flowchart LR
  mu_rumor_open1["你走過去的時候，她沒有在唱。吉…<br/>⋯<br/>是你講的嗎？"]
  mu_rumor_open1 -->|"不是我。信不信，由妳決定。"| mu_rumor_deny1
  mu_rumor_open1 -->|"他說妳就信？那我算什麼？"| mu_rumor_hurt1
  mu_rumor_open1 -->|"他還說了什麼？先講給我聽。"| mu_rumor_more1
  mu_rumor_open1 -->|"對不起，讓妳聽到這種話。"| mu_rumor_sorry1
  mu_rumor_deny1["她盯著你，像在聽一個音準不準。"]
  mu_rumor_deny1 --> mu_rumor_aunt1
  mu_rumor_hurt1["……"]
  mu_rumor_hurt1 --> mu_rumor_aunt1
  mu_rumor_more1["他說你的公司撐不過三個月。還說…"]
  mu_rumor_more1 --> mu_rumor_aunt1
  mu_rumor_sorry1["所以真的是你？"]
  mu_rumor_sorry1 --> mu_rumor_aunt1
  mu_rumor_aunt1["一個常來聽歌的阿姨走過來，塞給…<br/>⋯<br/>……對不起。我剛剛，把你想得很…"]
  mu_rumor_aunt1 -->|"妳肯先來問我，就很好了。"| mu_rumor_fine1
  mu_rumor_aunt1 -->|"那瓶豆漿分我一半，就當沒事。"| mu_rumor_milk1
  mu_rumor_aunt1 -->|"以後這種事，先想清楚再說。"| mu_rumor_lesson1
  mu_rumor_aunt1 -->|"那我欠的那一題，可以抵銷嗎？"| mu_rumor_debt1
  mu_rumor_fine1["以前的話，我不會問。我會直接換…"]
  mu_rumor_fine1 --> mu_rumor_card
  mu_rumor_milk1["這是我的晚餐欸。"]
  mu_rumor_milk1 --> mu_rumor_card
  mu_rumor_lesson1["……嗯。"]
  mu_rumor_lesson1 --> mu_rumor_card
  mu_rumor_debt1["不行。一題歸一題。"]
  mu_rumor_debt1 --> mu_rumor_card
  mu_rumor_card["他留了名片。我沒有丟，但也沒有…"]
```

### 主動邀約：去你的工作室（mu_record）

```mermaid
flowchart LR
  mu_record_open1["她背著吉他站在河堤入口。不像要…<br/>⋯<br/>……你的工作室，晚上會有人敲牆…"]
  mu_record_open1 -->|"樓下是唱片行。他們只會幫妳打拍子。"| mu_record_vinyl1
  mu_record_open1 -->|"不會。走吧，音箱我來搬。"| mu_record_carry1
  mu_record_open1 -->|"可以。錄好的檔案，公司要留一份。"| mu_record_copy1
  mu_record_vinyl1["那請他們跟緊一點。我副歌會搶拍。"]
  mu_record_vinyl1 --> mu_record_go
  mu_record_carry1["那個比看起來重喔。"]
  mu_record_carry1 --> mu_record_go
  mu_record_copy1["檔案我自己留。你想聽，我唱給你…"]
  mu_record_copy1 --> mu_record_go
  mu_record_go["末班捷運還有一個小時。你們一前…"]
```

### 隱藏故事：在工作室錄音（mu_studio）

```mermaid
flowchart LR
  mu_studio_open1["她看了看那幾張椅子，挑了最晃的…<br/>⋯<br/>……停。剛剛那個轟隆隆，有錄進…"]
  mu_studio_open1 -->|"有。可是妳唱的不就是車嗎？"| mu_studio_fits1
  mu_studio_open1 -->|"我把窗戶關好，重來一次。"| mu_studio_shut1
  mu_studio_open1 -->|"有。要不要留，妳決定。"| mu_studio_yours1
  mu_studio_fits1["……"]
  mu_studio_fits1 --> mu_studio_take2
  mu_studio_shut1["窗戶關上以後，房間裡安靜得像水…"]
  mu_studio_shut1 --> mu_studio_take2
  mu_studio_yours1["她想了一下，走過去，把窗戶推得…"]
  mu_studio_yours1 --> mu_studio_take2
  mu_studio_take2["第二次，她沒有停。車經過的時候…<br/>⋯<br/>……可以講話了。"]
  mu_studio_take2 -->|"等車的那兩拍，是臨時加的嗎？"| mu_studio_beats1
  mu_studio_take2 -->|"很好聽。"| mu_studio_nice1
  mu_studio_take2 -->|"我差點忘了要按停止。"| mu_studio_stop1
  mu_studio_beats1["嗯。以前寫不完，是因為我一直想…"]
  mu_studio_beats1 --> mu_studio_cookie1
  mu_studio_nice1["……就這樣？"]
  mu_studio_nice1 --> mu_studio_cookie1
  mu_studio_stop1["你看，聽歌的人也會忘東忘西。"]
  mu_studio_stop1 --> mu_studio_cookie1
  mu_studio_cookie1["欸，你這個抽屜裡面有餅乾。<br/>⋯<br/>檔名要打什麼？……歌名，我還沒…"]
  mu_studio_cookie1 -->|"先存成「餅乾」。"| mu_studio_file_cookie1
  mu_studio_cookie1 -->|"先空著，等妳來填。"| mu_studio_file_blank1
  mu_studio_cookie1 -->|"那現在告訴我？"| mu_studio_file_tell1
  mu_studio_file_cookie1["可以。這個很好搜尋。"]
  mu_studio_file_cookie1 --> mu_studio_promise
  mu_studio_file_blank1["她看著那個空白的格子，看了一會…"]
  mu_studio_file_blank1 --> mu_studio_promise
  mu_studio_file_tell1["……想講，又不太想在這裡講。"]
  mu_studio_file_tell1 --> mu_studio_promise
  mu_studio_promise["你下次來河堤找我。那個名字，要…"]
```

### 隱藏故事：公車站與歌名（mu_stop）

```mermaid
flowchart LR
  mu_stop_open1["她帶你走到河堤後面的公車站。站…<br/>⋯<br/>她說得很平，像在報站名。"]
  mu_stop_open1 -->|"（陪她坐著，什麼都不說。）"| mu_stop_sit1
  mu_stop_open1 -->|"她一定很以妳為榮。"| mu_stop_proud1
  mu_stop_open1 -->|"所以那句話，就是歌名？"| mu_stop_name1
  mu_stop_sit1["一班車進站，開門，又關門。司機…"]
  mu_stop_sit1 --> mu_stop_title
  mu_stop_proud1["你又不認識她。"]
  mu_stop_proud1 --> mu_stop_title
  mu_stop_name1["她點點頭，好像鬆了一口氣，不用…"]
  mu_stop_name1 --> mu_stop_title
  mu_stop_title["歌名叫〈車會等妳〉。那間公司說…<br/>⋯<br/>……你覺得像嗎？"]
  mu_stop_title -->|"不管像不像，一個字都不要改。"| mu_stop_keep1
  mu_stop_title -->|"在這裡唱一次，我再告訴妳。"| mu_stop_sing1
  mu_stop_title -->|"老實說，有一點。"| mu_stop_true1
  mu_stop_keep1["你頭點得比我還快。"]
  mu_stop_keep1 --> mu_stop_mom1
  mu_stop_sing1["她沒有拿吉他，就這樣小聲唱了第…"]
  mu_stop_sing1 --> mu_stop_mom1
  mu_stop_true1["她愣住，然後笑到要扶著站牌。"]
  mu_stop_true1 --> mu_stop_mom1
  mu_stop_mom1["我媽希望我去找個穩定的工作。她…<br/>⋯<br/>路燈下，她把腳邊的一顆小石子踢…"]
  mu_stop_mom1 -->|"有個提菜籃的阿姨，站在很後面聽妳唱。"| mu_stop_seen1
  mu_stop_mom1 -->|"哪天請她來聽一次吧。"| mu_stop_invite1
  mu_stop_mom1 -->|"慢慢來。車會等妳。"| mu_stop_slow1
  mu_stop_seen1["……提菜籃？"]
  mu_stop_seen1 --> mu_stop_end
  mu_stop_invite1["我想過。票我都寫好了，沒有寄。"]
  mu_stop_invite1 --> mu_stop_end
  mu_stop_slow1["……"]
  mu_stop_slow1 --> mu_stop_end
  mu_stop_end["下一班車來了。你們誰都沒有站起…"]
```

### 換她面試你（mu_interview）

```mermaid
flowchart LR
  mu_interview_open1["她從口袋拿出一張摺得很小的紙。…<br/>⋯<br/>第一題。如果我的歌一直賣不出去…"]
  mu_interview_open1 -->|"可以。房租的事，我們一起想辦法。"| mu_interview_rent1
  mu_interview_open1 -->|"不會賣不出去。妳一定會紅。"| mu_interview_star_company
  mu_interview_open1 -->|"可以，但也要接一些公司安排的工作。"| mu_interview_deal1
  mu_interview_open1 -->|"妳只管寫，其他的我來煩惱。"| mu_interview_free1
  mu_interview_rent1["她在紙上寫了幾個字，用手擋著，…"]
  mu_interview_rent1 --> mu_interview_second
  mu_interview_star_company["……這句話，那間公司也講過。"]
  mu_interview_star_company --> mu_interview_second
  mu_interview_deal1["像是什麼工作？"]
  mu_interview_deal1 --> mu_interview_second
  mu_interview_free1["全部給你煩惱，你會禿頭喔。"]
  mu_interview_free1 --> mu_interview_second
  mu_interview_second["第二題跳過。劃掉了。"]
  mu_interview_second -->|"劃掉的，我也想回答。"| mu_interview_curious1
  mu_interview_second -->|"好。第三題。"| mu_interview_skip1
  mu_interview_curious1["她猶豫了一下，把紙轉過來。被劃…"]
  mu_interview_curious1 --> mu_interview_third
  mu_interview_skip1["謝啦。那題是寫給別人的。"]
  mu_interview_skip1 --> mu_interview_third
  mu_interview_third["第三題。如果有一天我不想唱了，…"]
  mu_interview_third -->|"可以。先說，我們再一起想。"| mu_interview_yes1
  mu_interview_third -->|"合約有期限，我會先講清楚再讓妳簽。"| mu_interview_terms1
  mu_interview_third -->|"妳不會不想唱的。"| mu_interview_never1
  mu_interview_yes1["嗯。我只是想知道，能不能說。"]
  mu_interview_yes1 --> mu_interview_result
  mu_interview_terms1["這個答案不好聽。"]
  mu_interview_terms1 --> mu_interview_result
  mu_interview_never1["你看，這題你直接替我答了。"]
  mu_interview_never1 --> mu_interview_result
  mu_interview_result["面試結束。結果我會再通知你。"]
```

### 還不想說（mu_shut）

```mermaid
flowchart LR
  mu_shut_open1["她在跟一個穿西裝的人說話。你走…<br/>⋯<br/>……你那個表情，是想問什麼？"]
  mu_shut_open1 -->|"改變什麼主意？"| mu_shut_what1
  mu_shut_open1 -->|"妳還好嗎？"| mu_shut_okay1
  mu_shut_open1 -->|"他們開多少？"| mu_shut_price1
  mu_shut_what1["還是那首歌的名字，他們想改。後…"]
  mu_shut_what1 --> mu_shut_end
  mu_shut_okay1["還好。只是同一個問題聽第三次，…"]
  mu_shut_okay1 --> mu_shut_end
  mu_shut_price1["你們都是從數字開始問的欸。"]
  mu_shut_price1 --> mu_shut_end
  mu_shut_end["她把那張名片對摺，再對摺，摺到…"]
```

### 重新來過（mu_start_over）

```mermaid
flowchart LR
  mu_start_over_chair["她沒有問你來做什麼。旁邊放著一…<br/>⋯<br/>我今天只唱歌，不聊簽約。"]
  mu_start_over_chair -->|"那我幫妳顧吉他盒。"| mu_start_over_watch1
  mu_start_over_chair -->|"我坐遠一點聽，唱完就走。"| mu_start_over_listen1
  mu_start_over_chair -->|"今天先不打擾妳。"| mu_start_over_leave1
  mu_start_over_watch1["風又把歌詞紙吹起來。這一次，你…"]
  mu_start_over_watch1 --> mu_start_over_closed
  mu_start_over_listen1["你坐在一樣的位置。第二首開始之…"]
  mu_start_over_listen1 --> mu_start_over_closed
  mu_start_over_leave1["嗯。路上小心。"]
  mu_start_over_leave1 --> mu_start_over_end
  mu_start_over_closed["她收線的時候，把那張摺疊椅打開…"]
  mu_start_over_closed --> mu_start_over_end
  mu_start_over_end["對岸的燈還亮著。有些事，沒有辦…"]
```

### 試演（mu_audition）

```mermaid
flowchart LR
  mu_audition_tune["要認真聽我唱？在這裡嗎？<br/>⋯<br/>……怎麼突然有點緊張。你要幹嘛…"]
  mu_audition_tune -->|"我得聽過，才能跟妳談下一步。"| mu_audition_job1
  mu_audition_tune -->|"不考試。我只是想好好聽一首。"| mu_audition_enjoy1
  mu_audition_tune -->|"那我坐遠一點，妳當作沒看到我。"| mu_audition_far1
  mu_audition_job1["也是啦。……那你不要一直寫筆記…"]
  mu_audition_job1 --> mu_audition_pick
  mu_audition_enjoy1["好。那你不要一直點頭，會害我分…"]
  mu_audition_enjoy1 --> mu_audition_pick
  mu_audition_far1["你越坐越遠，我更在意了啦。回來。"]
  mu_audition_far1 --> mu_audition_pick
  mu_audition_pick["你想聽哪一種？"]
  mu_audition_pick -->|"一首大家都會的。"| mu_audition_cover1
  mu_audition_pick -->|"妳自己寫的。"| mu_audition_original1
  mu_audition_pick -->|"寫完的那一首，從頭到尾。"| mu_audition_finished1
  mu_audition_cover1["前奏一下，橋上走路的人都慢了下…"]
  mu_audition_cover1 --> mu_audition_end
  mu_audition_original1["她吸了一口氣，前奏彈得很長，像…"]
  mu_audition_original1 --> mu_audition_end
  mu_audition_finished1["這一次沒有捷運經過。那兩拍，她…"]
  mu_audition_finished1 --> mu_audition_end
  mu_audition_end["最後一個音散在河面上。她的手還…"]
```

### 試演評價（mu_review）

```mermaid
flowchart LR
  mu_review_score1["你在筆記上寫下：歌藝 {sin…<br/>⋯<br/>……怎麼樣？你可以直接講。"]
  mu_review_score1 -->|"第二段換氣太淺，後面會撐不住。"| mu_review_breath1
  mu_review_score1 -->|"妳唱自己的歌，會把眼睛閉起來。"| mu_review_eyes1
  mu_review_score1 -->|"第二段的和弦，妳換過了。"| mu_review_chord1
  mu_review_score1 -->|"太棒了，完全沒有缺點。"| mu_review_great1
  mu_review_breath1["……有聽出來喔。"]
  mu_review_breath1 --> mu_review_end
  mu_review_eyes1["有嗎？"]
  mu_review_eyes1 --> mu_review_end
  mu_review_chord1["……你聽出來了？"]
  mu_review_chord1 --> mu_review_end
  mu_review_great1["一定有啦。你不用客氣。"]
  mu_review_great1 --> mu_review_end
  mu_review_end["不管怎樣，謝謝你從頭聽到尾。"]
```

### 談判：破裂後重新接觸（mu_talks_broke）

```mermaid
flowchart LR
  mu_talks_broke_open1["她從歌詞本很後面的地方，抽出那…<br/>⋯<br/>……你今天來，是要談，還是要殺…"]
  mu_talks_broke_open1 -->|"談。那天我太急了，對不起。"| mu_talks_broke_sorry1
  mu_talks_broke_open1 -->|"想把沒講清楚的理由，講清楚。"| mu_talks_broke_reason1
  mu_talks_broke_open1 -->|"都不是。今天先聽妳唱歌。"| mu_talks_broke_later1
  mu_talks_broke_sorry1["你急起來的樣子，跟我媽在菜市場…"]
  mu_talks_broke_sorry1 --> mu_talks_broke_sit
  mu_talks_broke_reason1["好啊。那天我一直在等這個，結果…"]
  mu_talks_broke_reason1 --> mu_talks_broke_sit
  mu_talks_broke_sit["這次慢慢講。再談不攏，就先停下…"]
  mu_talks_broke_later1["那你去坐那邊。今天沒有合約，只…"]
```

### 談判：結束後重新提起（mu_talks_ended）

```mermaid
flowchart LR
  mu_talks_ended_open1["……我還以為，你不會再提這個了。<br/>⋯<br/>她沒有先提合約，等你開口。"]
  mu_talks_ended_open1 -->|"我想清楚了，再談一次。"| mu_talks_ended_back1
  mu_talks_ended_open1 -->|"我只是來聽歌的。"| mu_talks_ended_later1
  mu_talks_ended_back1["好。之前講過的，不要從頭講。我…"]
  mu_talks_ended_later1["嗯。那你旁邊那個位子，今天是聽…"]
```

### 談判：接著上次談（mu_talks_resume）

```mermaid
flowchart LR
  mu_talks_resume_long["你好幾天沒來。那張紙被我拿來墊…<br/>⋯<br/>要接著談嗎？"]
  mu_talks_resume_long -->|"接著談。"| mu_talks_resume_go1
  mu_talks_resume_long -->|"再讓我想一下。"| mu_talks_resume_later1
  mu_talks_resume_go1["她把歌詞本翻到最後一頁，用手掌…"]
  mu_talks_resume_later1["好。紙放我這裡，還是放你那裡？…"]
```

### 提出邀請（mu_pitch）

```mermaid
flowchart LR
  mu_pitch_first["簽約？<br/>⋯<br/>等一下，我先把吉他放好，再聽你…"]
  mu_pitch_first -->|"詞曲作者，只會寫妳的名字。"| mu_pitch_credit1
  mu_pitch_first -->|"作者寫妳的名字，歌名也不改。"| mu_pitch_credit1
  mu_pitch_first -->|"先練聲，再找小場地，一步一步來。"| mu_pitch_plan1
  mu_pitch_first -->|"機會不等人，今天就簽吧。"| mu_pitch_hurry1
  mu_pitch_credit1["她把那句話小聲重複了一次，像在…"]
  mu_pitch_credit1 --> mu_pitch_end
  mu_pitch_plan1["一步一步。……嗯，這個速度，我…"]
  mu_pitch_plan1 --> mu_pitch_end
  mu_pitch_hurry1["你這樣講，我反而想慢一點。"]
  mu_pitch_hurry1 --> mu_pitch_end
  mu_pitch_end["她把吉他盒的扣子一個一個扣好，…"]
```

### 簽約邀請（mu_invite）

```mermaid
flowchart LR
  mu_invite_back["合約的事，你想好了嗎？我也想了…<br/>⋯<br/>先讓我把合約從頭看過。每一行都…"]
  mu_invite_back -->|"條件都寫在合約裡，我們一起看。"| exit_contract
  mu_invite_back -->|"我想再考慮一下。"| mu_invite_wait
  mu_invite_wait["嗯，不急。這種事，本來就該想清…"]
```

### 談判：開出條件（mu_terms）

```mermaid
flowchart LR
  mu_terms_open_warm["她把合約攤在吉他盒上，往旁邊挪…<br/>⋯<br/>換我問。公司拿的那一份，你會用…"]
  mu_terms_open_warm -->|"錄音、場地、房租。每一筆都給妳看。"| mu_terms_cost1
  mu_terms_open_warm -->|"先練聲，再找小場地。我有排日期。"| mu_terms_plan1
  mu_terms_open_warm -->|"這是行情，每間公司都這樣。"| mu_terms_market_company
  mu_terms_open_warm -->|"妳最怕錢用在哪裡？"| mu_terms_ask1
  mu_terms_cost1["每一筆？我在咖啡店結帳，差三塊…"]
  mu_terms_cost1 --> mu_terms_deal
  mu_terms_plan1["有日期？"]
  mu_terms_plan1 --> mu_terms_deal
  mu_terms_market_company["那間公司也是這樣跟我說的。連「…"]
  mu_terms_market_company --> mu_terms_deal
  mu_terms_ask1["怕用在我看不懂的地方。然後你跟…"]
  mu_terms_ask1 --> mu_terms_deal
  mu_terms_deal["要還價可以，最多三次。我朋友說…"]
```

### 顧慮：歌賣不出去（mu_worry_song）

```mermaid
flowchart LR
  mu_worry_song_again["面試的第一題，我想再問一次。{…<br/>⋯<br/>如果我的歌一直沒有賣出去，你們…"]
  mu_worry_song_again -->|"會。但是賠的錢，我們要一起面對。"| mu_worry_song_time1
  mu_worry_song_again -->|"放心，妳一定會紅。"| mu_worry_song_star1
  mu_worry_song_again -->|"公司投資了妳，就要照公司的安排。"| mu_worry_song_company1
  mu_worry_song_again -->|"先說說看，妳想怎麼走？"| mu_worry_song_want1
  mu_worry_song_time1["她沒有馬上回答，手指在弦上按了…"]
  mu_worry_song_time1 --> mu_worry_song_end_warm
  mu_worry_song_star1["……"]
  mu_worry_song_star1 --> mu_worry_song_end
  mu_worry_song_company1["照公司的安排，是連寫什麼都要安…"]
  mu_worry_song_company1 --> mu_worry_song_end
  mu_worry_song_want1["……沒有人問過我這個。都是問我…"]
  mu_worry_song_want1 --> mu_worry_song_end_warm
  mu_worry_song_end_warm["她在合約旁邊寫了一個小小的「歌…"]
  mu_worry_song_end_warm --> mu_worry_song_end
  mu_worry_song_end["好。這題，我問完了。"]
```

### 顧慮：學費與進度（mu_worry_share）

```mermaid
flowchart LR
  mu_worry_share_open["再來是錢的事。我不是要殺價，你…<br/>⋯<br/>她用指甲在「公司付」三個字下面…"]
  mu_worry_share_open -->|"那就多上幾堂。慢的份，我算進去了。"| mu_worry_share_more1
  mu_worry_share_open -->|"先上一個月，再一起看要補什麼。"| mu_worry_share_plan1
  mu_worry_share_open -->|"那要跟得上公司的進度才行。"| mu_worry_share_hurry1
  mu_worry_share_open -->|"妳怕自己學得慢？"| mu_worry_share_why1
  mu_worry_share_more1["你連我學不會的份，都算進去了喔。"]
  mu_worry_share_more1 --> mu_worry_share_end
  mu_worry_share_plan1["一個月。好，那我把上課的東西錄…"]
  mu_worry_share_plan1 --> mu_worry_share_end
  mu_worry_share_hurry1["嗯。跟不上的時候，我不會講。你…"]
  mu_worry_share_hurry1 --> mu_worry_share_end
  mu_worry_share_why1["我都是自己亂學的。老師一聽，可…"]
  mu_worry_share_why1 --> mu_worry_share_end
  mu_worry_share_end["好，錢的事問完了。我知道，你們…"]
```

### 顧慮：作者的名字（mu_worry_credit）

```mermaid
flowchart LR
  mu_worry_credit_open["她的手指停在「作者」那一格，來…<br/>⋯<br/>這一格，你打算寫誰？"]
  mu_worry_credit_open -->|"寫妳。詞跟曲，都只寫妳。"| mu_worry_credit_you1
  mu_worry_credit_open -->|"先寫公司，紅了再改回來。"| mu_worry_credit_company1
  mu_worry_credit_open -->|"妳希望怎麼寫？"| mu_worry_credit_how1
  mu_worry_credit_title["寫我的名字，你說過了。那歌名呢…"]
  mu_worry_credit_title -->|"不改。那十倍不是妳的歌賣的。"| mu_worry_credit_firm1
  mu_worry_credit_title -->|"我會來問妳。妳說不要，就不要。"| mu_worry_credit_yours1
  mu_worry_credit_title -->|"十倍的話，可以想想看吧。"| mu_worry_credit_sell1
  mu_worry_credit_you1["她拿起筆，沒有寫，先把筆蓋蓋回…"]
  mu_worry_credit_you1 --> mu_worry_credit_end
  mu_worry_credit_company1["改回來的時候，要問誰？"]
  mu_worry_credit_company1 --> mu_worry_credit_end
  mu_worry_credit_how1["……詞，江沐禾。曲，江沐禾。就…"]
  mu_worry_credit_how1 --> mu_worry_credit_end
  mu_worry_credit_firm1["……你算得好快。"]
  mu_worry_credit_firm1 --> mu_worry_credit_end
  mu_worry_credit_yours1["問我就好？不會說「我們再討論一…"]
  mu_worry_credit_yours1 --> mu_worry_credit_end
  mu_worry_credit_sell1["你看，你也會停下來想。"]
  mu_worry_credit_sell1 --> mu_worry_credit_end
  mu_worry_credit_end["風把合約吹起一角。她用膝蓋壓住…"]
```

### 顧慮：咖啡店的工作（mu_worry_time）

```mermaid
flowchart LR
  mu_worry_time_cafe["簽了以後，咖啡店那邊，我要辭掉…<br/>⋯<br/>她問得很輕，一邊把琴弦的線頭繞…"]
  mu_worry_time_cafe -->|"先不用。等演出穩了，妳自己決定。"| mu_worry_time_own1
  mu_worry_time_cafe -->|"辭掉吧，時間要留給公司。"| mu_worry_time_quit1
  mu_worry_time_cafe -->|"先減一天，把睡覺補回來。"| mu_worry_time_sleep1
  mu_worry_time_cafe -->|"那間店，妳最捨不得什麼？"| mu_worry_time_miss1
  mu_worry_time_own1["……你不怕我累到沒有聲音喔。"]
  mu_worry_time_own1 --> mu_worry_time_end
  mu_worry_time_quit1["辭掉的話，下個月的房租呢？"]
  mu_worry_time_quit1 --> mu_worry_time_end
  mu_worry_time_sleep1["……你怎麼知道我都沒睡飽？"]
  mu_worry_time_sleep1 --> mu_worry_time_end
  mu_worry_time_miss1["打烊以後，椅子都翻到桌上的時候…"]
  mu_worry_time_miss1 --> mu_worry_time_end
  mu_worry_time_end["好啦。至少，這題我問出口了。"]
```

### 方向：哪一種歌手（mu_plan_shape）

```mermaid
flowchart LR
  mu_plan_shape_open["你要講公司的規劃？等一下，我把…<br/>⋯<br/>……好了。你想把我變成哪一種歌…"]
  mu_plan_shape_open -->|"先把妳的歌唱完，再想變成什麼。"| mu_plan_shape_yours1
  mu_plan_shape_open -->|"三個月。練聲、錄三首、兩個小場地。"| mu_plan_shape_steps1
  mu_plan_shape_open -->|"先唱翻唱，有人氣再唱自己的。"| mu_plan_shape_cover1
  mu_plan_shape_open -->|"錢不多，只能一首一首慢慢做。"| mu_plan_shape_honest1
  mu_plan_shape_yours1["唱完就好？這樣算規劃嗎？"]
  mu_plan_shape_yours1 --> mu_plan_shape_which_warm
  mu_plan_shape_steps1["練聲是每天嗎？"]
  mu_plan_shape_steps1 --> mu_plan_shape_which_warm
  mu_plan_shape_cover1["我現在就是這樣啊。點什麼，唱什…"]
  mu_plan_shape_cover1 --> mu_plan_shape_which_warm
  mu_plan_shape_honest1["一首要多少？"]
  mu_plan_shape_honest1 --> mu_plan_shape_which_warm
  mu_plan_shape_which_warm["她把歌詞本直接遞給你。裡面夾著…<br/>⋯<br/>那第一首，要錄哪一首？"]
  mu_plan_shape_which_warm -->|"妳挑。我負責按停止。"| mu_plan_shape_you1
  mu_plan_shape_which_warm -->|"等車空兩拍的那一首。"| mu_plan_shape_beats1
  mu_plan_shape_which_warm -->|"最好賣的那一首。"| mu_plan_shape_sell1
  mu_plan_shape_which_warm -->|"妳自己最想聽到哪一首？"| mu_plan_shape_ask1
  mu_plan_shape_you1["你最好記得按。上次差一點，就錄…"]
  mu_plan_shape_you1 --> mu_plan_shape_end_warm
  mu_plan_shape_beats1["……你記得那兩拍。"]
  mu_plan_shape_beats1 --> mu_plan_shape_end_warm
  mu_plan_shape_sell1["哪一首好賣，你跟我說。我也想知…"]
  mu_plan_shape_sell1 --> mu_plan_shape_end_warm
  mu_plan_shape_ask1["我自己喔。"]
  mu_plan_shape_ask1 --> mu_plan_shape_end_warm
  mu_plan_shape_end_warm["寫下來了。你不准反悔，我有很多…"]
```

### 方向：第一場演出（mu_plan_stage）

```mermaid
flowchart LR
  mu_plan_stage_open["那場地呢？如果第一場，台下只有…<br/>⋯<br/>她在笑，可是眼睛沒有。"]
  mu_plan_stage_open -->|"那就唱給三個人聽。我是第四個。"| mu_plan_stage_same1
  mu_plan_stage_open -->|"三個人的場，我也會排第二場。"| mu_plan_stage_next1
  mu_plan_stage_open -->|"我去發傳單，發到滿為止。"| mu_plan_stage_fill1
  mu_plan_stage_open -->|"不會的，一定會坐滿。"| mu_plan_stage_sure1
  mu_plan_stage_same1["你不算。你是工作人員。"]
  mu_plan_stage_same1 --> mu_plan_stage_end
  mu_plan_stage_next1["第二場如果剩兩個人呢？"]
  mu_plan_stage_next1 --> mu_plan_stage_end
  mu_plan_stage_fill1["你發傳單的樣子，看起來很像要叫…"]
  mu_plan_stage_fill1 --> mu_plan_stage_end
  mu_plan_stage_sure1["你不能保證這個。沒有人可以。"]
  mu_plan_stage_sure1 --> mu_plan_stage_end
  mu_plan_stage_end["三個人的場，我唱過很多次。只是…"]
```

### 方向：多拿的那一份（mu_plan_money）

```mermaid
flowchart LR
  mu_plan_money_open["第一首歌跟第一場，我都聽到了。…<br/>⋯<br/>公司拿的那一份，到底要花在哪裡？"]
  mu_plan_money_open -->|"錄音跟場地。每一筆都給妳看。"| mu_plan_money_cost1
  mu_plan_money_open -->|"先錄音，再訂場地。日期都排給妳看。"| mu_plan_money_plan1
  mu_plan_money_cost1["好。那你帳本買大一點，我寫字很…"]
  mu_plan_money_cost1 --> mu_plan_money_end
  mu_plan_money_plan1["有日期就好。沒有日期的事，我都…"]
  mu_plan_money_plan1 --> mu_plan_money_end
  mu_plan_money_end["她在合約邊邊寫了「公司的」三個…"]
```

### 回應：同意 85%（mu_yes_top）

```mermaid
flowchart LR
  mu_yes_top_open1["等一下……我是不是算錯了？<br/>⋯<br/>可是……我想知道，你願意花多少…"]
  mu_yes_top_open1 -->|"先把基本功練好，再找適合妳的舞台。"| mu_yes_top_base1
  mu_yes_top_open1 -->|"從付得起的課開始，每一步都跟妳說。"| mu_yes_top_step1
  mu_yes_top_open1 -->|"這是公司的條件，妳可以自己決定。"| mu_yes_top_own1
  mu_yes_top_open1 -->|"有顧慮的話，分成可以再談。"| mu_yes_top_talk1
  mu_yes_top_base1["練基本功，要很久喔。"]
  mu_yes_top_base1 --> mu_yes_top_yes
  mu_yes_top_step1["每一步？錢不夠的時候，也會說嗎？"]
  mu_yes_top_step1 --> mu_yes_top_yes
  mu_yes_top_own1["嗯。是可以自己決定。"]
  mu_yes_top_own1 --> mu_yes_top_end
  mu_yes_top_talk1["你都談到這裡了，還說可以再談？"]
  mu_yes_top_talk1 --> mu_yes_top_yes
  mu_yes_top_yes["好。你要等我喔。不是等我紅，是…"]
  mu_yes_top_yes --> mu_yes_top_end
  mu_yes_top_end["她用手掌把合約壓平，等你說下一…"]
```

### 回應：同意 75%～80%（mu_yes_high）

```mermaid
flowchart LR
  mu_yes_high_open1["……你等一下，我再看一次。<br/>⋯<br/>她沒有抬頭，手指還停在那個數字…"]
  mu_yes_high_open1 -->|"課跟場地，公司先付。"| mu_yes_high_pay1
  mu_yes_high_open1 -->|"先排兩個小場，一場一場來。"| mu_yes_high_stage1
  mu_yes_high_open1 -->|"所以，妳要快一點紅。"| mu_yes_high_fast1
  mu_yes_high_open1 -->|"妳怕我們付到一半，就不付了？"| mu_yes_high_fear1
  mu_yes_high_pay1["先付。那如果歌沒有賣，會不會有…"]
  mu_yes_high_pay1 --> mu_yes_high_yes
  mu_yes_high_stage1["兩個小場。好，這個我想像得出來。"]
  mu_yes_high_stage1 --> mu_yes_high_yes
  mu_yes_high_fast1["快一點。"]
  mu_yes_high_fast1 --> mu_yes_high_end
  mu_yes_high_fear1["……對。就是這個。"]
  mu_yes_high_fear1 --> mu_yes_high_yes
  mu_yes_high_yes["好。我答應的，是你剛剛講的那些…"]
  mu_yes_high_yes --> mu_yes_high_end
  mu_yes_high_end["她把合約翻到背面，用很小的字，…"]
```

## 許知遠：章節

```mermaid
flowchart TD
  yuan_first["初次相遇"]
  yuan_rival_first["第一次見面就是對手"]
  yuan_rival["對手的藝人"]
  yuan_partner["旗下藝人的閒聊"]
  yuan_repair["修復"]
  yuan_repair_again["再一次修復"]
  yuan_repair_late["最後一次修復"]
  yuan_repair_last["不必再道歉"]
  yuan_again["再訪：對詞"]
  yuan_program["隱藏故事：舊節目單"]
  yuan_order["衝突：我是第幾個"]
  yuan_favor(["主動邀約：最後一場"])
  yuan_matinee(["隱藏故事：坐在媽媽旁邊"])
  yuan_terms["三個條件"]
  yuan_shut["還不想說"]
  yuan_start_over["重新來過"]
  yuan_idle["平常的閒聊"]
  yuan_observe["觀察"]
  yuan_observe_line["觀察：那句台詞"]
  yuan_observe_again["平常的觀察"]
  yuan_audition(["試演"])
  yuan_review(["試演評價"])
  yuan_talks_closed["談判：當天不再談"]
  yuan_talks_broke["談判：破裂後重新接觸"]
  yuan_talks_ended["談判：結束後重新提起"]
  yuan_talks_resume["談判：接著上次談"]
  yuan_pitch(["提出邀請"])
  yuan_invite["簽約邀請"]
  yuan_signed["簽約成功"]
  yuan_refuse["暫時拒絕簽約"]
  yuan_terms_offer["談判：對稿開價"]
  yuan_terms_again["談判：第二版條件"]
  yuan_worry_backup["顧慮：更好的人選"]
  yuan_worry_share["顧慮：怎麼介紹我"]
  yuan_worry_name["顧慮：沒有名字的工作"]
  yuan_worry_eye["顧慮：看不看得懂"]
  yuan_worry_more["顧慮：都問完了"]
  yuan_plan_three["方向：前兩個月"]
  yuan_plan_side["方向：側台的椅子"]
  yuan_plan_money["方向：多拿的那一份"]
  yuan_plan_more["方向：都說完了"]
  yuan_yes_top["回應：同意 85%"]
  yuan_yes_high["回應：同意 75%～80%"]
  yuan_yes_mid["回應：同意 65%～70%"]
  yuan_yes_again["回應：再次同意提高"]
  yuan_why_again["回應：再次問原因"]
  yuan_meet_again["回應：再次折衷"]
  yuan_no_again["回應：再次拒絕"]
  yuan_less_again["回應：再次讓利"]
  yuan_yes_warm["回應：同意提高（熟悉）"]
  yuan_yes_cold["回應：同意提高（冷淡）"]
  yuan_yes["回應：同意提高"]
  yuan_why["回應：先問原因"]
  yuan_meet_warm["回應：提出折衷（熟悉）"]
  yuan_meet_cold["回應：提出折衷（冷淡）"]
  yuan_meet["回應：提出折衷"]
  yuan_no_warm["回應：拒絕提高（熟悉）"]
  yuan_no["回應：拒絕提高"]
  yuan_hurt["回應：不高興"]
  yuan_break["回應：談判破裂"]
  yuan_less["回應：對方讓利"]
  yuan_pause["談判：暫緩"]
  yuan_stop_talks["談判：玩家結束"]
  yuan_signed -->|"已簽下許知遠"| yuan_partner
  yuan_again -->|"有未修復的失望"| yuan_repair
  yuan_repair -->|"有未修復的失望"| yuan_repair_again
  yuan_repair_again -->|"有未修復的失望"| yuan_repair_late
  yuan_repair_late -->|"有未修復的失望"| yuan_repair_last
  yuan_first --> yuan_again
  yuan_again -->|"信任達 72"| yuan_program
  yuan_again --> yuan_order
  yuan_favor ==> yuan_matinee
  yuan_order -->|"信任達 76"| yuan_favor
  yuan_order --> yuan_terms
  yuan_again --> yuan_shut
  yuan_observe --> yuan_observe_line
  yuan_audition ==> yuan_review
  yuan_again --> yuan_audition
  yuan_pitch ==> yuan_invite
  yuan_review --> yuan_pitch
  yuan_review --> yuan_invite
  yuan_plan_three --> yuan_plan_money
  yuan_plan_side --> yuan_plan_money
```

### 初次相遇（yuan_first）

```mermaid
flowchart LR
  yuan_first_open1["舞台燈熄了一半。觀眾席上，只剩…<br/>⋯<br/>所以我最大的貢獻，是幫他保管了…"]
  yuan_first_open1 -->|"那我今天可能錯過了一場更好的演出。"| yuan_first_miss1
  yuan_first_open1 -->|"你剛才練的那段，跟台上演的不一樣。"| yuan_first_differ1
  yuan_first_open1 -->|"當替補這麼久，一定很辛苦吧？"| yuan_first_hard1
  yuan_first_open1 -->|"給你三分鐘，你能證明自己嗎？"| yuan_first_prove1
  yuan_first_miss1["這句話很好聽。你對每個保管外套…<br/>⋯<br/>他把外套掛回衣架，順手撣掉肩上…"]
  yuan_first_miss1 -->|"只對會練到最後一句的人說。"| yuan_first_last1
  yuan_first_miss1 -->|"其實，我是進來躲雨的。"| yuan_first_rain1
  yuan_first_last1["……你坐了多久？"]
  yuan_first_last1 --> yuan_first_wrap1
  yuan_first_rain1["誠實。躲雨的觀眾最好，從來不會…"]
  yuan_first_rain1 --> yuan_first_wrap1
  yuan_first_differ1["他把劇本慢慢捲起來，第一次正眼…<br/>⋯<br/>哪裡不一樣？"]
  yuan_first_differ1 -->|"他在告別。你在等對方留住你。"| yuan_first_keep1
  yuan_first_differ1 -->|"你停得更久，但最後一句氣散了。"| yuan_first_breath1
  yuan_first_differ1 -->|"說不上來，就覺得你比較厲害。"| yuan_first_feel1
  yuan_first_keep1["……"]
  yuan_first_keep1 --> yuan_first_wrap1
  yuan_first_breath1["他沒有回話，把最後一句又念了一…"]
  yuan_first_breath1 --> yuan_first_wrap1
  yuan_first_feel1["感覺啊。"]
  yuan_first_feel1 --> yuan_first_wrap1
  yuan_first_hard1["還好。冷氣免費，便當準時，比外…<br/>⋯<br/>他說得太順了，像一句背過的台詞。"]
  yuan_first_hard1 -->|"我是想問，你為什麼還留在這裡？"| yuan_first_why1
  yuan_first_hard1 -->|"缺錢的話，我可以介紹工作給你。"| yuan_first_help1
  yuan_first_hard1 -->|"抱歉，問得好像在訪問受災戶。"| yuan_first_report1
  yuan_first_why1["……有一次，開演前四分鐘，男主…"]
  yuan_first_why1 --> yuan_first_wrap1
  yuan_first_help1["謝謝。不過我有工作。"]
  yuan_first_help1 --> yuan_first_wrap1
  yuan_first_report1["……受災戶。"]
  yuan_first_report1 --> yuan_first_wrap1
  yuan_first_prove1["證明給誰看？<br/>⋯<br/>你還沒說你是誰。也沒說三分鐘以…"]
  yuan_first_prove1 -->|"我開經紀公司，在找演員。演得好就談合約。"| yuan_first_plan1
  yuan_first_prove1 -->|"你不方便的話，我先去找男主角談。"| yuan_first_other1
  yuan_first_prove1 -->|"也對，是我太急。你想演再演。"| yuan_first_free1
  yuan_first_plan1["這樣清楚多了。"]
  yuan_first_plan1 --> yuan_first_wrap1
  yuan_first_other1["後門出去右轉，白色那台車。<br/>⋯<br/>門就在你身後。"]
  yuan_first_other1 -->|"……等等。剛才那句，是我說錯了。"| yuan_first_stop1
  yuan_first_other1 -->|"當我沒說。你繼續練，我先走了。"| yuan_first_leave1
  yuan_first_stop1["嗯。"]
  yuan_first_stop1 --> yuan_first_wrap1
  yuan_first_leave1["慢走。地上有線，不要絆到。"]
  yuan_first_leave1 --> yuan_first_wrap1
  yuan_first_free1["那我選不演。"]
  yuan_first_free1 --> yuan_first_wrap1
  yuan_first_wrap1["側台有人喊了一聲：「知遠，記得…"]
```

### 修復（yuan_repair）

```mermaid
flowchart LR
  yuan_repair_poster["門口換了一張新海報。新戲會演到…<br/>⋯<br/>他對你很客氣。客氣得像你第一次…"]
  yuan_repair_poster -->|"坐下來，把整場看完。"| yuan_repair_sit1
  yuan_repair_poster -->|"先把話說清楚：對不起。"| yuan_repair_talk1
  yuan_repair_poster -->|"椅子咬我的話，算誰的？"| yuan_repair_joke1
  yuan_repair_sit1["椅子真的會咬人。你忍著沒有動，…<br/>⋯<br/>所以，你今天是來看戲，還是來講…"]
  yuan_repair_sit1 -->|"來道歉的。那句話是我不對。"| yuan_repair_talk1
  yuan_repair_sit1 -->|"看戲。你今天在側台，換了三次椅子。"| yuan_repair_show1
  yuan_repair_show1["……有看出來啊。"]
  yuan_repair_show1 --> yuan_repair_ending_cold
  yuan_repair_joke1["算觀眾自己的。票的背面有寫。"]
  yuan_repair_joke1 --> yuan_repair_ending_cold
  yuan_repair_talk1["太快了。"]
  yuan_repair_talk1 --> yuan_repair_ending_cold
  yuan_repair_ending_cold["散場請往左邊走。地上有線。"]
```

### 再一次修復（yuan_repair_again）

```mermaid
flowchart LR
  yuan_repair_again_open["你拿著那張可以再次入場的票。他…"]
  yuan_repair_again_open -->|"我想好了。對不起，是我把你看輕了。"| yuan_repair_again_sorry1
  yuan_repair_again_open -->|"那陣子公司事情多，我講話比較急。"| yuan_repair_again_busy1
  yuan_repair_again_sorry1["嗯。沒有多餘的形容詞。"]
  yuan_repair_again_sorry1 --> yuan_repair_again_end
  yuan_repair_again_busy1["理解。每一間公司，那陣子都很忙。"]
  yuan_repair_again_busy1 --> yuan_repair_again_end
  yuan_repair_again_end["他把票收走，撕掉一角，剩下的還…"]
```

### 最後一次修復（yuan_repair_late）

```mermaid
flowchart LR
  yuan_repair_late_open["那張票又少了一個角。再撕下去，…"]
  yuan_repair_late_open -->|"那我直接講。這次也是我不對。"| yuan_repair_late_sorry1
  yuan_repair_late_open -->|"我可以重新買一張。"| yuan_repair_late_buy1
  yuan_repair_late_sorry1["你有沒有發現，你越講越短。"]
  yuan_repair_late_sorry1 --> yuan_repair_late_end
  yuan_repair_late_buy1["重新買的，就不能「再次入場」了。"]
  yuan_repair_late_buy1 --> yuan_repair_late_end
  yuan_repair_late_end["觀眾席的燈暗下來。第六排那張椅…"]
```

### 不必再道歉（yuan_repair_last）

```mermaid
flowchart LR
  yuan_repair_last_open["那張票，就留著當紀念吧。我現在…"]
  yuan_repair_last_open -->|"那我寫一張給你。「對不起」，入場免費。"| yuan_repair_last_write1
  yuan_repair_last_open -->|"對不起。這次沒有別的。"| yuan_repair_last_plain1
  yuan_repair_last_write1["字很醜。"]
  yuan_repair_last_write1 --> yuan_repair_last_end
  yuan_repair_last_plain1["嗯。沒有別的，剛剛好。"]
  yuan_repair_last_plain1 --> yuan_repair_last_end
  yuan_repair_last_end["他把鉛筆夾回耳朵上，從側台搬了…"]
```

### 再訪：對詞（yuan_again）

```mermaid
flowchart LR
  yuan_again_open["他坐在觀眾席第四排，膝蓋夾著螺…<br/>⋯<br/>他已經站好了位置，等你開口。"]
  yuan_again_open -->|"照著字，平平地念。"| yuan_again_flat1
  yuan_again_open -->|"試著演得像一點。"| yuan_again_act1
  yuan_again_open -->|"先問他，她為什麼要這樣問。"| yuan_again_stop1
  yuan_again_flat1["他接得很穩。你念得越平，他那一…"]
  yuan_again_flat1 --> yuan_again_tree1
  yuan_again_act1["你念得聲淚俱下。他撐了三秒。"]
  yuan_again_act1 --> yuan_again_tree1
  yuan_again_stop1["……"]
  yuan_again_stop1 --> yuan_again_tree1
  yuan_again_tree1["這齣戲每個人的詞，我都會。<br/>⋯<br/>換我問。你看戲的時候，都在看誰？"]
  yuan_again_tree1 -->|"看那個當下沒在講話的人。"| yuan_again_silent1
  yuan_again_tree1 -->|"看主角啊。大家都是吧。"| yuan_again_lead1
  yuan_again_tree1 -->|"最近都在看你。"| yuan_again_you1
  yuan_again_silent1["……你知道我們每天晚上，最怕遇…"]
  yuan_again_silent1 --> yuan_again_turn
  yuan_again_lead1["誠實。票房就是這樣來的。"]
  yuan_again_lead1 --> yuan_again_turn
  yuan_again_you1["這句話很順。"]
  yuan_again_you1 --> yuan_again_turn
  yuan_again_turn["他把劇本闔上，坐在舞台邊緣，兩…"]
  yuan_again_turn -->|"你家人來看過你演出嗎？"| yuan_again_family1
  yuan_again_turn -->|"當替補，一場可以領多少？"| yuan_again_pay1
  yuan_again_turn -->|"你最想演哪一種角色？"| yuan_again_role1
  yuan_again_family1["來過。坐得很遠。<br/>⋯<br/>這一題演完了。下一題。"]
  yuan_again_family1 -->|"好，下一題。"| yuan_again_ok1
  yuan_again_family1 -->|"為什麼不坐近一點？"| yuan_again_push1
  yuan_again_ok1["你很會看提詞機。"]
  yuan_again_ok1 --> yuan_again_talked
  yuan_again_push1["因為後面的票比較便宜。"]
  yuan_again_push1 --> yuan_again_talked
  yuan_again_pay1["一個便當，加上側台的一張椅子。"]
  yuan_again_pay1 --> yuan_again_talked
  yuan_again_role1["會被問「剛剛那個是誰」的那一種。"]
  yuan_again_role1 --> yuan_again_talked
  yuan_again_talked["下次你來，我給你一句正式的台詞…"]
```

### 隱藏故事：舊節目單（yuan_program）

```mermaid
flowchart LR
  yuan_program_open1["他在後台整理舊節目單，按照年份…<br/>⋯<br/>……你看得到啊。我以為要戴眼鏡…"]
  yuan_program_open1 -->|"這是你自己寫上去的？"| yuan_program_self1
  yuan_program_open1 -->|"這一場，你演誰？"| yuan_program_role1
  yuan_program_open1 -->|"（當作沒看到，翻到下一頁。）"| yuan_program_turn1
  yuan_program_self1["嗯。印刷廠的字比較好看，可是他…"]
  yuan_program_self1 --> yuan_program_known
  yuan_program_role1["那天嗎？主角。"]
  yuan_program_role1 --> yuan_program_known
  yuan_program_turn1["翻回來啦。"]
  yuan_program_turn1 --> yuan_program_known
  yuan_program_known["{ago:yuan_first…<br/>⋯<br/>他把節目單拿回去，用拇指把鉛筆…"]
  yuan_program_known -->|"這樣對你太不公平了。"| yuan_program_unfair1
  yuan_program_known -->|"下一次，要用印的。"| yuan_program_print1
  yuan_program_known -->|"你忘詞的那一段，後來講了什麼？"| yuan_program_line1
  yuan_program_known -->|"第二幕那句台詞，你在側台也跟著念。"| yuan_program_still1
  yuan_program_unfair1["沒有不公平。合約上寫的就是替補。"]
  yuan_program_unfair1 --> yuan_program_end
  yuan_program_print1["這句話，我可以當真嗎？"]
  yuan_program_print1 --> yuan_program_end
  yuan_program_line1["原本是一大段告白。我站在那裡，…"]
  yuan_program_line1 --> yuan_program_end
  yuan_program_still1["……你看到了？"]
  yuan_program_still1 --> yuan_program_end
  yuan_program_end["節目單放回去的時候，他把那一張…"]
```

### 衝突：我是第幾個（yuan_order）

```mermaid
flowchart LR
  yuan_order_open1["他今天坐在觀眾席。旁邊的位子放…<br/>⋯<br/>我只問一個問題。我是第幾個？"]
  yuan_order_open1 -->|"我還在比較。怎麼決定，我會當面告訴你。"| yuan_order_fair1
  yuan_order_open1 -->|"當然是第一個。"| yuan_order_first1
  yuan_order_open1 -->|"多看幾個人，對大家都好。"| yuan_order_spare1
  yuan_order_open1 -->|"你希望是第幾個？"| yuan_order_back1
  yuan_order_fair1["他沉默了一下，把大衣拿起來，讓…"]
  yuan_order_fair1 --> yuan_order_lost1
  yuan_order_first1["謝謝。上一個導演也這樣說。"]
  yuan_order_first1 --> yuan_order_lost1
  yuan_order_spare1["對。備用的，我很有經驗。"]
  yuan_order_spare1 --> yuan_order_lost1
  yuan_order_back1["……"]
  yuan_order_back1 --> yuan_order_lost1
  yuan_order_lost1["去年有個角色，我準備了半年。定…<br/>⋯<br/>舞台上只留了一盞燈，照著一張空…"]
  yuan_order_lost1 -->|"試鏡的時間跟條件，我會寫下來給你。"| yuan_order_write1
  yuan_order_lost1 -->|"那是他們，不是我。"| yuan_order_not1
  yuan_order_lost1 -->|"（坐著，陪他看那張空椅子。）"| yuan_order_stay1
  yuan_order_lost1 -->|"什麼水果？"| yuan_order_fruit1
  yuan_order_write1["寫下來？"]
  yuan_order_write1 --> yuan_order_end
  yuan_order_not1["他們那時候，也是這樣說前一間的。"]
  yuan_order_not1 --> yuan_order_end
  yuan_order_stay1["過了很久，他把腳伸直，換了一個…"]
  yuan_order_stay1 --> yuan_order_end
  yuan_order_fruit1["……水梨。"]
  yuan_order_fruit1 --> yuan_order_end
  yuan_order_end["離開之前，他把大衣穿上。口袋裡…"]
```

### 主動邀約：最後一場（yuan_favor）

```mermaid
flowchart LR
  yuan_favor_open1["今天是最後一場。我媽會來。<br/>⋯<br/>可以請你……坐她旁邊嗎？"]
  yuan_favor_open1 -->|"好。她喜歡坐哪一排？"| yuan_favor_sure1
  yuan_favor_open1 -->|"你希望我怎麼跟她說？"| yuan_favor_what1
  yuan_favor_open1 -->|"這種事，你應該自己跟她說。"| yuan_favor_self1
  yuan_favor_sure1["前面。她其實很想坐前面，只是都…"]
  yuan_favor_sure1 --> yuan_favor_go
  yuan_favor_what1["都不用說。你在旁邊就好。"]
  yuan_favor_what1 --> yuan_favor_go
  yuan_favor_self1["我知道。"]
  yuan_favor_self1 --> yuan_favor_go
  yuan_favor_go["他深吸一口氣，把那把道具傘夾在…"]
```

### 隱藏故事：坐在媽媽旁邊（yuan_matinee）

```mermaid
flowchart LR
  yuan_matinee_open1["開演前十分鐘。他媽媽已經坐好了…<br/>⋯<br/>她把節目單翻來翻去，沒有找到那…"]
  yuan_matinee_open1 -->|"等燈亮了，我指給您看。"| yuan_matinee_point1
  yuan_matinee_open1 -->|"他是替補，今天只有一句台詞。"| yuan_matinee_tell1
  yuan_matinee_open1 -->|"這齣戲每個人的詞，他都會背。"| yuan_matinee_knows1
  yuan_matinee_point1["她點點頭，把花抱得更緊一點，坐…"]
  yuan_matinee_point1 --> yuan_matinee_stage1
  yuan_matinee_tell1["她沒有很驚訝，只是把節目單慢慢…"]
  yuan_matinee_tell1 --> yuan_matinee_stage1
  yuan_matinee_knows1["他小時候就這樣。電視廣告，每個…"]
  yuan_matinee_knows1 --> yuan_matinee_stage1
  yuan_matinee_stage1["第二幕，他走上台，把傘遞給男主…<br/>⋯<br/>謝幕。演員一排一排走出來，他站…"]
  yuan_matinee_stage1 -->|"第一個站起來鼓掌。"| yuan_matinee_stand1
  yuan_matinee_stage1 -->|"大聲喊他的名字。"| yuan_matinee_call1
  yuan_matinee_stage1 -->|"（看向她。她已經站起來了。）"| yuan_matinee_look1
  yuan_matinee_stand1["你站起來，她也跟著站起來。然後…"]
  yuan_matinee_stand1 --> yuan_matinee_after_give
  yuan_matinee_call1["全場安靜了半秒。「許知遠！」後…"]
  yuan_matinee_call1 --> yuan_matinee_after_give
  yuan_matinee_look1["她把花夾在手臂下面，兩隻手都在…"]
  yuan_matinee_look1 --> yuan_matinee_after_give
  yuan_matinee_after_give["你幫我把花給他。我要趕末班車，…<br/>⋯<br/>他身上還穿著戲服，手裡拿著那把…"]
  yuan_matinee_after_give -->|"她知道你是替補。一直都知道。"| yuan_matinee_say1
  yuan_matinee_after_give -->|"對不起。那句話，不該由我來說。"| yuan_matinee_sorry1
  yuan_matinee_after_give -->|"我看到了。你等人拿穩了，才放手。"| yuan_matinee_hands1
  yuan_matinee_after_give -->|"打個電話給她吧。"| yuan_matinee_phone1
  yuan_matinee_say1["……"]
  yuan_matinee_say1 --> yuan_matinee_wish
  yuan_matinee_sorry1["他把傘收好，放回道具桌上。放得…"]
  yuan_matinee_sorry1 --> yuan_matinee_wish
  yuan_matinee_hands1["……你看得到那個啊。"]
  yuan_matinee_hands1 --> yuan_matinee_wish
  yuan_matinee_phone1["他拿出手機，看了看，又放回去。"]
  yuan_matinee_phone1 --> yuan_matinee_wish
  yuan_matinee_wish["她以前說過，片尾如果有我的名字…"]
```

### 三個條件（yuan_terms）

```mermaid
flowchart LR
  yuan_terms_long["這三條我改了一個禮拜。主要是在…<br/>⋯<br/>講到第三個，他的聲音忽然不像在…"]
  yuan_terms_long -->|"可以。結果跟理由，我都會告訴你。"| yuan_terms_yes1
  yuan_terms_long -->|"理由我不一定問得到，但我會去問。"| yuan_terms_limit1
  yuan_terms_long -->|"交給公司安排，你專心演就好。"| yuan_terms_trust1
  yuan_terms_yes1["理由很難聽的話呢？"]
  yuan_terms_yes1 --> yuan_terms_worst
  yuan_terms_limit1["你剛剛，選了比較難聽的說法。"]
  yuan_terms_limit1 --> yuan_terms_worst
  yuan_terms_trust1["上一次，我也很專心。"]
  yuan_terms_trust1 --> yuan_terms_worst
  yuan_terms_worst["換你被問。如果一整年，都沒有試…"]
  yuan_terms_worst -->|"先接小角色，每一個都要有名字。"| yuan_terms_small1
  yuan_terms_worst -->|"不可能。你一定會紅。"| yuan_terms_star1
  yuan_terms_worst -->|"那就一起餓肚子，一起想辦法。"| yuan_terms_bill1
  yuan_terms_worst -->|"廣告先接，錢比較快進來。"| yuan_terms_money1
  yuan_terms_small1["小沒關係。有名字就好。"]
  yuan_terms_small1 --> yuan_terms_critique
  yuan_terms_star1["這句話，可以刪掉嗎？"]
  yuan_terms_star1 --> yuan_terms_critique
  yuan_terms_bill1["便當可以分你一半。沒有青椒的那…"]
  yuan_terms_bill1 --> yuan_terms_critique
  yuan_terms_money1["我接過。七個字的台詞，沒有名字。"]
  yuan_terms_money1 --> yuan_terms_critique
  yuan_terms_critique["最後。你看了我這麼多天，有沒有…"]
  yuan_terms_critique -->|"你越在意的事，越會講成笑話。"| yuan_terms_hide1
  yuan_terms_critique -->|"你每次都在等別人先走。"| yuan_terms_wait1
  yuan_terms_critique -->|"沒有。都很好。"| yuan_terms_fine1
  yuan_terms_hide1["……"]
  yuan_terms_hide1 --> yuan_terms_end
  yuan_terms_wait1["因為要關燈啊。"]
  yuan_terms_wait1 --> yuan_terms_end
  yuan_terms_fine1["你明明有皺眉頭。第二排都看得到。"]
  yuan_terms_fine1 --> yuan_terms_end
  yuan_terms_end["他把三個條件寫在你的筆記本上。…"]
```

### 還不想說（yuan_shut）

```mermaid
flowchart LR
  yuan_shut_open["他看到你走進後台，把手上那疊舊…<br/>⋯<br/>過期的東西。跟牛奶一樣，不要亂…"]
  yuan_shut_open -->|"那是什麼？借我看。"| yuan_shut_what1
  yuan_shut_open -->|"要搬嗎？我幫你。"| yuan_shut_help1
  yuan_shut_open -->|"我帶了工作的規劃，你看一下。"| yuan_shut_job1
  yuan_shut_what1["你如果是檢查員，要先出示證件。"]
  yuan_shut_what1 --> yuan_shut_end
  yuan_shut_help1["右邊那箱。左邊那箱是椅腳，比較…"]
  yuan_shut_help1 --> yuan_shut_end
  yuan_shut_job1["他真的看了。站著看，一頁一頁翻…"]
  yuan_shut_job1 --> yuan_shut_end
  yuan_shut_end["紙箱蓋上之前，你看到最上面那張…"]
```

### 重新來過（yuan_start_over）

```mermaid
flowchart LR
  yuan_start_over_lines["他坐在台下對詞。對手的台詞，也…<br/>⋯<br/>缺一個幫忙念台詞的。先說，念壞…"]
  yuan_start_over_lines -->|"我來念。從哪一頁開始？"| yuan_start_over_read1
  yuan_start_over_lines -->|"你練你的，椅子我來排。"| yuan_start_over_chairs1
  yuan_start_over_lines -->|"今天先不吵你。"| yuan_start_over_leave1
  yuan_start_over_read1["今天你只念錯一個字。他沒有停下…"]
  yuan_start_over_read1 --> yuan_start_over_closed
  yuan_start_over_chairs1["你已經知道哪幾張會晃。排完的時…"]
  yuan_start_over_chairs1 --> yuan_start_over_closed
  yuan_start_over_leave1["慢走。地上有線。"]
  yuan_start_over_leave1 --> yuan_start_over_end
  yuan_start_over_closed["他把劇本往你這邊挪了一點。沒有…"]
  yuan_start_over_closed --> yuan_start_over_end
  yuan_start_over_end["舞台上只剩一盞燈。你走的時候，…"]
```

### 試演（yuan_audition）

```mermaid
flowchart LR
  yuan_audition_open["你要看我演？正式的那種？"]
  yuan_audition_open -->|"對。讓我看看你的程度。"| yuan_audition_prove1
  yuan_audition_open -->|"演你練了三個月的那個角色。"| yuan_audition_part1
  yuan_audition_open -->|"演你自己想演的。我坐後面。"| yuan_audition_free1
  yuan_audition_prove1["程度啊。好久沒有人用這兩個字了…"]
  yuan_audition_prove1 --> yuan_audition_ask
  yuan_audition_part1["……你記得是三個月。"]
  yuan_audition_part1 --> yuan_audition_ask
  yuan_audition_free1["自己想演的。這題比較難。"]
  yuan_audition_free1 --> yuan_audition_ask
  yuan_audition_ask["給我一個題目吧。我最怕的，是沒…"]
  yuan_audition_ask -->|"照今晚的劇本，演主角那一段。"| yuan_audition_script1
  yuan_audition_ask -->|"末班車開走了，你沒有趕上。"| yuan_audition_improv1
  yuan_audition_ask -->|"一個人，把傘還給另一個人。"| yuan_audition_umbrella1
  yuan_audition_script1["他沒有翻劇本。主角的台詞從他嘴…"]
  yuan_audition_script1 --> yuan_audition_end
  yuan_audition_improv1["他看著不存在的車尾燈，先笑了一…"]
  yuan_audition_improv1 --> yuan_audition_end
  yuan_audition_umbrella1["他伸出手，等了很久。久到你開始…"]
  yuan_audition_umbrella1 --> yuan_audition_end
  yuan_audition_end["燈還亮著。他站回地板的記號後面…"]
```

### 試演評價（yuan_review）

```mermaid
flowchart LR
  yuan_review_score1["你在筆記上寫下：演技 {act…<br/>⋯<br/>你不說話，是好還是不好？這樣我…"]
  yuan_review_score1 -->|"中間那個停頓，多停了半拍。"| yuan_review_pause1
  yuan_review_score1 -->|"你講台詞之前，手會先動。"| yuan_review_hand1
  yuan_review_score1 -->|"太厲害了，你一定是天才。"| yuan_review_great1
  yuan_review_pause1["半拍。"]
  yuan_review_pause1 --> yuan_review_end
  yuan_review_hand1["……我自己都不知道。"]
  yuan_review_hand1 --> yuan_review_end
  yuan_review_great1["天才不用鎖門。"]
  yuan_review_great1 --> yuan_review_end
  yuan_review_end["謝謝你看到最後。這是我今年最認…"]
```

### 談判：破裂後重新接觸（yuan_talks_broke）

```mermaid
flowchart LR
  yuan_talks_broke_open1["舞台上多了兩張椅子，面對面，中…<br/>⋯<br/>所以，今天這場，你準備怎麼演？"]
  yuan_talks_broke_open1 -->|"不演。那天是我只顧著加價。"| yuan_talks_broke_honest1
  yuan_talks_broke_open1 -->|"帶了理由來，不只帶數字。"| yuan_talks_broke_new1
  yuan_talks_broke_open1 -->|"今天只當觀眾。"| yuan_talks_broke_later1
  yuan_talks_broke_honest1["好難得。通常這種時候，大家都說…"]
  yuan_talks_broke_honest1 --> yuan_talks_broke_sit
  yuan_talks_broke_new1["理由好。理由比數字耐聽。"]
  yuan_talks_broke_new1 --> yuan_talks_broke_sit
  yuan_talks_broke_sit["那就加演。這次，先聽完對方的台…"]
  yuan_talks_broke_later1["觀眾要買票。……騙你的，今天沒…"]
```

### 談判：結束後重新提起（yuan_talks_ended）

```mermaid
flowchart LR
  yuan_talks_ended_open1["你又把它帶來了。紙角都捲起來了…<br/>⋯<br/>他把椅背上的大衣拿開，空出一個…"]
  yuan_talks_ended_open1 -->|"接著上次的地方談。"| yuan_talks_ended_back1
  yuan_talks_ended_open1 -->|"今天先不談。"| yuan_talks_ended_later1
  yuan_talks_ended_back1["好。上次你站在這裡，我站在那裡…"]
  yuan_talks_ended_later1["那你帶它來幹嘛，散步喔。"]
```

### 談判：接著上次談（yuan_talks_resume）

```mermaid
flowchart LR
  yuan_talks_resume_long["中場休息有點長。我還以為，觀眾…<br/>⋯<br/>下半場，現在開始嗎？"]
  yuan_talks_resume_long -->|"開始吧。"| yuan_talks_resume_go1
  yuan_talks_resume_long -->|"再休息一下。"| yuan_talks_resume_later1
  yuan_talks_resume_go1["他把鉛筆從大衣口袋拿出來，看了…"]
  yuan_talks_resume_later1["好。我讓燈光師先去吃飯。……燈…"]
```

### 提出邀請（yuan_pitch）

```mermaid
flowchart LR
  yuan_pitch_first["簽約？你確定沒有走錯劇場？<br/>⋯<br/>他把劇本夾到腋下，等你往下說。"]
  yuan_pitch_first -->|"演什麼都可以談，但名字一定要有。"| yuan_pitch_name1
  yuan_pitch_first -->|"三個月內兩場試鏡，日期我寫好了。"| yuan_pitch_plan_joke
  yuan_pitch_first -->|"你還有別的選擇嗎？簽吧。"| yuan_pitch_now1
  yuan_pitch_name1["他重複了一次「一定要有」，把重…"]
  yuan_pitch_name1 --> yuan_pitch_end
  yuan_pitch_plan_joke["二月有二十八天。你這次寫對了嗎？"]
  yuan_pitch_plan_joke --> yuan_pitch_end
  yuan_pitch_now1["有啊。鎖門。"]
  yuan_pitch_now1 --> yuan_pitch_end
  yuan_pitch_end["他把大衣的釦子扣好，像準備上台。"]
```

### 簽約邀請（yuan_invite）

```mermaid
flowchart LR
  yuan_invite_back["哎，回頭客。合約的事，這次是劇…<br/>⋯<br/>角色小沒關係，名字要寫上去。這…"]
  yuan_invite_back -->|"條件都在合約裡，你自己看。"| exit_contract
  yuan_invite_back -->|"我想再考慮一下。"| yuan_invite_wait
  yuan_invite_wait["了解，待定。這個詞我很熟，每次…"]
```

### 談判：對稿開價（yuan_terms_offer）

```mermaid
flowchart LR
  yuan_terms_offer_open_warm["來得正好。我把兩張椅子都修好了…<br/>⋯<br/>你還價之前，我先問。你簽過幾個…"]
  yuan_terms_offer_open_warm -->|"你是第一個。我會犯錯，但會先跟你說。"| yuan_terms_offer_none1
  yuan_terms_offer_open_warm -->|"還沒有。所以每個月要做什麼，我都寫了。"| yuan_terms_offer_plan1
  yuan_terms_offer_open_warm -->|"這跟分成沒有關係吧。"| yuan_terms_offer_many1
  yuan_terms_offer_open_warm -->|"你想知道的，其實是什麼？"| yuan_terms_offer_why1
  yuan_terms_offer_none1["第一個。"]
  yuan_terms_offer_none1 --> yuan_terms_offer_end_warm
  yuan_terms_offer_plan1["他從第一個月，看到第三個月，翻…"]
  yuan_terms_offer_plan1 --> yuan_terms_offer_end_warm
  yuan_terms_offer_many1["有關係。如果是第一次，我就要多…"]
  yuan_terms_offer_many1 --> yuan_terms_offer_end_warm
  yuan_terms_offer_why1["……我想知道，出事的時候，你會…"]
  yuan_terms_offer_why1 --> yuan_terms_offer_end_warm
  yuan_terms_offer_end_warm["好，換你了。你放心還價，我不會…"]
```

### 顧慮：更好的人選（yuan_worry_backup）

```mermaid
flowchart LR
  yuan_worry_backup_open_warm["你問顧慮。我有一整本，封面還是…<br/>⋯<br/>簽了我以後，如果來了一個更好的…"]
  yuan_worry_backup_open_warm -->|"一起試鏡。誰適合，就誰演。"| yuan_worry_backup_test1
  yuan_worry_backup_open_warm -->|"給你。你先來的。"| yuan_worry_backup_you1
  yuan_worry_backup_open_warm -->|"多一個人選，公司比較安全。"| yuan_worry_backup_spare1
  yuan_worry_backup_open_warm -->|"你覺得，什麼叫更好？"| yuan_worry_backup_what1
  yuan_worry_backup_test1["所以，我也有可能輸。"]
  yuan_worry_backup_test1 --> yuan_worry_backup_end_warm
  yuan_worry_backup_you1["謝謝。可是先來的，不一定演得好。"]
  yuan_worry_backup_you1 --> yuan_worry_backup_end_warm
  yuan_worry_backup_spare1["安全。"]
  yuan_worry_backup_spare1 --> yuan_worry_backup_end
  yuan_worry_backup_what1["……好問題。我想了三秒，發現都…"]
  yuan_worry_backup_what1 --> yuan_worry_backup_end_warm
  yuan_worry_backup_end_warm["這題我存了很久。講出來，椅子好…"]
  yuan_worry_backup_end_warm --> yuan_worry_backup_end
  yuan_worry_backup_end["他把本子翻到下一頁，用手掌把摺…"]
```

### 顧慮：怎麼介紹我（yuan_worry_share）

```mermaid
flowchart LR
  yuan_worry_share_open["這裡夾了一張便條，不算在顧慮裡…<br/>⋯<br/>在我替公司賺到錢之前，你要怎麼…"]
  yuan_worry_share_open -->|"說你是我們的演員。"| yuan_worry_share_actor1
  yuan_worry_share_open -->|"說你是公司正在投資的人。"| yuan_worry_share_invest1
  yuan_worry_share_open -->|"等有作品了，再介紹。"| yuan_worry_share_wait1
  yuan_worry_share_open -->|"你想怎麼被介紹？"| yuan_worry_share_you1
  yuan_worry_share_actor1["沒有「之後會是」，也沒有「目前…"]
  yuan_worry_share_actor1 --> yuan_worry_share_end
  yuan_worry_share_invest1["投資。所以我會漲，還是會跌？"]
  yuan_worry_share_invest1 --> yuan_worry_share_end
  yuan_worry_share_wait1["了解。作品出來以前，我先不存在。"]
  yuan_worry_share_wait1 --> yuan_worry_share_end
  yuan_worry_share_you1["……許知遠，演員。就這樣。"]
  yuan_worry_share_you1 --> yuan_worry_share_end
  yuan_worry_share_end["他把便條對摺，夾回本子裡，夾得…"]
```

### 顧慮：沒有名字的工作（yuan_worry_name）

```mermaid
flowchart LR
  yuan_worry_name_open1["第二頁。有一種工作，錢不錯，但…<br/>⋯<br/>這種沒有名字的工作，你會幫我接…"]
  yuan_worry_name_open1 -->|"不接。小角色可以，沒有名字不行。"| yuan_worry_name_name1
  yuan_worry_name_open1 -->|"先問你。你點頭，我才接。"| yuan_worry_name_ask1
  yuan_worry_name_open1 -->|"會。公司也要付房租。"| yuan_worry_name_money1
  yuan_worry_name_open1 -->|"真的缺錢的時候會。我會先給你看帳。"| yuan_worry_name_share1
  yuan_worry_name_kept["你說過名字一定要有。如果對方說…"]
  yuan_worry_name_kept -->|"那就少賺三成。名字留著。"| yuan_worry_name_firm1
  yuan_worry_name_kept -->|"我會來問你要不要。"| yuan_worry_name_ask1
  yuan_worry_name_kept -->|"三成不少，可以考慮不放。"| yuan_worry_name_take1
  yuan_worry_name_name1["……你回答得比我還快。"]
  yuan_worry_name_name1 --> yuan_worry_name_end
  yuan_worry_name_ask1["問我，我可能會說好。我很會說好。"]
  yuan_worry_name_ask1 --> yuan_worry_name_end
  yuan_worry_name_money1["嗯。很實際。"]
  yuan_worry_name_money1 --> yuan_worry_name_end
  yuan_worry_name_share1["給我看帳？"]
  yuan_worry_name_share1 --> yuan_worry_name_end
  yuan_worry_name_firm1["他低頭找鉛筆，找了很久。鉛筆就…"]
  yuan_worry_name_firm1 --> yuan_worry_name_end
  yuan_worry_name_take1["你看，三成就可以買掉。"]
  yuan_worry_name_take1 --> yuan_worry_name_end
  yuan_worry_name_end["他在「署名」那兩個字下面畫了一…"]
```

### 顧慮：看不看得懂（yuan_worry_eye）

```mermaid
flowchart LR
  yuan_worry_eye_open1["第三頁。這題有點失禮，你可以不…<br/>⋯<br/>我試鏡失敗的時候，你看得出來，…"]
  yuan_worry_eye_open1 -->|"每一場我都去看，看完馬上跟你說。"| yuan_worry_eye_watch1
  yuan_worry_eye_open1 -->|"不一定。所以我會帶你去問看得懂的人。"| yuan_worry_eye_learn1
  yuan_worry_eye_open1 -->|"試鏡多少要看運氣。"| yuan_worry_eye_luck1
  yuan_worry_eye_open1 -->|"你不會失敗的。"| yuan_worry_eye_best1
  yuan_worry_eye_watch1["馬上？不用等我心情好一點？"]
  yuan_worry_eye_watch1 --> yuan_worry_eye_end
  yuan_worry_eye_learn1["你的意思是，你不懂的時候，會承…"]
  yuan_worry_eye_learn1 --> yuan_worry_eye_end
  yuan_worry_eye_luck1["嗯。我也常常這樣安慰人。"]
  yuan_worry_eye_luck1 --> yuan_worry_eye_end
  yuan_worry_eye_best1["你剛剛，把這一題演成喜劇了。"]
  yuan_worry_eye_best1 --> yuan_worry_eye_end
  yuan_worry_eye_end["就這三頁。後面是空白的，留給之…"]
```

### 方向：前兩個月（yuan_plan_three）

```mermaid
flowchart LR
  yuan_plan_three_open1["他走上舞台，站在記號上。燈光只…<br/>⋯<br/>好，從第一個月開始。"]
  yuan_plan_three_open1 -->|"兩場試鏡，日期、角色、導演都有。"| yuan_plan_three_dates1
  yuan_plan_three_open1 -->|"先挑角色，不挑大小。挑有得演的。"| yuan_plan_three_role1
  yuan_plan_three_open1 -->|"錢只夠半年。所以每一場都要選過。"| yuan_plan_three_honest1
  yuan_plan_three_open1 -->|"先上節目，讓大家認識你的臉。"| yuan_plan_three_star1
  yuan_plan_three_dates1["沒有咳嗽聲。他往前走了半步，離…"]
  yuan_plan_three_dates1 --> yuan_plan_three_then
  yuan_plan_three_role1["有得演的，是什麼意思？"]
  yuan_plan_three_role1 --> yuan_plan_three_then
  yuan_plan_three_honest1["半年。"]
  yuan_plan_three_honest1 --> yuan_plan_three_then
  yuan_plan_three_star1["他咳了一聲。很輕，但是很準。"]
  yuan_plan_three_star1 --> yuan_plan_three_then
  yuan_plan_three_then["第二個月呢？如果第一個月，一個…<br/>⋯<br/>他問得很平常。燈照在他的肩膀上…"]
  yuan_plan_three_then -->|"去問為什麼，改完再去試。"| yuan_plan_three_why1
  yuan_plan_three_then -->|"你有哪一樣，想重新學？"| yuan_plan_three_class1
  yuan_plan_three_then -->|"那就再等等看。"| yuan_plan_three_wait1
  yuan_plan_three_then -->|"那就去演路人甲的隔壁。"| yuan_plan_three_joke1
  yuan_plan_three_why1["你要去問喔。他們可能會覺得你很…"]
  yuan_plan_three_why1 --> yuan_plan_three_end_warm
  yuan_plan_three_class1["……唱歌。"]
  yuan_plan_three_class1 --> yuan_plan_three_end_warm
  yuan_plan_three_wait1["他咳了兩聲。"]
  yuan_plan_three_wait1 --> yuan_plan_three_end_warm
  yuan_plan_three_joke1["……路人甲還有隔壁喔。"]
  yuan_plan_three_joke1 --> yuan_plan_three_end_warm
  yuan_plan_three_end_warm["整段聽下來，我只有喉嚨有點乾。…"]
```

### 方向：側台的椅子（yuan_plan_side）

```mermaid
flowchart LR
  yuan_plan_side_open1["那這裡呢？簽了以後，我還要不要…<br/>⋯<br/>你先不要管我想聽什麼。"]
  yuan_plan_side_open1 -->|"手上這一檔演完再走。答應的，要演完。"| yuan_plan_side_own1
  yuan_plan_side_open1 -->|"明天就不要來了，那裡只會耽誤你。"| yuan_plan_side_quit1
  yuan_plan_side_open1 -->|"有空檔就來。你在這裡，會演得更好。"| yuan_plan_side_both1
  yuan_plan_side_open1 -->|"離開這裡，你最怕什麼？"| yuan_plan_side_ask1
  yuan_plan_side_own1["他們不會發現我不見的。"]
  yuan_plan_side_own1 --> yuan_plan_side_end
  yuan_plan_side_quit1["耽誤啊。"]
  yuan_plan_side_quit1 --> yuan_plan_side_end
  yuan_plan_side_both1["很少人會說，待在側台會變好。"]
  yuan_plan_side_both1 --> yuan_plan_side_end
  yuan_plan_side_ask1["怕我走了以後，戲還是照樣演。"]
  yuan_plan_side_ask1 --> yuan_plan_side_end
  yuan_plan_side_end["他把側台的小燈打開，又關掉。過…"]
```

### 方向：多拿的那一份（yuan_plan_money）

```mermaid
flowchart LR
  yuan_plan_money_open["戲我看完了。只是，還缺一個動機。<br/>⋯<br/>公司拿的那一份，要花在哪一場？"]
  yuan_plan_money_open -->|"試鏡前的排練。帳會給你看。"| yuan_plan_money_cost1
  yuan_plan_money_open -->|"每個月的試鏡。日期我排好給你。"| yuan_plan_money_plan1
  yuan_plan_money_cost1["排練室的錢啊。那是我每次都先省…"]
  yuan_plan_money_cost1 --> yuan_plan_money_end
  yuan_plan_money_plan1["有日期。好，這樣我就知道哪天不…"]
  yuan_plan_money_plan1 --> yuan_plan_money_end
  yuan_plan_money_end["他在合約空白的地方寫下「動機」…"]
```

### 回應：同意 85%（yuan_yes_top）

```mermaid
flowchart LR
  yuan_yes_top_open1["{asked}？<br/>⋯<br/>你會替我選哪一個？"]
  yuan_yes_top_open1 -->|"值得演的。錢，公司再想辦法。"| yuan_yes_top_role1
  yuan_yes_top_open1 -->|"兩個都講給你聽，你來選。"| yuan_yes_top_ask1
  yuan_yes_top_open1 -->|"有錢賺的。公司要先撐下去。"| yuan_yes_top_money1
  yuan_yes_top_open1 -->|"先看時間。不撞期，就兩個都去。"| yuan_yes_top_both1
  yuan_yes_top_role1["那公司的房租呢？"]
  yuan_yes_top_role1 --> yuan_yes_top_yes_mother
  yuan_yes_top_ask1["我可能會選錯喔。"]
  yuan_yes_top_ask1 --> yuan_yes_top_yes_mother
  yuan_yes_top_money1["合理。真的，很合理。"]
  yuan_yes_top_money1 --> yuan_yes_top_end
  yuan_yes_top_both1["你的第一個反應，是查行事曆。"]
  yuan_yes_top_both1 --> yuan_yes_top_yes_mother
  yuan_yes_top_yes_mother["好，我接。剩下的一成五，夠我買…"]
  yuan_yes_top_yes_mother --> yuan_yes_top_end
  yuan_yes_top_end["他看著那一格，看了很久，像在看…"]
```

### 回應：同意 75%～80%（yuan_yes_high）

```mermaid
flowchart LR
  yuan_yes_high_open1["{asked}。<br/>⋯<br/>如果我試鏡落選十次，第十一次，…"]
  yuan_yes_high_open1 -->|"會。落選的理由，我一個一個去問。"| yuan_yes_high_yes1
  yuan_yes_high_open1 -->|"一個月兩場。第十一次，在第六個月。"| yuan_yes_high_plan1
  yuan_yes_high_open1 -->|"要看那時候的狀況。"| yuan_yes_high_look1
  yuan_yes_high_open1 -->|"前面十次，你最在意哪一次？"| yuan_yes_high_ten1
  yuan_yes_high_yes1["他們會記住你的。不是好的那種。"]
  yuan_yes_high_yes1 --> yuan_yes_high_deal
  yuan_yes_high_plan1["你剛剛，真的算了。"]
  yuan_yes_high_plan1 --> yuan_yes_high_deal
  yuan_yes_high_look1["看狀況。"]
  yuan_yes_high_look1 --> yuan_yes_high_end
  yuan_yes_high_ten1["第一次。那時候，我還相信會有人…"]
  yuan_yes_high_ten1 --> yuan_yes_high_deal
  yuan_yes_high_deal["好，這個數字我接。你剛剛講的話…"]
  yuan_yes_high_deal --> yuan_yes_high_end
  yuan_yes_high_end["他在合約最下面寫了一個很小的「…"]
```
