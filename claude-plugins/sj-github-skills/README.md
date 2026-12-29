# sj-github-skills

GitHub 공개 저장소 5곳에서 골라 묶은 Claude 스킬 14종입니다. 2026-12-29 기준 각 저장소의 최신 커밋에서 폴더째 그대로 복사했고, 스킬 본문은 고치지 않았습니다.

## 들어 있는 스킬

### 업무 문서 (7종)

| 스킬 | 이럴 때 | 출처 |
|------|---------|------|
| `process-doc` | 현장 시공 절차, 발주·견적 절차를 SOP와 담당표(RACI)로 정리 | anthropics/knowledge-work-plugins · operations |
| `vendor-review` | 가구 공장, 자재 업체를 비용·위험 기준으로 비교하고 협상 포인트 정리 | anthropics/knowledge-work-plugins · operations |
| `status-report` | 대표 보고용 주간·월간 현황 보고서 | anthropics/knowledge-work-plugins · operations |
| `draft-response` | A/S 안내, 공정 지연·불가 통보 등 고객 응대문 초안 | anthropics/knowledge-work-plugins · customer-support |
| `write-spec` | 앱 기능 아이디어를 목표·비목표·수용 기준이 있는 기획서로 정리 | anthropics/knowledge-work-plugins · product-management |
| `doc-coauthoring` | 제안서, 교육 자료 같은 긴 문서를 단계별로 함께 작성하고 독자 관점으로 검증 | anthropics/skills |
| `theme-factory` | PPT, PDF, HTML 산출물에 색·글꼴 테마 10종 적용 | anthropics/skills |

### 웹앱 개발 (7종)

| 스킬 | 이럴 때 | 출처 |
|------|---------|------|
| `supabase` | Supabase 작업 전반: 인증, RLS, 키 노출, 마이그레이션 보안 점검 | supabase/agent-skills |
| `supabase-postgres-best-practices` | 테이블·인덱스·RLS 설계, 느린 쿼리 진단 | supabase/agent-skills |
| `vercel-react-best-practices` | React/Next.js 성능 규칙 70개 (데이터 대기, 번들, 렌더링) | vercel-labs/agent-skills |
| `web-design-guidelines` | 화면 코드의 접근성·UX 점검 | vercel-labs/agent-skills |
| `webapp-testing` | Playwright로 로컬 웹앱을 띄워 실제 동작과 화면 확인 | anthropics/skills |
| `systematic-debugging` | 버그를 추측으로 고치지 않고 원인부터 추적 | obra/superpowers |
| `verification-before-completion` | "됐다"고 말하기 전에 검증 명령을 실제로 돌려 확인 | obra/superpowers |

## 출처와 라이선스

| 저장소 | 커밋 | 라이선스 |
|--------|------|----------|
| https://github.com/anthropics/knowledge-work-plugins | `cda82fc` (2026-12-18) | Apache-2.0 |
| https://github.com/anthropics/skills | `719bc4d` (2026-12-22) | Apache-2.0 |
| https://github.com/supabase/agent-skills | `c9be0e9` (2026-10-02) | MIT |
| https://github.com/vercel-labs/agent-skills | `18e8440` (2026-12-11) | MIT (저장소 README 표기, 별도 LICENSE 파일 없음) |
| https://github.com/obra/superpowers | `522986d` (2026-12-11) | MIT |

라이선스 원문은 `LICENSES/` 폴더에 있습니다. 저작권은 각 저장소의 원저작자에게 있습니다.

## 알아 둘 점

- `vercel-react-best-practices`는 원본 폴더 이름이 `react-best-practices`입니다. 스킬 이름과 맞추려고 폴더 이름만 바꿨습니다.
- `systematic-debugging` 본문은 `superpowers:test-driven-development` 스킬을 언급하지만 이 묶음에는 없습니다. 그 단계는 일반적인 방법으로 진행됩니다.
- `status-report` 본문은 `risk-assessment` 스킬을 언급하지만 이 묶음에는 없습니다.
- 업무 문서 스킬의 `~~분류` 자리표시자는 `CONNECTORS.md`를 봅니다.
- 원본이 영어라 스킬 설명도 영어입니다. 한국어로 요청해도 작동합니다.

## 일부러 뺀 것

- obra/superpowers의 `brainstorming`, `test-driven-development`, `writing-plans`: 작업 전에 질문과 계획 문서를 강제합니다. "가정을 밝히고 먼저 초안"이라는 기존 작업 방식과 부딪힙니다.
- anthropics/skills의 `canvas-design`: 5.6MB 중 대부분이 라틴 글꼴이라 한글 카드에는 이득이 작습니다.
- anthropics/skills의 `docx`, `pdf`, `pptx`, `xlsx`, `skill-creator`, `frontend-design`: 계정에 이미 있습니다.

## 갱신 방법

원본 저장소가 바뀌면 해당 스킬 폴더를 새 커밋의 폴더로 통째로 바꾸고, 위 커밋 표를 고친 뒤 계정에 다시 저장합니다.
