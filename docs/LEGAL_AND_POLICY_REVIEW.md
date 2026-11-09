# 법률·약관·정책 심층 검토 보고서 (`docs/LEGAL_AND_POLICY_REVIEW.md`)

> **관련 로드맵**: `P0-04` (PUBG API 약관·FAQ 정독) · `P0-11` (법률·사행성·세무 검토)  
> **최종 갱신**: 2026-11-09  
> **서비스명**: PlayCash (플레이캐시)

---

## 1. `P0-04` PUBG Developer Portal 공식 약관(ToS) 검토

### 1-1. 공식 약관 핵심 조항 분석
* **상업적 이용 및 수익화 (Commercial Monetization)**:
  * PUBG API 약관은 API 데이터를 활용한 **광고(Ad-supported) 기반 수익화를 명시적으로 허용**합니다.
  * 단, API 원시 데이터(Raw Data) 자체를 유료 구독 형태로 판매하는 것은 금지됩니다.
* **브랜딩 및 지적재산권 (IP & Branding)**:
  * 크래프톤(KRAFTON) 및 PUBG 공식 로고를 단독으로 전면에 배치하거나 "공식 파트너", "공식 제휴 앱" 등으로 오인시키는 행위 금지.
  * *대응*: 앱 하단에 "PlayCash는 크래프톤 또는 PUBG의 공식 제품이 아니며, PUBG 공식 API를 준수하여 독립적으로 운영됩니다." 면책 조항(Disclaimer) 필수 기재.
* **인게임 불법 행위 및 RMT(Real Money Trading) 금지**:
  * 인게임 계정 대리 육성, 매크로/핵 유포, 인게임 아이템/스킨의 현금 환전 중개는 엄격히 금지됩니다.
  * *대응*: PlayCash는 인게임 재화나 스킨을 다루지 않으며, 유저의 '생존 시간'을 측정하여 앱 내 자체 포인트(문화상품권 교환)를 지급하므로 게임 내 경제에 직접 개입하지 않습니다.

### 1-2. PUBG 공식 서포트 문의 템플릿 (필요시 제출용)
* **수신처**: PUBG Developer Portal Support
* **영문 질의문**:
> **Subject**: Inquiry regarding third-party mobile rewards app using PUBG Developer API
> 
> Dear PUBG Developer Support Team,
> 
> We are developing a mobile companion application, **PlayCash**, designed to encourage PUBG players.
> 
> 1. **Core Concept**: Our app tracks player survival time and in-game achievements (e.g., kills, chicken dinner) via the official PUBG API.
> 2. **Rewards Model**: Funded purely by in-app video advertisements, the app rewards players with reward points that can be redeemed for gift certificates (e.g., Google Play Gift Cards). Users never spend real money in the app.
> 3. **Non-Intrusive**: We do not modify game files, interact with game memory, or facilitate in-game item RMT.
> 
> We kindly ask for confirmation that this ad-supported reward service complies with the PUBG API Terms of Service. Thank you.

---

## 2. `P0-11` 법률·사행성·규제 심층 검토

### 2-1. 사행행위 규제법 (사행성 여부 판단)
* **대법원 판례 기준**: 사행행위가 성립하려면 **① 재물(현금)의 출연(베팅), ② 우연한 결과에 의한 재산상 득실, ③ 득실의 우연성** 3가지가 모두 충족되어야 함.
* **PlayCash의 적법성**:
  * 유저의 **현금 투입(과금/입금/베팅)이 0원**입니다 (완전 무과금).
  * 유저는 자신의 시간(게임 플레이)과 광고 시청을 제공하고 보상을 수령하므로 도박/사행행위에 해당하지 않습니다.
  * *비교 사례*: 캐시워크(걸음 수 측정), 미스플레이(플레이 시간 측정), 오락(롤 전적 연동 보상) 등 이미 수백만 유저를 보유한 합법 리워드 앱들과 법적 구조가 100% 일치합니다.

### 2-2. 게임산업진흥에 관한 법률 (제28조 경품 규정)
* **적용 대상**: 게임물 제작/배급업자 및 게임장(PC방) 영업자에게 적용되는 규정.
* **PlayCash의 지위**: 게임 개발사나 배급사가 아닌 **독립된 모바일 마케팅/리워드 서비스**이므로 게임산업법의 '게임 내 사행성 경품 제한' 규제에 직접 구속되지 않습니다.
* **보안 조치**: 만 14세 미만 가입 제한 및 추후 상품권 교환 시 본인인증(PASS)을 통해 청소년 보호 규정을 준수합니다.

### 2-3. 세무 및 경품 소득세 처리 (실무 가이드)
* **소득세법상 성격**: 유저에게 지급되는 상품권은 '사례금' 또는 '기타소득'에 해당할 수 있습니다.
* **원천징수 면제 기준**: 
  * 건당 5만 원 이하의 경품/리워드는 소득세법 제84조(기타소득 과세최저한)에 따라 **원천징수 의무가 면제(세금 0원)**됩니다.
  * PlayCash의 상품권 교환 단위는 **3,000원 / 5,000원 / 10,000원**이므로 건당 5만 원 이하 기준을 완벽하게 만족하여 복잡한 세금 원천징수 신고 부담이 없습니다.
* **사업자 부가세/매입세액 공제**:
  * 문화상품권 B2B 매입 시 전자세금계산서 또는 계산서(면세) 수취 처리.

---

## 3. 법률 상담용 1페이지 질의 요약서 (변호사/세무사용)

상담 시 아래 내용을 그대로 인쇄하거나 전달하시면 됩니다:

1. **사업 개요**: 모바일 리워드 앱 (이름: PlayCash)
2. **수익 모델**: 인앱 광고(애드몹 등 전면/보상형 광고) 시청 시 발생하는 광고 수익
3. **지급 모델**:
   - 이용자가 배틀그라운드 게임을 플레이한 시간(공식 API로 검증)에 비례하여 앱 내 포인트 지급
   - 일일 출석 룰렛 및 상자 개봉을 통해 추가 포인트 지급 (유료 과금 요소 전무)
   - 모은 포인트로 3,000원~10,000원권 모바일 문화상품권 교환
4. **법률 질의 사항**:
   - Q1. 유료 충전(현금 투입)이 전혀 없는 무료 리워드 앱의 경우 사행행위규제법상 문제가 없는지 최종 확인
   - Q2. 건당 5만 원 이하 모바일 쿠폰 교환 시 과세최저한 적용에 따른 세무 처리 유의점
