import 'movement_skill.dart';

/// Skills dos perfis disponíveis, por id do perfil.
const movementSkills = <String, MovementSkill>{
  'push_up': _pushUp,
  'bench_press': _bench,
  'overhead_press': _ohp,
  'squat': _squat,
  'lunge': _lunge,
  'hip_hinge': _hinge,
  'hip_thrust': _thrust,
  'row': _row,
  'curl': _curl,
  'plank': _plank,
  'walk': _walk,
  'run': _run,
};

const _fatigue = SkillError(
  name: 'Fadiga',
  why:
      'Amplitude diminuindo, ritmo mudando ou velocidade caindo muito nas '
      'últimas reps.',
  cue: 'Encerre a série quando a técnica começar a cair ou reduza a carga.',
);

const _pain =
    'Dor (não confundir com cansaço muscular): interromper e procurar um '
    'profissional.';

const _pushUp = MovementSkill(
  profileId: 'push_up',
  goal: 'Empurrar o corpo do chão mantendo-o rígido como uma prancha.',
  phases: [
    'away (descida): controla a descida, cotovelos a ~45° do tronco',
    'back (subida): empurra o chão até estender os braços',
  ],
  keyPoints: [
    'Ombros, quadril e tornozelos na mesma linha do início ao fim',
    'Cotovelo chega a 90° ou menos no fundo',
    'Braços totalmente estendidos no topo',
    'Descida controlada (≥ 0,8 s), subida firme',
  ],
  errors: [
    SkillError(
      name: 'Quadril caído ou empinado',
      checkId: 'hips',
      why:
          'Abdômen e glúteos relaxados sobrecarregam a lombar; quadril alto '
          'encurta a amplitude.',
      cue: 'Contraia abdômen e glúteos como numa prancha.',
    ),
    SkillError(
      name: 'Amplitude curta',
      checkId: 'depth',
      why: 'Reps parciais reduzem o estímulo no peitoral.',
      cue: 'Desça até o peito quase tocar o chão.',
    ),
    SkillError(
      name: 'Sem travar no topo',
      checkId: 'lockout',
      why: 'Rep incompleta.',
      cue: 'Estenda os braços por completo.',
    ),
    SkillError(
      name: 'Descida rápida',
      checkId: 'tempo',
      why: 'Perde o controle e o estímulo da fase excêntrica.',
      cue: 'Desça em pelo menos 1 segundo.',
    ),
    _fatigue,
  ],
  safety: [
    _pain,
    'Iniciantes podem apoiar os joelhos ou fazer na parede/banco.',
  ],
);

const _bench = MovementSkill(
  profileId: 'bench_press',
  goal:
      'Empurrar a barra do peito até os braços estendidos, com escápulas '
      'firmes e glúteo no banco.',
  phases: [
    'away (descida): barra desce até tocar o peito, antebraço vertical',
    'back (subida): empurra a barra de volta sobre os ombros',
  ],
  keyPoints: [
    'Barra toca o peito (linha do mamilo / esterno baixo)',
    'Antebraço quase vertical no fundo',
    'Glúteo e ombros apoiados o tempo todo',
    'Barra termina alinhada acima do ombro',
  ],
  errors: [
    SkillError(
      name: 'Amplitude curta',
      checkId: 'depth',
      why: 'A barra não chega ao peito.',
      cue: 'Desça até encostar no peito, sem quicar.',
    ),
    SkillError(
      name: 'Antebraço inclinado',
      checkId: 'forearm',
      why:
          'Pegada ou ponto de toque errado perde força e sobrecarrega o ombro.',
      cue: 'Ajuste a pegada para o antebraço ficar na vertical no fundo.',
    ),
    SkillError(
      name: 'Glúteo saindo do banco',
      checkId: 'hips',
      why: 'Compensação para levantar mais carga; arqueia demais a lombar.',
      cue: 'Mantenha o glúteo apoiado; reduza a carga.',
    ),
    SkillError(
      name: 'Sem travar no topo',
      checkId: 'lockout',
      why: 'Rep incompleta.',
      cue: 'Estenda os braços por completo.',
    ),
    _fatigue,
  ],
  safety: [_pain, 'Com carga alta, use sempre alguém de segurança.'],
);

