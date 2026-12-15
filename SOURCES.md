# 데이터 출처

현재 전체 갱신은 WoWSims Forever의 같은 커밋에서 엔진, 아이템 ID, 능력치와 착용 조건을 읽습니다. 획득처는 아래 자료를 대조해 보완합니다. [현재 기준 버전](https://github.com/wowsims/forever/tree/18192025abbbbe83425f7c38a23772078621490f)

### 최초 릴리스 자료

- [고정된 WoWSims 리비전](https://github.com/wowsims/forever/tree/a73af7145111ce19c621e3b5f678553adf326907)
- [아이템 DB](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/assets/database/db.json)
- [고양·정기 기본 전투 프로필](https://github.com/wowsims/forever/tree/a73af7145111ce19c621e3b5f678553adf326907/ui/specs/shaman)
- [포에버 세트 효과 구현](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/sim/common/forever/items_sets.go)
- [검투사 세트의 공포 적중 감소](https://www.forever-xp.com/items/11726/) 및 [그리즐의 사슬 어깨, 고로쉬의 사슬 갑옷](https://wowtbc.gg/warcraftforever/loot-tables/dungeons/blackrock-depths/)
- [포에버 고술 던전·퀘스트·양손 무기](https://www.wowhead.com/forever/guide/classes/shaman/enhancement/bis-gear), [포에버 정술 장비](https://wowforever.be/bis/forever/preraid/shaman-elemental/), [포에버 복술 장비](https://wowforever.be/bis/forever/preraid/shaman-restoration/)
- [T0.5 특성별 보상 및 마지막 단계 평판 조건](https://conquestcapped.com/guides/wow-forever/wow-forever-tier-0-5-questline/)
- [빛바랜 언더마인화와 픽스 시직스](https://www.wowhead.com/forever/guide/currency/tarnished-undermine-real-overview)
- [간수 임판 전리품](https://www.wowhead.com/forever/npc=247206)
- [대장기술 제조법 및 재료](https://www.wowhead.com/forever/guide/professions/blacksmithing/overview)와 [공격대 재료 Malleable Essence of Nature](https://wowforever.ninja/items/274030-malleable-essence-of-nature/). 숲 수호자의 도끼는 이 재료를 소모하여 프리레이드 후보에서 제외했습니다.
- [포에버 가죽세공 재료](https://warcraftforever.games/professions/leatherworking) 및 [Pristine Scale 획득처](https://warcraft.wiki.gg/wiki/Pristine_Scale)
- [하급 치유의 물결 6단계의 기본 수치와 치유 계수](https://wowforeverbuilder.com/classes/shaman/spells/lesser-healing-wave/), [정화 및 해일의 집중 효과](https://lorddemonos.github.io/wow-forever/healing/shaman/)

게임 안 캐릭터 장비·인벤토리 또는 유저 로그를 외부로 전송하는 기능은 없습니다. 아이템 이름과 툴팁은 가능하면 실행 중인 게임 클라이언트에서 읽습니다.

## 1단계 공격대 및 티어 1

2026년 12월 15일 한국 시간 기준으로 하이잘 정상(16597), 지하 심굴(16871), 오닉시아의 둥지(2159)의 드롭 목록과 아이템 레벨 상향을 반영했습니다. 능력치는 WoWSims DB의 기본 스케일을 사용합니다. [공식 적용 공지](https://us.forums.blizzard.com/en/wow/t/wow-forever-raid-items-update-incoming/2447823/389) · [획득처 갱신](https://github.com/wowsims/forever/pull/1571) · [핫픽스 114977](https://github.com/wowsims/forever/pull/1582)

- DB에 획득처가 없는 경우에만 별도 목록의 보스 정보를 사용합니다. 교체 후보와 추천 순위는 애드온에서 계산합니다. [하이잘 전리품](https://www.wowhead.com/forever/guide/raids/hyjal-summit/rewards-loot-item-levels) · [하이잘 보스별 목록](https://wowtbc.gg/warcraftforever/loot-tables/raids/hyjal-summit/) · [하이잘 공략](https://www.icy-veins.com/wow-forever/hyjal-summit-overview) · [오닉시아](https://www.icy-veins.com/wow-forever/onyxia-boss-guide)
- 주술사 세트 2109~2111과 드루이드 세트 2112~2115의 토큰 교환 장비 42개를 포함합니다. 머리 68, 어깨·손·발 70, 가슴·다리 72레벨입니다. 부위 간 공통 착용 한도가 적용되는 60레벨 제작 장비 28개는 제외합니다. [티어 1 교환 방식](https://www.wowforeveraddon.com/raids/tier-sets/)
- 두 범위에서 드루이드의 장창을 허용합니다. 보조 무기 전용 단검·장착 무기 13399, 17738, 18392는 두 직업에서 제외합니다. [무기 숙련 안내](https://www.wowhead.com/forever/guide/classes/weapon-trainer-skill-locations)
- 티어를 포함한 발동·사용 효과는 측정 엔진이 지원하는 범위에서 반영합니다. 예를 들어 Old Gloomlurker Eye(278419)의 사용 효과는 이 버전의 엔진에서 제외됩니다. [사용 효과 구현](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/common/forever/stat_bonus_cds_auto_gen.go#L454)

## 적중과 드루이드 EP

- 고정한 엔진의 주문 데이터에서 해일의 집중(16179)은 1점당 1%p, 자연의 테두리(16819)는 1점당 2%p의 근접·주문 적중을 부여합니다. 드루이드의 0/2·1/2·2/2는 각각 0·2·4%p입니다. [주술사 등급별 값](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/core/spelldata/spells_auto_gen.go#L40380) · [드루이드 등급별 값](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/core/spelldata/spells_auto_gen.go#L40402)
- 레이드 비교 기준과 특성별 보정은 [Method](https://www.method.gg/wow-forever/how-does-hit-chance-work-in-wow-forever), [WoWF 주술사](https://wowf.io/en/talents/shaman), [WoWF 드루이드](https://wowf.io/en/talents/druid)를 참조합니다.
- 조화는 [WoWSims PreBiSEpWeights](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/ui/specs/druid/balance/presets.ts), 표범은 [CatEp / BearEp](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/ui/specs/druid/feral_ep.ts)의 장비 기본 능력치와 무기 DPS를 사용합니다. 곰은 BearEp의 방어 성분만 후보 선별에 씁니다. 회복 드루이드의 지속 HPS는 단일 주문·고정 MP5 모델입니다.

- [WoWSims 드루이드 역할 프로필](https://github.com/wowsims/forever/tree/a73af7145111ce19c621e3b5f678553adf326907/ui/specs/druid), [TMI 산식](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/sim/core/metrics_aggregator.go), [치유의 손길 주문 9889 수치](https://github.com/wowsims/forever/blob/a73af7145111ce19c621e3b5f678553adf326907/sim/core/spelldata/spells_auto_gen.go)

## 후보 선별과 측정 조건

딜 전투의 기준 시간(300초)과 변동 폭(±20%)은 [SimulationCraft 전투 옵션](https://github.com/simulationcraft/simc/wiki/Options)에 맞췄습니다. WoWSims Forever는 각 반복에서 범위 내 전투 시간을 난수로 선택합니다. 특성·기술·발동·행동 우선순위와 DPS 결과는 WoWSims Forever 기준입니다.

두 직업은 같은 WoWSims DB와 페이즈·레벨·품질·획득처 기준을 사용합니다. 드루이드의 가죽·천, 반지·장신구 쌍, 무기와 우상은 독립적으로 수집합니다. WOWF 비교 목록에서 누락된 아이템은 갱신 로그에 역할·부위·ID·첫 제외 사유를 남깁니다. 자동 수집 범위는 등록한 획득처에 한정되며 제작품은 확인한 목록을 사용합니다. 드루이드는 적중 평점과 다른 재질 수별로 EP 상위 조합을 생성하고, 재질 수와 1% 간격의 적중 목표별 상위 2개를 모아 실제 평가합니다. 순위·고정·교체는 수록된 최종 후보 내에서 지원합니다. 표본 수에 따른 측정 오차가 있습니다.

아이템 툴팁 EP는 후보 선별용 점수입니다. 곰은 기존 가중치에서 방어 능력치만 사용합니다. 회드는 치유력·고정 MP5·지능에 각각 1·1.86·0.77의 선별 가중치를 둡니다. 이 가중치는 제작자가 설정한 근삿값입니다.

복술은 기존 참조 빌드의 하급 치유의 물결 6단계, 회드는 무특성 치유의 손길 10단계(기본 평균 1946.4, 치유력 계수 1, 기본 3.5초, 마나 755)로 비교합니다. 회드 엔진은 장비 능력치만 제공하므로 두 힐러의 지속 HPS는 애드온의 단일 주문 계산값입니다. 고정 MP5를 초당 균등 회복으로 처리하고 초과 치유, 정신력 회복, 소모품, HoT 중첩, 발동에 의한 마나 수급은 제외합니다. 종료 마나는 해당 조건의 추정치입니다.

`self-buffs-v2` 데이터는 장비와 해당 전문화의 자체 효과를 기준으로 합니다. 딜러는 타우렌 60레벨, 단일 63레벨 우두머리, 평균 300초(±60초), 무마부, 세트당 1,600회로 비교합니다. 같은 전문화의 후보는 동일한 행동 우선순위를 사용합니다. 다른 캐릭터가 주는 버프·디버프와 음식·영약·물약은 제외합니다. 비교 창의 **계산 기준**에서 데이터에 기록된 조건을 확인할 수 있습니다. 기존 동봉 데이터에는 이전 측정 조건이 표시됩니다.

하급 치유의 물결 6단계를 단일 대상에게 연속 시전한다고 가정합니다. 평균 기본 치유 820, 치유력 계수 0.429, 기본 시전 1.5초, 마나 380을 사용합니다. 정화 5점과 해일의 집중 5점을 적용하며 평균 1회 치유량에 주문 극대화, 시전 HPS에 주문 가속이 반영됩니다. 1회 마나는 361입니다. 초과 치유, 물의 보호막, 일시 발동, 연쇄 치유는 이 수치에서 제외됩니다.

두 직업의 장비 ID와 기본 획득처는 고정 버전의 WoWSims 아이템 DB에서 가져옵니다. 던전·보스, 퀘스트, 제작, 상인·평판 후보의 포함 조건과 개별 보완 출처는 저장소에서 확인할 수 있습니다. [공통 선별 기준](dev/catalog.ts) · [드루이드 수집기](dev/druid_catalog.ts)

드루이드 장비의 독립 대조 목록은 역할별 WOWF.IO 페이지입니다. [조화](https://wowf.io/ko/bis/druid/balance) · [표범](https://wowf.io/ko/bis/druid/feral-dps) · [곰](https://wowf.io/ko/bis/druid/feral-tank) · [회복](https://wowf.io/ko/bis/druid/restoration)

주술사 초기 목록은 WoWSims Forever의 페이즈 1 아이템과 획득 경로에서 선별한, 아이템 레벨 48 이상의 고정 능력치 희귀·영웅 장비입니다. 검은바위 나락·첨탑, 스칼로맨스, 스트라솔름, 혈투의 전장, 마라우돈의 지정 보스와 검은아귀 요새 등 확인한 개별 경로를 담았습니다. 일부 제작품, 양 진영 공통 보상, 평판, 던전 화폐 상점, 주술사 T0.5 연퀘도 포함합니다. 랜덤 수식어 아이템, 확인 전인 획득처, 공격대 재료가 필요한 제작품은 범위 밖입니다. 구간별 연퀘 보상은 해당 특성용 버전을 선택합니다.

장신구와 반지 쌍, 양손 또는 한손+보조장비를 하나의 선택 단위로 만듭니다. 고유 착용, 동일 제한 분류, 서로 배타적인 퀘스트 장신구를 검사합니다. 각 특성의 스탯 가중치로 후보를 좁힌 뒤 적중·숙련 상한을 고려해 세트를 구성합니다. 후보를 교체하고 주요 세트를 따로 시험한 뒤, 실측 상위 조합의 부위를 다시 결합해 평가합니다. **표시 순위는 이 탐색으로 평가한 조합 내 순위**입니다. 조건이나 고정 장비를 바꾸면 게임 안에서는 이미 평가한 전체 세트에서 다시 선택합니다.

### WoWF 고양 추천과의 대조

[WoWF 고양 추천](https://wowf.io/ko/bis/shaman/enhancement)의 장비는 아이템별로 수록 조건을 대조합니다. 제공된 추천 화면과 WoWSims DB에서 확인한 성난하늘 투구(20134)와 강력한 오우거의 부적목걸이(22150)는 퀘스트 보상으로 포함합니다. 같은 화면의 대지매듭 망토(21187)와 대지력의 고리(21182)는 기준 DB의 페이즈가 2여서 페이즈 1 비교에서 제외합니다. 사이트와 DB의 가용 범위가 다를 수 있습니다. 확인된 13개 아이템과 양손 무기 구성을 함께 고정하고, 남은 망토·반지 두 자리는 기존 측정 후보의 조합으로 보완해 별도 측정합니다.

네 딜 전문화는 초기 후보를 기준 빌드로 측정한 뒤 공통 규칙으로 방어구 교체 후보를 확장합니다. 역할별 장비 적중 목표의 양 끝(고술 3·8%, 정술 12·17%, 조화 13·17%, 표범 4·8%)에서 직업 재질만/혼합 허용 각각의 선두를 고릅니다. 목표 미달이면 부족분이 가장 작은 후보를, 그 안에서는 평균 DPS가 높은 후보를 우선합니다. 최대 네 선두에서 한 번씩 가능한 같은 부위 방어구 및 같은 세트 조합을 생성하고, 중복을 제거한 뒤 측정합니다. 초기 후보·획득처·착용 가능 여부에는 직업별 규칙이 적용됩니다. 이 탐색은 가능한 모든 장비 조합의 전수조사는 아닙니다.

WoWF의 [고양 부위별 후보](https://wowf.io/en/bis/shaman/enhancement)에 있는 데빌사우루스 장갑·다리, 전투곰 다리, 나무구렁 허리·장갑도 가죽세공 후보로 수록합니다. [데빌사우루스 재료](https://timesaver.gg/blog/wow-forever-devilsaur-leather-farm) · [나무구렁 장갑 재료](https://www.wowhead.com/forever/spell=23704/timbermaw-brawlers)

2026-11-25 영문 WoWF 페이지에서 Painweaver Band를 사용한 추천 세트도 동일한 고술 참조 빌드에서 별도로 대조했습니다. 슬롯 순서의 ID는 `20134,15411,227019,13340,252484,22668,19049,272410,15065,275618,21182,13098,13965,11815,19169,0,22395`입니다. WoWSims 장비 적중은 1%, 4~6분 × 1,600회의 평균은 812.34 DPS입니다. 대지력의 고리·손목·일몰이 기준 DB의 페이즈 2이므로 이 완성 세트는 프리레이드 추천 후보에 포함하지 않습니다.

## 적중 가능 범위와 딜 재측정

등록된 착용 가능 아이템을 부위별로 묶고, 반지·장신구 쌍과 무기 조합에서 고유 착용 및 상호 배타 보상을 검사합니다. 최대 적중은 등록 장비와 적중 세트 효과를 함께 고려합니다. 장비 한 부위를 고정한 경우에는 해당 부위가 포함된 조합의 상한을 계산합니다. 여러 부위를 고정한 경우에는 측정된 후보만 비교하고 전체 장비의 이론 상한은 표시하지 않습니다. 반지·장신구는 수록된 칸 순서로 고정합니다.

세트 121·122·143·2111·2114의 발동 부위 수와 효과를 적중 평점 단위로 관리합니다. 실제 시뮬레이션에는 장비 ID만 전달합니다. 후보 선별, 교체 EP와 화면의 적중 계산에 같은 세트 조건을 사용합니다. [세트별 기준](dev/hit_sets.json) · [던전 세트](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/common/forever/items_sets.go) · [제작 세트](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/common/forever/item_sets_auto_gen.go) · [주술사 티어](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/shaman/item_sets.go#L120) · [드루이드 티어](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/sim/druid/item_sets.go#L36)

평균 DPS의 순위는 1,600회 측정값으로 계산합니다. 각 딜 전문화의 기준 특성 등급에서 0부터 레이드 목표까지 1% 단위 장비 목표로 조회하고 기본 필터에서 서로 다른 추천 세트의 차이가 양쪽 표준오차 합의 두 배 이내면 각 세트를 독립 난수로 6,400회 다시 측정합니다. 이 확인용 표본은 최초 순위 선정에 쓰이지 않습니다. 두 독립 평균 차이의 약 95% 오차 폭은 1.96 × √(SE₁² + SE₂²)입니다. 고정·미리보기에서 처음 등장한 후보는 확인용 표본이 없을 수 있습니다.

## 전체 갱신의 기준 버전

`self-buffs-v2`는 WoWSims Forever 커밋 `18192025abbbbe83425f7c38a23772078621490f`으로 엔진·아이템 DB·특성 트리·역할별 행동 순서를 고정합니다. 적중 특성에 맞는 51점 딜 빌드는 BiSFit에서 별도로 구성·검증합니다. 게임이 업데이트되면 변경 사항을 대조한 뒤 리비전과 레퍼런스를 함께 올립니다. 원본 WoWSims 라이선스는 `dev/WoWSims-LICENSE`에 있습니다. [고정한 WoWSims 소스](https://github.com/wowsims/forever/tree/18192025abbbbe83425f7c38a23772078621490f) · [포에버 공식 드루이드 변경 사항](https://us.forums.blizzard.com/en/wow/t/2403040/16) · [기준 빌드와 특성 검증](dev/talent_profiles.py)

2026-12-15의 프리레이드 후보는 주술사 505개, 드루이드 405개입니다. 공격대를 포함하면 주술사 737개, 드루이드 586개입니다. Hedgecutter(18498)와 Treant's Bane(18538)의 발동 빈도는 각각 분당 2.05회로 조정됐고, Draconic Infused Emblem(22268)은 고유 착용으로 처리합니다. [아이템 DB](https://github.com/wowsims/forever/blob/18192025abbbbe83425f7c38a23772078621490f/assets/database/db.json)

2026-12-10 갱신에서는 스칼로맨스 획득처가 등록된 Gravetoll Gavel (276069), Soulwoven Drape (276072), Band of the Damned (276073)가 두 직업의 프리레이드 후보에 추가됩니다. 기존 후보 중 5초당 생명력 회복이 추가된 장비는 Savage Gladiator Leggings (+6), Blood-Etched Blade (+8), Ring of Demonic Potency (+12), Stoneflower Staff (+18)입니다. 고양·정기·조화·표범·곰의 행동 순서도 같은 커밋의 기본 설정을 따릅니다. [아이템 DB](https://github.com/wowsims/forever/blob/32522a2dbc7c1145a71bed2e805a659fd16454b4/assets/database/db.json)

2026-12-11 기준 프리레이드 후보는 주술사 508개, 드루이드 404개입니다. 전날과 아이템 목록 및 기본 능력치가 같습니다. 이 목록은 스칼로맨스 추가 장비 3종을 포함합니다. 공격대 드롭과 티어 1 장비는 프리레이드 획득처 범위에서 제외합니다. [WoWSims 변경 내역](https://github.com/wowsims/forever/compare/32522a2dbc7c1145a71bed2e805a659fd16454b4...694f13b3920baf8084ceea7947a86520f9c90bbe)
