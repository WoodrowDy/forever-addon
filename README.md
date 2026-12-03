# BiSFit

WoW 포에버에서 **직업 방어구만 입으면 혼합 BiS와 성능이 얼마나 달라질까요?** BiSFit은 같은 전문화의 프리레이드 장비 세트를 좌우로 비교합니다. 현재 주술사와 드루이드를 지원하며 필요에 따라 지원 직업을 늘릴 예정입니다. 추천 범위는 현재 데이터에 수록된 후보 세트입니다.

## 설치하고 첫 비교

특성 등급별 최신 측정 데이터는 GitHub Actions의 성공한 **Refresh BiSFit gear and measurements** 실행에서 **Artifacts → BiSFit-tested-build**를 다운로드합니다. 일반 빌드는 저장소에 커밋된 측정 데이터를 포함합니다. 내려받은 압축 안의 `BiSFit-<버전>.zip`을 풀어 `World of Warcraft/_forever_/Interface/AddOns/BiSFit/BiSFit.toc`가 되게 합니다. 게임을 다시 실행한 뒤 채팅에 `/bis`를 입력합니다.

1. `/bis`에서 전문화를 선택합니다. 왼쪽은 주술사 **사슬만** 또는 드루이드 **가죽만**, 오른쪽은 **혼합 허용**입니다. 재질 제한은 머리·어깨·가슴·손목·손·허리·다리·발에 적용합니다.
2. 두 열은 같은 적중 목표를 씁니다. 현재 캐릭터의 적중 특성을 읽으면 자동 적용합니다. 수동 포인트는 **특성 수동 적용**, 장비 목표만 바꿀 때는 **조회**를 누르세요. **내 특성 복귀**로 자동 설정을 다시 사용할 수 있습니다.
3. 아이템을 좌클릭하면 해당 부위의 EP 순위와 교체 후보를 봅니다. 우클릭하면 그 열에만 한 부위를 고정합니다. 고정은 캐릭터의 전문화별로 저장됩니다. 기존 공통 고정은 양쪽에 각각 복사됩니다.

## 심크와 BiSFit은 언제 쓰나요?

개인 심크는 내 착용 장비와 전체 특성으로 전투를 모의할 때 사용합니다. BiSFit은 **“내가 구한 어깨를 쓰면서 사슬만 입으면 혼합에 비해 몇 DPS 차이일까?”** 같은 파밍 결정을 돕습니다. 왼쪽 어깨만 고정하면 오른쪽에는 고정 없는 혼합 추천이 남습니다. EP는 부위 후보를 찾는 점수이고, 두 열의 차이는 전체 세트의 기대 DPS입니다.

