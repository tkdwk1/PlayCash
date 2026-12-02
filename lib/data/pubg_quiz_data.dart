/// 배틀그라운드(PUBG: BATTLEGROUNDS) 공식 규칙·메커니즘 기반 팩트체크 완료 OX 퀴즈 데이터.
///
/// 작성 원칙:
/// - 밸런스 패치에 따라 자주 바뀌는 세부 수치(예: 총기 대미지, 연사속도, 시즌별 맵 로테이션,
///   보급↔필드 이동 이력이 있는 무기 등)는 제외하고, PUBG의 변하지 않는 핵심 팩트만 수록합니다.
/// - O 30문항 / X 30문항 (총 60문항) 균형 구성.
class PubgQuizQuestion {
  const PubgQuizQuestion({
    required this.id,
    required this.category,
    required this.question,
    required this.answer,
    required this.explanation,
  });

  final String id;
  final String category;
  final String question;

  /// true = O, false = X
  final bool answer;
  final String explanation;
}

class PubgQuizData {
  PubgQuizData._();

  static const List<PubgQuizQuestion> questions = [
    // ── 1. 무기 · 탄약 (16문항: O 8 / X 8) ──
    PubgQuizQuestion(
      id: 'q01',
      category: '무기·탄약',
      question: 'AWM은 전용 탄약인 .300 매그넘(.300 Magnum) 탄약을 사용한다.',
      answer: true,
      explanation: 'AWM은 보급상자에서 .300 매그넘 전용 탄약과 함께 등장하는 저격소총입니다.',
    ),
    PubgQuizQuestion(
      id: 'q02',
      category: '무기·탄약',
      question: 'Kar98k는 5.56mm 탄약을 사용하는 볼트액션 저격소총이다.',
      answer: false,
      explanation: 'Kar98k는 7.62mm 탄약을 사용하는 볼트액션 저격소총입니다.',
    ),
    PubgQuizQuestion(
      id: 'q03',
      category: '무기·탄약',
      question: 'M416은 5.56mm 탄약을 사용하는 돌격소총(AR)이다.',
      answer: true,
      explanation: 'M416은 5.56mm 탄약을 사용하며 확장성이 뛰어난 대표 AR입니다.',
    ),
    PubgQuizQuestion(
      id: 'q04',
      category: '무기·탄약',
      question: 'AKM은 5.56mm 탄약을 사용한다.',
      answer: false,
      explanation: 'AKM은 7.62mm 탄약을 사용하는 돌격소총입니다.',
    ),
    PubgQuizQuestion(
      id: 'q05',
      category: '무기·탄약',
      question: 'M16A4는 단발과 3점사 모드를 지원하지만 자동 연사(Auto) 모드는 없다.',
      answer: true,
      explanation: 'M16A4는 단발과 점사만 지원하며 완전 자동 연사 모드가 없습니다.',
    ),
    PubgQuizQuestion(
      id: 'q06',
      category: '무기·탄약',
      question: 'S686은 한 번에 최대 5발까지 장전되는 펌프 액션 산탄총이다.',
      answer: false,
      explanation: 'S686은 2발만 장전되는 더블배럴 산탄총이며, 5발 펌프 액션은 S1897입니다.',
    ),
    PubgQuizQuestion(
      id: 'q07',
      category: '무기·탄약',
      question: 'VSS는 소음기와 4배율 스코프가 기본으로 장착되어 있다.',
      answer: true,
      explanation: 'VSS는 9mm 탄약을 쓰며 소음기와 전용 4배율 스코프가 일체형으로 장착되어 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q08',
      category: '무기·탄약',
      question: '석궁(Crossbow)은 3레벨 헬멧을 쓴 적의 머리를 맞혀도 한 방에 쓰러뜨릴 수 없다.',
      answer: false,
      explanation: '석궁은 헤드샷 피해량이 매우 높아 3레벨 헬멧을 착용한 풀피 적도 한 방에 기절/사망시킬 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q09',
      category: '무기·탄약',
      question: '그로자(Groza)는 7.62mm 탄약을 사용하는 보급상자 전용 돌격소총이다.',
      answer: true,
      explanation: '그로자는 보급상자에서만 획득할 수 있는 7.62mm 불펍 돌격소총입니다.',
    ),
    PubgQuizQuestion(
      id: 'q10',
      category: '무기·탄약',
      question: 'Mk14는 지정사수소총(DMR)이므로 단발 사격만 가능하다.',
      answer: false,
      explanation: 'Mk14는 보급상자 전용 DMR이지만 단발뿐 아니라 자동 연사(Auto) 모드도 지원합니다.',
    ),
    PubgQuizQuestion(
      id: 'q11',
      category: '무기·탄약',
      question: 'Mini14는 5.56mm 탄약을 사용하는 지정사수소총(DMR)이다.',
      answer: true,
      explanation: 'Mini14는 빠른 탄속과 5.56mm 탄약을 특징으로 하는 DMR입니다.',
    ),
    PubgQuizQuestion(
      id: 'q12',
      category: '무기·탄약',
      question: '베릴 M762(Beryl M762)는 5.56mm 탄약을 사용한다.',
      answer: false,
      explanation: '이름 그대로 베릴 M762는 7.62mm 탄약을 사용하는 돌격소총입니다.',
    ),
    PubgQuizQuestion(
      id: 'q13',
      category: '무기·탄약',
      question: 'S12K는 12게이지 탄약을 사용하며 탄창 부착물을 장착할 수 있다.',
      answer: true,
      explanation: 'S12K는 반자동 산탄총으로 12게이지 탄약과 AR/탄창 부착물을 사용할 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q14',
      category: '무기·탄약',
      question: 'M24는 반자동 지정사수소총(DMR)이다.',
      answer: false,
      explanation: 'M24는 7.62mm 탄약을 사용하는 볼트액션 저격소총(SR)입니다.',
    ),
    PubgQuizQuestion(
      id: 'q15',
      category: '무기·탄약',
      question: 'DP-28은 7.62mm 탄약을 사용하며 엎드렸을 때 양각대가 펼쳐진다.',
      answer: true,
      explanation: 'DP-28은 47발 원반 탄창을 쓰는 7.62mm 경기관총으로 엎드리면 양각대로 반동이 크게 줄어듭니다.',
    ),
    PubgQuizQuestion(
      id: 'q16',
      category: '무기·탄약',
      question: 'SCAR-L은 7.62mm 탄약을 사용하는 돌격소총이다.',
      answer: false,
      explanation: 'SCAR-L은 5.56mm 탄약을 사용하는 돌격소총입니다.',
    ),

    // ── 2. 아이템 · 회복 · 투척무기 (14문항: O 7 / X 7) ──
    PubgQuizQuestion(
      id: 'q17',
      category: '아이템·회복',
      question: '구급상자(First Aid Kit)를 사용하면 체력이 최대 75%까지만 회복된다.',
      answer: true,
      explanation: '구급상자와 붕대는 체력을 최대 75%까지만 회복시키며, 나머지 25%는 부스트나 의료용 키트로 채웁니다.',
    ),
    PubgQuizQuestion(
      id: 'q18',
      category: '아이템·회복',
      question: '붕대(Bandage)를 계속 감으면 체력을 100%까지 모두 회복할 수 있다.',
      answer: false,
      explanation: '붕대 역시 체력 75%까지만 회복되며, 75% 이상에서는 사용할 수 없습니다.',
    ),
    PubgQuizQuestion(
      id: 'q19',
      category: '아이템·회복',
      question: '의료용 키트(Med Kit)를 사용하면 체력이 100%까지 모두 회복된다.',
      answer: true,
      explanation: '의료용 키트는 사용 시간이 길지만 체력을 100%까지 즉시 가득 채워줍니다.',
    ),
    PubgQuizQuestion(
      id: 'q20',
      category: '아이템·회복',
      question: '에너지 드링크 1개를 마시면 부스트 게이지가 100% 가득 찬다.',
      answer: false,
      explanation: '에너지 드링크 1개는 부스트 게이지를 40만큼 채워주며, 100%를 채우는 아이템은 아드레날린 주사기입니다.',
    ),
    PubgQuizQuestion(
      id: 'q21',
      category: '아이템·회복',
      question: '아드레날린 주사기(Adrenaline Syringe)를 사용하면 부스트 게이지가 100% 채워진다.',
      answer: true,
      explanation: '아드레날린 주사기는 부스트 게이지를 단번에 100%까지 채워 체력 회복과 이동 속도 증가 효과를 줍니다.',
    ),
    PubgQuizQuestion(
      id: 'q22',
      category: '아이템·회복',
      question: '부스트 게이지는 체력만 회복시켜 주며 이동 속도에는 전혀 영향을 주지 않는다.',
      answer: false,
      explanation: '부스트 게이지가 3단계(60 이상)에 도달하면 이동 속도가 증가합니다.',
    ),
    PubgQuizQuestion(
      id: 'q23',
      category: '아이템·회복',
      question: '세열 수류탄의 안전핀을 뽑은 뒤 던지지 않고 오래 들고 있으면 손에서 폭발한다.',
      answer: true,
      explanation: '수류탄은 안전핀을 뽑는 순간부터 지연 시간이 흐르며, 약 5초 뒤 손에서 그대로 폭발합니다.',
    ),
    PubgQuizQuestion(
      id: 'q24',
      category: '아이템·회복',
      question: '화염병(Molotov Cocktail)은 나무로 된 문을 파괴할 수 없다.',
      answer: false,
      explanation: '화염병을 나무 문에 던지면 불이 붙어 문을 파괴할 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q25',
      category: '아이템·회복',
      question: '연막탄(Smoke Grenade)은 적의 시야를 가리는 용도이며 폭발 피해로 적을 직접 처치할 수 없다.',
      answer: true,
      explanation: '연막탄은 폭발 대미지가 없고 연막을 생성해 엄폐와 시야 차단에 사용됩니다.',
    ),
    PubgQuizQuestion(
      id: 'q26',
      category: '아이템·회복',
      question: '진통제(Painkiller)는 에너지 드링크보다 부스트 게이지를 적게 채워준다.',
      answer: false,
      explanation: '진통제는 부스트 60, 에너지 드링크는 부스트 40을 채워주므로 진통제가 더 많이 채워줍니다.',
    ),
    PubgQuizQuestion(
      id: 'q27',
      category: '아이템·회복',
      question: '연료통(Gas Can)은 차량 주유뿐만 아니라 사격으로 폭발시킬 수도 있다.',
      answer: true,
      explanation: '바닥에 내려놓은 연료통을 사격하거나 폭발물로 맞히면 폭발하며 화염 피해를 줍니다.',
    ),
    PubgQuizQuestion(
      id: 'q28',
      category: '아이템·회복',
      question: '구급상자는 이동하면서(달리면서) 사용할 수 있다.',
      answer: false,
      explanation: '구급상자·의료용 키트 등 회복 아이템은 사용 중 일정 거리 이상 이동하거나 달리면 취소됩니다.',
    ),
    PubgQuizQuestion(
      id: 'q29',
      category: '아이템·회복',
      question: '섬광탄(Stun Grenade)에 정면으로 노출되면 일시적으로 시야와 청각이 모두 방해받는다.',
      answer: true,
      explanation: '섬광탄은 가까이서 터지면 화면이 하얗게 변하고 이명이 들려 시야와 청각을 일시 차단합니다.',
    ),
    PubgQuizQuestion(
      id: 'q30',
      category: '아이템·회복',
      question: '기절한 아군을 부활(소생)시키는 데 걸리는 기본 시간은 3초이다.',
      answer: false,
      explanation: '기절한 아군을 기본으로 소생시키는 데 걸리는 시간은 10초입니다.',
    ),

    // ── 3. 장비 · 부착물 (10문항: O 5 / X 5) ──
    PubgQuizQuestion(
      id: 'q31',
      category: '부착물·장비',
      question: '프라이팬(Pan)은 등에 메고 있을 때도 날아오는 총알을 막아줄 수 있다.',
      answer: true,
      explanation: '프라이팬은 방탄 판정이 있어 손에 들거나 등에 매달린 상태에서도 총알을 튕겨냅니다.',
    ),
    PubgQuizQuestion(
      id: 'q32',
      category: '부착물·장비',
      question: '8배율 스코프는 M416이나 AKM 같은 돌격소총(AR)에도 장착할 수 있다.',
      answer: false,
      explanation: '8배율 스코프는 저격소총(SR)과 지정사수소총(DMR) 등 지정 무기군에만 장착할 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q33',
      category: '부착물·장비',
      question: '3레벨 헬멧을 풀피 상태로 착용하면 Kar98k 헤드샷 1발을 버틸 수 있다.',
      answer: true,
      explanation: '3레벨 헬멧은 55% 피해 감소 효과로 풀피에서 Kar98k·M24 헤드샷 1발을 버텨냅니다.',
    ),
    PubgQuizQuestion(
      id: 'q34',
      category: '부착물·장비',
      question: '방탄 조끼는 피해 감소 효과만 있으며 소지 용량(인벤토리)은 늘려주지 않는다.',
      answer: false,
      explanation: '방탄 조끼를 착용하면 피해 감소와 함께 추가 인벤토리 소지 용량도 제공됩니다.',
    ),
    PubgQuizQuestion(
      id: 'q35',
      category: '부착물·장비',
      question: '소음기(Suppressor)는 총성을 줄여줄 뿐만 아니라 총구 화염도 보이지 않게 숨겨준다.',
      answer: true,
      explanation: '소음기는 사격 소음의 전달 거리를 줄이고 총구 화염을 완전히 제거합니다.',
    ),
    PubgQuizQuestion(
      id: 'q36',
      category: '부착물·장비',
      question: '길리 슈트(Ghillie Suit)는 일반 주택 바닥에서 흔하게 파밍할 수 있다.',
      answer: false,
      explanation: '길리 슈트는 보급상자 등 특수 보급 경로에서만 얻을 수 있는 위장복입니다.',
    ),
    PubgQuizQuestion(
      id: 'q37',
      category: '부착물·장비',
      question: '대용량 퀵드로우 탄창은 장탄 수 증가와 재장전 속도 단축 효과를 모두 제공한다.',
      answer: true,
      explanation: '대용량 퀵드로우 탄창은 대용량 탄창과 퀵드로우 탄창의 장점을 모두 합친 상위 부착물입니다.',
    ),
    PubgQuizQuestion(
      id: 'q38',
      category: '부착물·장비',
      question: '배낭(가방)은 1레벨부터 3레벨까지 외형만 다르고 소지 용량은 모두 같다.',
      answer: false,
      explanation: '배낭 레벨이 높을수록(1 → 2 → 3레벨) 인벤토리 소지 가능 용량이 크게 늘어납니다.',
    ),
    PubgQuizQuestion(
      id: 'q39',
      category: '부착물·장비',
      question: '보정기(Compensator)는 총기 반동을 제어하는 데 특화된 총구 부착물이다.',
      answer: true,
      explanation: '보정기는 소음기·소염기와 달리 반동(수직·수평) 감소 성능이 가장 뛰어난 총구 부착물입니다.',
    ),
    PubgQuizQuestion(
      id: 'q40',
      category: '부착물·장비',
      question: '헬멧의 내구도가 1만 남아 있으면 헤드샷을 맞았을 때 피해 감소 효과가 전혀 적용되지 않는다.',
      answer: false,
      explanation: 'PUBG에서는 헬멧·조끼의 내구도가 1이라도 남아 있으면 해당 1발에 대해서는 온전한 레벨 피해 감소율이 적용됩니다.',
    ),

    // ── 4. 전장 · 맵 (10문항: O 5 / X 5) ──
    PubgQuizQuestion(
      id: 'q41',
      category: '전장·맵',
      question: '포친키(Pochinki)와 학교(School)는 에란겔(Erangel) 맵의 대표 지역이다.',
      answer: true,
      explanation: '포친키, 학교, 소스노브카 밀리터리 베이스 등은 PUBG 최초의 맵 에란겔의 상징적인 지역입니다.',
    ),
    PubgQuizQuestion(
      id: 'q42',
      category: '전장·맵',
      question: '사녹(Sanhok)은 8x8km 크기의 초대형 설원 맵이다.',
      answer: false,
      explanation: '사녹은 4x4km 크기의 소형 열대 정글 맵입니다.',
    ),
    PubgQuizQuestion(
      id: 'q43',
      category: '전장·맵',
      question: '미라마(Miramar)는 사막과 황무지를 배경으로 한 8x8km 맵이다.',
      answer: true,
      explanation: '미라마는 멕시코 사막 지대를 모티브로 한 8x8km 대형 맵으로 페카도·로스 레오네스 등이 유명합니다.',
    ),
    PubgQuizQuestion(
      id: 'q44',
      category: '전장·맵',
      question: '부트캠프(Bootcamp)와 파라다이스 리조트는 비켄디(Vikendi) 맵에 있다.',
      answer: false,
      explanation: '부트캠프와 파라다이스 리조트는 사녹(Sanhok) 맵의 대표 격전지입니다.',
    ),
    PubgQuizQuestion(
      id: 'q45',
      category: '전장·맵',
      question: '태이고(Taego)는 1980년대 한국을 배경으로 제작된 8x8km 맵이다.',
      answer: true,
      explanation: '태이고는 한국을 배경으로 한 8x8km 맵으로 호산, 궁전, 학교 등 한국식 지명이 등장합니다.',
    ),
    PubgQuizQuestion(
      id: 'q46',
      category: '전장·맵',
      question: '카라킨(Karakin)은 에란겔보다 면적이 넓은 10x10km 맵이다.',
      answer: false,
      explanation: '카라킨은 2x2km 크기의 초소형 맵으로 빠른 교전이 특징입니다.',
    ),
    PubgQuizQuestion(
      id: 'q47',
      category: '전장·맵',
      question: '비켄디(Vikendi)는 눈 덮인 설원 테마의 맵이다.',
      answer: true,
      explanation: '비켄디는 눈밭과 설원 지형을 특징으로 하는 PUBG의 대표 겨울 테마 맵입니다.',
    ),
    PubgQuizQuestion(
      id: 'q48',
      category: '전장·맵',
      question: '페카도(Pecado)와 하시에다 델 파트론은 에란겔 맵에 있는 지역이다.',
      answer: false,
      explanation: '페카도와 하시에다 델 파트론은 사막 맵 미라마(Miramar)의 유명 핫드롭 지역입니다.',
    ),
    PubgQuizQuestion(
      id: 'q49',
      category: '전장·맵',
      question: '에란겔의 소스노브카 밀리터리 베이스(밀베)는 본섬과 다리로 연결된 남쪽 섬에 있다.',
      answer: true,
      explanation: '밀리터리 베이스는 에란겔 남쪽 섬에 위치해 있으며 두 개의 다리나 보트 등으로 이동할 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q50',
      category: '전장·맵',
      question: '론도(Rondo)는 2x2km 크기의 소형 맵이다.',
      answer: false,
      explanation: '론도는 8x8km 크기의 대형 맵입니다.',
    ),

    // ── 5. 전투 · 게임 규칙 (10문항: O 5 / X 5) ──
    PubgQuizQuestion(
      id: 'q51',
      category: '전투·규칙',
      question: '블루존(자기장)은 페이즈가 후반으로 갈수록 초당 받는 피해량이 커진다.',
      answer: true,
      explanation: '초반 블루존은 피해가 적지만 후반 페이즈로 갈수록 자기장 대미지가 매우 강해집니다.',
    ),
    PubgQuizQuestion(
      id: 'q52',
      category: '전투·규칙',
      question: '레드존(폭격 지역)에서는 지붕이 있는 건물 안에 들어가 있어도 폭격에 무조건 맞는다.',
      answer: false,
      explanation: '지붕이 있는 건물 안으로 대피하면 레드존 폭격으로부터 안전합니다(단 창문·문 바로 앞은 주의).',
    ),
    PubgQuizQuestion(
      id: 'q53',
      category: '전투·규칙',
      question: '스쿼드 모드에서는 아군의 총격이나 수류탄에 의해서도 아군이 피해를 입을 수 있다.',
      answer: true,
      explanation: 'PUBG는 아군 오사(Friendly Fire)가 활성화되어 있어 수류탄이나 총격 시 아군을 주의해야 합니다.',
    ),
    PubgQuizQuestion(
      id: 'q54',
      category: '전투·규칙',
      question: '물속에 잠수해 있으면 숨 게이지가 다 떨어져도 체력이 줄어들지 않는다.',
      answer: false,
      explanation: '물속에서 폐활량(숨) 게이지가 모두 소진되면 체력이 지속적으로 감소합니다.',
    ),
    PubgQuizQuestion(
      id: 'q55',
      category: '전투·규칙',
      question: '스쿼드(Squad) 모드는 한 팀에 최대 4명까지 함께 플레이할 수 있다.',
      answer: true,
      explanation: '솔로는 1인, 듀오는 2인, 스쿼드는 최대 4인으로 한 팀을 구성합니다.',
    ),
    PubgQuizQuestion(
      id: 'q56',
      category: '전투·규칙',
      question: '달리는 차량에서 고속 주행 중 뛰어내려도(하차해도) 낙하/충돌 피해는 전혀 받지 않는다.',
      answer: false,
      explanation: '빠른 속도로 달리는 차량에서 하차하면 큰 피해를 입거나 즉시 기절·사망할 수 있습니다.',
    ),
    PubgQuizQuestion(
      id: 'q57',
      category: '전투·규칙',
      question: 'PUBG 일반 매치에서 최종 1위를 달성하면 한국어판 기준 "이겼닭! 오늘 저녁은 치킨이닭!" 문구가 표시된다.',
      answer: true,
      explanation: '영문판 "WINNER WINNER CHICKEN DINNER!"를 재치 있게 번역한 PUBG의 상징적인 우승 문구입니다.',
    ),
    PubgQuizQuestion(
      id: 'q58',
      category: '전투·규칙',
      question: '차량 타이어는 총으로 쏴도 절대 터지지 않는다.',
      answer: false,
      explanation: '일반 차량의 타이어는 사격으로 터뜨릴 수 있으며, 터진 타이어가 많을수록 주행과 조향이 어려워집니다.',
    ),
    PubgQuizQuestion(
      id: 'q59',
      category: '전투·규칙',
      question: '솔로 모드에서 자가제세동기 없이 체력이 0이 되면 기절 상태 없이 즉시 사망한다.',
      answer: true,
      explanation: '솔로 모드에서는 살려줄 팀원이 없으므로 자가제세동기가 없으면 기절(DBNO) 없이 바로 탈락합니다.',
    ),
    PubgQuizQuestion(
      id: 'q60',
      category: '전투·규칙',
      question: '연료가 완전히 바닥난 차량도 내리막이 아닌 평지에서 계속 가속해 주행할 수 있다.',
      answer: false,
      explanation: '연료가 0이 되면 엔진이 꺼져 가속할 수 없으며, 연료통으로 주유해야 다시 주행할 수 있습니다.',
    ),
  ];
}