const _ohp = MovementSkill(
  profileId: 'overhead_press',
  goal:
      'Empurrar a barra dos ombros até acima da cabeça, com o corpo firme '
      'e sem usar as pernas.',
  phases: [
    'start: barra nos ombros, cotovelos à frente da barra',
    'away (empurrando, concêntrica): barra sobe rente ao rosto e a cabeça passa por baixo',
    'back (descida): barra volta aos ombros',
  ],
  keyPoints: [
    'Braços travados no topo, barra sobre o meio do pé',
    'Tronco firme, sem jogar o corpo para trás',
    'Joelhos estendidos (sem impulso)',
    'Barra volta até a altura dos ombros',
  ],
  errors: [
    SkillError(
      name: 'Sem travar em cima',
      checkId: 'lockout',
      why: 'Rep incompleta.',
      cue: 'Estenda os braços por completo.',
    ),
    SkillError(
      name: 'Barra à frente do corpo',
      checkId: 'bar_path',
      why: 'Aumenta o braço de alavanca e a carga na lombar.',
      cue: 'Passe a cabeça por baixo da barra no topo.',
    ),
    SkillError(
      name: 'Tronco jogado para trás',
      checkId: 'trunk',
      why: 'Hiperextensão lombar para compensar a carga.',
      cue: 'Contraia glúteos e abdômen; reduza a carga.',
    ),
    SkillError(
      name: 'Impulso com as pernas',
      checkId: 'legs',
      why: 'Vira push press; muda o exercício.',
      cue: 'Mantenha os joelhos estendidos.',
    ),
    _fatigue,
  ],
  safety: [_pain],
);

const _squat = MovementSkill(
  profileId: 'squat',
  goal:
      'Descer o quadril entre os pés com o tronco firme e subir empurrando '
      'o chão.',
  phases: [
    'away (descida): quadril vai para trás e para baixo, joelhos acompanham a ponta dos pés',
    'back (subida): empurra o chão com o pé inteiro até ficar em pé',
  ],
  keyPoints: [
    'Quadril pelo menos na linha do joelho (paralelo) no fundo',
    'Tronco e canela com inclinações parecidas',
    'Calcanhar apoiado o tempo todo',
    'Joelho passar da ponta do pé é normal e não é erro',
  ],
  errors: [
    SkillError(
      name: 'Agachamento raso',
      checkId: 'depth',
      why: 'Menos trabalho de glúteo e quadríceps.',
      cue: 'Leve o quadril até a linha do joelho.',
    ),
    SkillError(
      name: 'Tronco caindo à frente',
      checkId: 'torso',
      why:
          'Transfere carga para a lombar; às vezes falta mobilidade de '
          'tornozelo.',
      cue: 'Peito aberto e olhar à frente; teste um calço no calcanhar.',
    ),
    SkillError(
      name: 'Calcanhar saindo do chão',
      checkId: 'heel',
      why: 'Peso na ponta do pé; perde estabilidade.',
      cue: 'Distribua o peso no meio do pé.',
    ),
    _fatigue,
  ],
  safety: [_pain, 'Joelho indo para dentro só é visível filmando de frente.'],
);

const _lunge = MovementSkill(
  profileId: 'lunge',
  goal:
      'Descer com uma perna à frente até os dois joelhos chegarem perto de '
      '90°, com o tronco ereto.',
  phases: [
    'away (descida): desce na vertical, joelho de trás em direção ao chão',
    'back (subida): empurra com o pé da frente',
  ],
  keyPoints: [
    'Joelho da frente perto de 90° no fundo',
    'Tronco ereto',
    'Peso no meio do pé da frente',
  ],
  errors: [
    SkillError(
      name: 'Amplitude curta',
      checkId: 'depth',
      why: 'Menos trabalho de glúteo e quadríceps.',
      cue: 'Desça até o joelho de trás quase tocar o chão.',
    ),
    SkillError(
      name: 'Tronco inclinado',
      checkId: 'trunk',
      why: 'Perde equilíbrio e muda o foco do exercício.',
      cue: 'Peito aberto, tronco ereto.',
    ),
    _fatigue,
  ],
  safety: [_pain],
);