BiSFit은 WoWSims Forever를 사용합니다. 딜 전문화의 표준 빌드에서 선택한 적중 특성 등급만 바꿔 같은 행동 우선순위와 전투 조건으로 측정합니다. 이 비교 프로필에서는 다른 특성 포인트를 재분배하지 않습니다. 순위는 수록된 측정 후보 안에서 정합니다. 창 아래에서 현재 등급·고정·재질 조건에 남은 측정 후보 수를 확인할 수 있습니다. 0.3.15-alpha에 동봉한 초기 데이터는 기존 참조 등급과 추가 측정한 대표 후보를 포함합니다. 전체 갱신은 고정 아이템별로 다른 부위를 재탐색한 후보를 추가하고 적중 등급별로 측정합니다. 예전 측정 파일에 해당 등급이 없으면 미측정으로 표시합니다. [SimulationCraft 행동 우선순위](https://github.com/simulationcraft/simc/wiki/ActionLists)

## 적중과 재질

목표를 충족한 후보 중 역할별 성능이 가장 높은 세트를 고릅니다. 달성할 수 없으면 부족분이 가장 작은 후보를 표시합니다. 현재 고정·제외 조건에서 순수 재질의 등록 장비 최대 적중이 목표보다 낮으면 **사슬만으론 2.2%p 부족 · 안돼 돌아가~**처럼 별도로 안내합니다. 고정·제외 조건을 만족하는 후보 자체가 없으면 **조건에 맞는 후보 없음**을 표시합니다.

| 역할 | 레이드 목표 | 적중 특성 |
| --- | --- | --- |
| 고양 / 정기 | 근접 8% / 주문 17% | 해일의 집중 1점당 1%p, 최대 5점 |
| 표범·곰 / 조화 | 근접 8% / 주문 17% (곰은 생존 평가를 위해 장비 목표 기본값 0%) | Nature’s Reach 1점당 2%p, 최대 2점 |
| 복원 주술사 / 회복 드루이드 | 치유 기준 | 장비 적중 조건 생략 |

장비의 기본 적중 평점 10을 1%로 환산합니다. 종족·공대 보정이나 세트 보너스로 확보하는 적중은 직접 입력에서 조정하세요. 특성 API를 사용할 수 없는 클라이언트에서는 포인트를 직접 입력하세요.  [공격대 적중과 직업별 보정](https://www.method.gg/wow-forever/how-does-hit-chance-work-in-wow-forever) · [WoWF 고양](https://wowf.io/ko/bis/shaman/enhancement) · [WoWF 정기](https://wowf.io/ko/bis/shaman/elemental)

**내 특성 복귀**으로 현재 포인트를 읽거나, 다른 빌드의 포인트를 입력해 **특성 수동 적용**을 누르세요. 직접 입력한 장비 적중 목표는 그대로 사용합니다.

## 수치 읽기

아이템 툴팁의 **EP**는 측정할 후보를 추리는 능력치 점수입니다. 양쪽 열의 **DPS·TMI·지속 HPS**는 세트 전체의 평가값입니다. 데이터 갱신 때 계산하고 게임에서는 저장된 결과를 조회합니다.

| 역할 | 지원 전문화 | 장비 평가 기준 |
| --- | --- | --- |
| 탱 | 야성 드루이드(곰) | 세트당 180초 전투를 256회 측정합니다. 6초 동안 받은 피해가 얼마나 집중되는지 나타내는 TMI가 낮은 순입니다. 동점이면 초당 받은 피해가 적은 세트를 선택합니다. |
| 딜 | 고양·정기 주술사, 조화·야성(표범) 드루이드 | 평균 5분(4~6분) 단일 대상 전투에서 평균 DPS가 높은 순입니다. 네 딜 전문화 모두 장비 세트당 1,600회 측정합니다. |
| 힐 | 복원 주술사, 회복 드루이드 | 180초간 마나로 감당할 수 있는 지속 HPS가 높은 순입니다. 5초당 고정 마나 회복량(MP5)과 전투 종료 시 남는 마나도 표시합니다. |

하단의 **혼합 대비**는 왼쪽 세트 값에서 오른쪽 값을 뺀 차이입니다. 예를 들어 고술의 −3 DPS는 사슬 쪽의 기대 DPS가 3 낮다는 뜻입니다. 능력치 차이는 아이템 기본 수치의 합으로, 적중은 평점으로 표시합니다. **계산 기준 ⓘ**에서 측정 조건과 딜 세트의 표준오차를 확인할 수 있습니다.

**파밍 비교** · 서로 다른 장비 줄은 ↔로 표시합니다. 양쪽이 적중 목표를 충족하면 오른쪽 비교 패널에 전체 세트의 DPS 차이·백분율·교체 부위 수를 표시합니다. 왼쪽이 순수 직업 방어구 세트이면 계산 기준에서 나머지 장비를 그대로 두고 한 부위만 교체했을 때 적중을 유지하며 얻을 수 있는 최대 측정 DPS 이득도 볼 수 있습니다. 계산 기준에서 바뀐 부위와 각 열의 획득 가능 목록 기준 최대 장비 적중을 확인할 수 있습니다. 고정 장비와 제외 조건도 최대치 계산에 반영합니다. 임시 미리보기는 최대치 계산에서 제외합니다.

일반 조회의 근접한 딜 후보는 데이터 갱신 때 서로 다른 난수로 세트당 6,400회 추가 측정합니다. 계산 기준의 약 95% 오차 범위는 추가 측정에서 얻은 두 평균의 차이에 대한 값입니다. 슬롯을 고정하거나 미리보기로 선택한 조합에는 추가 측정값이 없을 수 있습니다.

## 데이터 출처

두 직업 모두 WoWSims Forever의 아이템 DB를 사용합니다. 등록한 프리레이드 획득처와 확인된 제작품에서 후보를 추리며, 아이템별 획득처는 게임 툴팁에서 확인할 수 있습니다. [획득처·직업별 대조 목록·계산 근거](SOURCES.md)

## 업데이트와 배포

- **코드 변경 검증** · PR과 `main` 푸시에서 Lua 테스트를 실행하고 커밋에 포함된 데이터로 설치 ZIP을 만듭니다.
- **데이터 갱신** · Actions가 활성화된 저장소의 기본 브랜치에서 매주 월요일 06:17(한국 시간)에 WoWSims 데이터를 다시 받아 계산합니다. 수동 실행 시 커밋을 지정할 수 있습니다. 새 던전이나 페이즈는 획득처와 제작 재료를 확인한 뒤 `dev/catalog.ts`에 추가합니다.
- **갱신 결과 보관** · 주간 실행 기록의 `BiSFit-tested-build` 아티팩트에서 `BiSFit-<버전>.zip`을 꺼냅니다. 그 안의 `Data.lua`, `PlannerData.lua`, `HitCaps.lua`, `ConfirmedDPS.lua` 네 파일을 함께 저장소 루트에 반영하고 PR로 커밋하면 다음 설치 ZIP에도 같은 데이터가 포함됩니다.
- **공개 배포** · 게임에서 쓸 때와 CurseForge에서 배포할 때 모두 설치 ZIP을 씁니다. 개발 중에는 ZIP을 직접 풀어 포에버 클라이언트에서 확인할 수 있습니다. 현재 워크플로는 설치 ZIP을 생성하며 CurseForge 게시는 별도로 진행합니다.

[WoWSims Forever](https://github.com/wowsims/forever) · [CurseForge 제출 안내](https://support.curseforge.com/support/solutions/articles/9000197241-creating-and-submitting-a-project)

<details>
<summary>개발 환경에서 데이터 계산 재현하기</summary>


이번 데이터의 WoWSims 리비전은 `a73af7145111ce19c621e3b5f678553adf326907`입니다. Node 24, Go와 protoc, protoc-gen-go, Lua 5.1, Python 3가 필요합니다. Go 버전은 해당 WoWSims 리비전의 go.mod를 따릅니다. 아래 명령은 BiSFit 저장소 루트에서 실행합니다.

```sh
git clone https://github.com/wowsims/forever.git ../wowsims-forever
git -C ../wowsims-forever checkout a73af7145111ce19c621e3b5f678553adf326907
addon_dir="$(pwd)"
(
  cd ../wowsims-forever
  go install google.golang.org/protobuf/cmd/protoc-gen-go@"$(go list -m -f '{{.Version}}' google.golang.org/protobuf)"
  export PATH="$(go env GOPATH)/bin:$PATH"
  make sim/core/proto/api.pb.go
  go build -tags=with_db -o "$addon_dir/measure" "$addon_dir/dev/measure.go"
)
node dev/refresh.ts ../wowsims-forever ./measure
python3 dev/planner_data.py ../wowsims-forever/assets/database/db.json ./measure
node dev/hit_caps.ts ../wowsims-forever/assets/database/db.json
python3 dev/confirm_dps.py ../wowsims-forever ./measure
for shard in $(seq 0 15); do
  python3 dev/rank_shards.py "$shard" ../wowsims-forever ./measure || exit 1
done
python3 dev/rank_shards.py merge
lua5.1 dev/test.lua
python3 dev/package.py
```

`Data.lua`는 모든 계산이 성공한 뒤 교체됩니다. 고술·정술의 측정 엔진, 복술 주문 수치와 선별한 획득처의 근거는 [SOURCES.md](SOURCES.md)에 있습니다. 설치 ZIP에는 게임에서 쓰는 파일과 출처 고지만 포함합니다.

</details>

장비를 좌클릭하고 **커스텀 · 전체 EP 순위**를 열면 현재 열의 장비에서 시작합니다. 선택한 전문화와 재질·획득 조건에서 착용 가능한 아이템을 기본 EP 순으로 한 페이지에 10개씩 보여줍니다. 아이템을 누르고 **다음 부위**로 이동하면 여러 부위를 연속으로 교체할 수 있습니다. 커스텀 조합은 캐릭터별로 전문화·열·필터·고정 조건에 따라 저장됩니다. 장비 적중은 교체 즉시 합산하며, 현재 특성으로 측정된 동일 조합이 있을 때만 성능 수치를 표시합니다.

고술 적중 특성 5점에서는 장비 적중 목표가 3%입니다. 사슬·혼합과 평판·T0.5 조건별로 3%대 장비 조합도 측정 후보에 넣습니다. 목표를 충족한 후보의 순위는 평균 DPS로 정하므로 적중이 더 높은 조합도 선택될 수 있습니다.

데이터 갱신 시 드루이드 네 역할의 기준 측정과 후속 측정을 각각 8개 작업으로 나눕니다. 기준 측정 결과를 모아 전체 후보에서 후속 측정 대상을 고르고, 두 단계 모두 모든 후보 결과가 갖춰져야 설치 ZIP을 만듭니다.
