# AI Usage (macOS)

Claude Code와 Codex의 구독 한도를 메뉴바에서 확인합니다. 두 서비스를 함께 표시하면 패널 왼쪽은 Claude, 오른쪽은 Codex입니다. 기본 설정은 자동입니다. 한 서비스만 사용 가능하면 해당 열만 표시합니다.

아래는 샘플 데이터로 캡처한 화면입니다. 우클릭 → 언어 / Language에서 한국어와 영어를 전환할 수 있습니다.

<img src="docs/images/menubar-light.png" width="220"> <img src="docs/images/settings-light.png" width="300">

<img src="docs/images/panel-light.png" width="480"> <img src="docs/images/panel-dark.png" width="480">

## 요구 사항

- macOS 14 이상
- Claude 표시 시 Claude Code CLI에 구독 계정으로 로그인
- Codex 표시 시 ChatGPT 구독 계정으로 로그인한 Codex CLI 필요. ChatGPT 앱에 포함된 CLI도 지원합니다.

## 빌드 / 실행

```bash
scripts/build-app.sh --run      # ~/Applications/AI Usage.app 생성 후 실행
swift test                      # 단위 테스트
.build/debug/ClaudeUsageBar --snapshot out/   # 실제 데이터로 패널·메뉴바 PNG 생성
```

## 데이터 출처

Codex는 로컬 `codex app-server`의 [account/rateLimits/read](https://developers.openai.com/codex/app-server/)로 5시간·주간 사용률과 리셋 시각을 조회합니다. 인증은 CLI가 관리합니다. 자동 모드에서는 양쪽을 확인합니다. 직접 지정하면 선택한 서비스만 조회하며 조회 주기와 수동 갱신 제한은 서비스별로 적용합니다.

### Claude

| 우선순위 | 출처 | 조건 | 얻는 것 |
|---|---|---|---|
| 1 | `GET api.anthropic.com/api/oauth/usage` (비공식) | CLI 토큰이 유효할 때, 기본 3분 주기 | 리셋 시각, 모델별 한도, 크레딧 금액까지 전부 |
| 2 | 데스크톱 앱 기록 `~/Library/Application Support/Claude/plan-usage-history.json` | 토큰이 만료됐고 기록이 30분 안일 때 | 5시간·주간 % (15분 단위) |
| — | `~/.claude/projects/**/*.jsonl` | 항상, 10초 주기 | 오늘 토큰 |

- 토큰은 키체인 `Claude Code-credentials`에서 `/usr/bin/security`로 **읽기만** 합니다. 앱이 토큰을 갱신하거나 다시 쓰지 않습니다. 토큰이 만료되면 터미널에서 `claude`를 실행할 때 CLI가 스스로 갱신합니다.
- 429를 받으면 5 → 10 → 20 → 30분으로 대기 시간을 늘리고, 앱을 다시 켜도 대기를 이어받습니다.
- 토큰은 디스크·로그에 남기지 않습니다(로그에서 `sk-ant-…`는 마스킹).

## 기능

- 기본 메뉴바에서 Claude 로고 옆은 5시간·주간·모델별 최고 사용률, OpenAI 로고 옆은 Codex 5시간·주간 사용률입니다. 공간이 부족하면 주간 사용률만 표시합니다.
- Claude 단독 메뉴바: 형식 4종(① 도넛만 / ② 도넛 + 숫자 / ③ 미니 도넛 3개 / ④ 도넛 + 숫자 3개, 기본 ④). ③·④가 노치 뒤로 가려지면 ②로 자동 축소
- AI 사용량 알림: 경고(85%) · 위험(95%) · 100% 도달 · 사용 속도 예측(60분 안에 한도) · 추가 크레딧 사용(Claude 전용). 리셋 주기마다 단계별 1회
- 설정(우클릭 또는 패널 ⋯ → 설정…): 조회 주기(2/3/5/10분), 메뉴바 형식, 로그인 시 자동 실행, 알림 기준치(80·95 / 85·95 / 90·98), 알림 테스트

## 앱 데이터

`~/Library/Application Support/ClaudeUsageBar/`: `state.json`(Claude), `codex-state.json`(Codex)의 마지막 조회 값·대기 상태, `alerts.json`(알림 기록), `app.log`(최근 200줄)

## 문서

- [docs/GUIDE.md](docs/GUIDE.md): 설치·사용·문제 해결 가이드
- [CLAUDE.md](CLAUDE.md): Claude Code로 빌드·수정할 때 참고하는 안내