const _hinge = MovementSkill(
  profileId: 'hip_hinge',
  goal:
      'Levar o quadril para trás com a coluna neutra e a barra rente às '
      'pernas, alongando os posteriores de coxa.',
  phases: [
    'away (descida): quadril vai para trás, joelhos só destravados',
    'back (subida): quadril vem à frente até ficar em pé',
  ],
  keyPoints: [
    'Barra encostada nas pernas o tempo todo',
    'Joelhos quase estendidos; o movimento vem do quadril',
    'Quadril e ombros sobem juntos',
    'Coluna neutra (não é medida pela câmera: observe no vídeo)',
  ],
  errors: [
    SkillError(
      name: 'Barra longe das pernas',
      checkId: 'bar_path',
      why: 'Aumenta muito a carga na lombar.',
      cue: 'Mantenha a barra raspando nas coxas.',
    ),
    SkillError(
      name: 'Agachar em vez de dobrar o quadril',
      checkId: 'knees',
      why: 'Tira o foco dos posteriores.',
      cue: 'Joelhos só destravados; empurre o quadril para trás.',
    ),
    SkillError(
      name: 'Quadril subindo antes dos ombros',
      checkId: 'hips_first',
      why: 'O tronco vira uma alavanca e sobrecarrega a lombar.',
      cue: 'Suba quadril e ombros juntos.',
    ),
    _fatigue,
  ],
  safety: [
    _pain,
    'Arredondamento da coluna não é medido: se perceber no vídeo, reduza a '
        'carga e a amplitude.',
  ],
);

const _thrust = MovementSkill(
  profileId: 'hip_thrust',
  goal:
      'Estender o quadril contra a carga até alinhar ombros, quadril e '
      'joelhos, contraindo o glúteo.',
  phases: [
    'start: quadril embaixo',
    'away (subida, concêntrica): empurra o chão com os calcanhares',
    'back (descida): desce controlando',
  ],
  keyPoints: [
    'Ombros, quadril e joelhos alinhados no topo',
    'Canela vertical no topo',
    'Sem arquear a lombar: costelas fechadas, queixo para baixo',
  ],
  errors: [
    SkillError(
      name: 'Não estende o quadril',
      checkId: 'lockout',
      why: 'Perde a parte em que o glúteo mais trabalha.',
      cue: 'Suba até alinhar o corpo e segure 1 s.',
    ),
    SkillError(
      name: 'Lombar arqueada no topo',
      checkId: 'arch',
      why: 'A extensão vem da coluna, não do quadril.',
      cue: 'Encaixe a pelve e feche as costelas.',
    ),
    SkillError(
      name: 'Pés mal posicionados',
      checkId: 'shin',
      why: 'Pés longe demais ativam posteriores; perto demais, quadríceps.',
      cue: 'Ajuste os pés para a canela ficar vertical no topo.',
    ),
    _fatigue,
  ],
  safety: [_pain],
);

const _row = MovementSkill(
  profileId: 'row',
  goal:
      'Puxar o peso em direção ao tronco com as costas, mantendo o tronco '
      'inclinado e parado.',
  phases: [
    'start: braços estendidos, tronco inclinado',
    'away (puxada, concêntrica): cotovelos vão para trás até a linha do tronco',
    'back (descida): estende os braços controlando',
  ],
  keyPoints: [
    'Tronco parado durante toda a série',
    'Cotovelo chega à linha do tronco',
    'Braços estendidos embaixo',
  ],
  errors: [
    SkillError(
      name: 'Impulso com o tronco',
      checkId: 'trunk',
      why: 'Carga alta demais; tira o trabalho das costas.',
      cue: 'Reduza a carga e mantenha o tronco imóvel.',
    ),
    SkillError(
      name: 'Puxada curta',
      checkId: 'pull',
      why: 'Menos contração das costas.',
      cue: 'Leve os cotovelos até a linha do tronco.',
    ),
    _fatigue,
  ],
  safety: [_pain, 'Coluna neutra não é medida pela câmera: observe no vídeo.'],
);

const _curl = MovementSkill(
  profileId: 'curl',
  goal: 'Flexionar o cotovelo com o braço parado ao lado do corpo.',
  phases: [
    'start: braço estendido',
    'away (subida, concêntrica): só o antebraço se move',
    'back (descida): desce controlando até estender',
  ],
  keyPoints: [
    'Cotovelo parado ao lado do corpo',
    'Amplitude completa: estendido embaixo, contraído em cima',
    'Tronco sem balançar',
  ],
  errors: [
    SkillError(
      name: 'Cotovelo indo à frente',
      checkId: 'elbow_still',
      why: 'O ombro passa a ajudar e o bíceps trabalha menos.',
      cue: 'Prenda o cotovelo ao lado do corpo.',
    ),
    SkillError(
      name: 'Balanço do tronco',
      checkId: 'swing',
      why: 'Carga alta demais; usa impulso.',
      cue: 'Reduza a carga e mantenha o tronco parado.',
    ),
    SkillError(
      name: 'Amplitude parcial',
      checkId: 'bottom',
      why: 'Não estender embaixo reduz o estímulo.',
      cue: 'Estenda o braço por completo a cada rep.',
    ),
    _fatigue,
  ],
  safety: [_pain],
);

