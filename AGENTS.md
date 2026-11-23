# PlayCash(플레이캐시) 프로젝트 규칙 (에이전트용)

## 작업 기록 및 로드맵 갱신 (필수)
- **모든 작업 시마다** 수행한 내용(코드 수정, UI 개선, 아키텍처·문서 변경, 브랜치 반영 등)을 **`docs/WORK_LOG.md` (및 관련 `.md` 문서)에 빠짐없이 누적 기록**하세요.
- 작업 계획과 진행 상황의 기준은 `ROADMAP.md` 입니다. 작업 전에 현재 단계와 "다음 할 일"을 확인하세요.
- 로드맵 항목(`P0-03` 등)에 해당하는 작업을 끝내면, 응답을 마치기 전에 반드시 아래를 실행해 체크하고 진행률을 갱신하세요.
  ```powershell
  powershell -NoProfile -File tool/roadmap.ps1 -Done <작업ID>
  # 또는 Node.js: node tool/roadmap.mjs --done <작업ID>
  ```
- 사용자가 외부 작업(키 발급, 계약, 상담, 사업자등록 등)을 끝냈다고 알려주면 같은 방법으로 체크하세요.
- 새로 필요한 작업이 생기면 해당 단계에 `- [ ] \`P<단계>-<번호>\` [유형] 내용` 형식으로 추가하고 스크립트를 실행하세요. 유형은 `개발`·`외부`·`법무`·`운영`·`결정` 중 하나입니다.
- `<!-- PROGRESS:START -->` ~ `<!-- PROGRESS:END -->` 영역과 `docs/roadmap.html` 은 스크립트가 생성하므로 직접 수정하지 마세요.
- 외부 준비물의 상세(선행 조건·리드타임·비용)는 `docs/EXTERNAL.md`, 기획 리스크는 `docs/PLAN_REVIEW.md`, 백엔드 설계는 `docs/BACKEND_ARCHITECTURE.md`, 법률·약관 검토는 `docs/LEGAL_AND_POLICY_REVIEW.md` 를 함께 갱신하세요.

## 코드 규칙
- 이코노미 수치(n 값)는 `lib/config/economy.dart` 에만 둡니다. (P1-10 이후에는 Remote Config)
- API 키·비밀값은 앱 코드와 Git에 넣지 않습니다.
- 보상 계산은 최종적으로 서버에서 합니다. 클라이언트 계산은 프로토타입 한정입니다.

## 토큰 최적화 및 세션 관리 (/compact 안전 보장)
- 과거 대화 히스토리를 길게 되짚으며 토큰을 낭비하지 마세요. 프로젝트의 공식 진실의 원천(Source of Truth)은 항상 `docs/WORK_LOG.md`와 `ROADMAP.md`입니다.
- 사용자가 `/compact`를 실행하거나 새 세션을 시작하여 대화 컨텍스트가 압축되더라도, `docs/WORK_LOG.md`의 마지막 단계와 `ROADMAP.md`의 "다음 할 일"을 읽어 작업 연속성을 지체 없이 100% 복원하세요.
- 매 작업 시 `docs/WORK_LOG.md` 누적 기록을 철저히 유지하여, 언제 `/compact`가 실행되어도 작업 누락이나 개발 지연이 발생하지 않도록 합니다.