const _plank = MovementSkill(
  profileId: 'plank',
  goal: 'Manter o corpo reto e firme apoiado nos antebraços e pés.',
  phases: ['Isométrico: manter a posição pelo tempo-alvo'],
  keyPoints: [
    'Ombros, quadril e tornozelos alinhados',
    'Cotovelos logo abaixo dos ombros',
    'Abdômen e glúteos contraídos, respiração contínua',
  ],
  errors: [
    SkillError(
      name: 'Quadril caído ou alto',
      checkId: 'hips',
      why:
          'Quadril caído sobrecarrega a lombar; alto tira o trabalho do abdômen.',
      cue: 'Alinhe o quadril com ombros e tornozelos.',
    ),
    SkillError(
      name: 'Cotovelos fora da linha dos ombros',
      checkId: 'shoulders',
      why: 'Sobrecarrega os ombros.',
      cue: 'Posicione os cotovelos abaixo dos ombros.',
    ),
    SkillError(
      name: 'Fadiga',
      why: 'Percentual de tempo com boa técnica caindo no fim.',
      cue: 'Faça séries mais curtas mantendo a técnica perfeita.',
    ),
  ],
  safety: [_pain],
);

const _walk = MovementSkill(
  profileId: 'walk',
  goal:
      'Caminhar com passos regulares e simétricos, tronco ereto e joelho '
      'dobrando bem no balanço.',
  phases: [
    'Contato: calcanhar toca o chão à frente do corpo',
    'Apoio: o corpo passa por cima do pé',
    'Balanço: o joelho dobra (~60°) para a perna passar à frente',
  ],
  keyPoints: [
    'Cadência usual de 100–120 passos/min',
    'Joelho dobrando ~60° no balanço',
    'Tronco ereto',
    'Passos simétricos entre as pernas',
  ],
  errors: [
    SkillError(
      name: 'Joelho rígido no balanço',
      checkId: 'knee_swing',
      why: 'Aumenta o risco de tropeçar e arrastar o pé.',
      cue: 'Dobre mais o joelho ao levar a perna à frente.',
    ),
    SkillError(
      name: 'Tronco inclinado',
      checkId: 'trunk',
      why: 'Postura ou cansaço; sobrecarrega a lombar.',
      cue: 'Caminhe ereto, olhar à frente.',
    ),
    SkillError(
      name: 'Assimetria',
      checkId: 'symmetry',
      why: 'Pode indicar dor, fraqueza ou compensação de um lado.',
      cue: 'Se persistir ou houver dor, procure um fisioterapeuta.',
    ),
  ],
  safety: [
    _pain,
    'Assimetria acentuada e persistente merece avaliação profissional.',
  ],
);

const _run = MovementSkill(
  profileId: 'run',
  goal:
      'Correr com cadência adequada, pé pousando perto do corpo e pouco '
      'quique vertical.',
  phases: [
    'Contato: pé pousa perto da linha do quadril, canela quase vertical',
    'Apoio e impulsão',
    'Voo e balanço: joelho dobra bem para trazer a perna à frente',
  ],
  keyPoints: [
    'Cadência em torno de 160–180 passos/min (depende da velocidade)',
    'Canela quase vertical no contato (sem overstriding)',
    'Oscilação vertical do quadril baixa (≤ ~10 cm)',
    'Leve inclinação do corpo a partir dos tornozelos',
  ],
  errors: [
    SkillError(
      name: 'Overstriding',
      checkId: 'overstride',
      why: 'Pé pousando muito à frente aumenta a frenagem e a carga no joelho.',
      cue: 'Encurte a passada e aumente a cadência.',
    ),
    SkillError(
      name: 'Cadência baixa',
      checkId: 'cadence',
      why: 'Passadas longas e lentas aumentam o impacto.',
      cue: 'Aumente a cadência em 5–10%.',
    ),
    SkillError(
      name: 'Muito quique',
      checkId: 'bounce',
      why: 'Gasta energia subindo em vez de ir para frente.',
      cue: 'Projete o corpo para frente, não para cima.',
    ),
    SkillError(
      name: 'Assimetria',
      checkId: 'symmetry',
      why: 'Pode indicar dor ou compensação.',
      cue: 'Se persistir ou houver dor, procure um profissional.',
    ),
  ],
  safety: [_pain],
);
