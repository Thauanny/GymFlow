# gymflow_motion

Análise corporal e de movimento a partir dos 33 pontos de pose (padrão BlazePose / ML Kit).
O núcleo é Dart puro: não depende de câmera, detector nem rede, então é testável com quadros sintéticos.

```text
PoseFrame (do detector) ─► MotionAnalyzer(perfil) ─► MotionSnapshot (ao vivo)
                                                  └► SessionReport ─► CoachRequest (skill + números) ─► LLM
```

## Três entradas

| Import | O quê | Plataforma |
|---|---|---|
| `gymflow_motion.dart` | núcleo: pose, cálculo, perfis, analisadores, catálogo, skills, calibração | qualquer (Dart puro) |
| `widgets.dart` | `SkeletonOverlay`, `MotionHud`, `RepCurve`, `RepCard` | Flutter (qualquer) |
| `mlkit.dart` | `CameraPoseSource` (ao vivo), `VideoPoseExtractor` (vídeo), `PoseFrameFiles` | só Android/iOS (`dart:io`) |

## Pastas (`lib/src/`)

| Pasta | O quê |
|---|---|
| `pose/` | `BodyLandmark` (33 pontos), `BodyJoint`, `PoseFrame` (com JSON) |
| `math/`, `filters/` | ângulos, desvio de linha, filtro 1€ (`PoseSmoother`) |
| `calibration/` | escala em cm pelo tronco e altura, lado visível, câmera de lado/frente |
| `equipment/` | barra estimada além do punho, na direção do antebraço |
| `reps/` | contador início → ida → volta, com histerese e espera do travamento |
| `analysis/` | perfis (`RepProfile`, `HoldProfile`, `GaitProfile`), verificações (`MomentCheck`, `BandCheck`, `StabilityCheck`, `TempoCheck`, `CoordinationCheck`), `RepReport` |
| `analysis/analyzers/` | `RepAnalyzer`, `HoldAnalyzer` (isométrico), `GaitAnalyzer` (passada) |
| `analysis/profiles/` | 12 movimentos (abaixo) |
| `catalog/` | id do exercício do app → perfil (`MovementCatalog.standard`) |
| `coach/` | skill por movimento + pedido/resposta para LLM (Gemini grátis): só números, nenhuma imagem |
| `training/` | marcação do personal (`RepLabel`), `ThresholdCalibrator`, `PoseKnnClassifier` |
| `mlkit/` | conversão ML Kit → `PoseFrame`, câmera, extração de vídeo, arquivos |
| `widgets/` | desenho do esqueleto, painel, curva, cartão da rep |

## Movimentos

| Tipo | Perfis |
|---|---|
| Repetições | flexão, supino, desenvolvimento, agachamento, terra/stiff (hip hinge), afundo, elevação de quadril, remada, rosca |
| Isométrico | prancha |
| Passada | caminhada, corrida |

Todos com câmera de lado. Ponto não visível não conta como erro: a verificação fica fora da nota (`skipped`).

## Uso

```dart
final analyzer = squatProfile.createAnalyzer(userHeightCm: 175);
for (final f in frames) {
  final snap = analyzer.process(f); // ao vivo: métricas, fase, reps, dicas
}
final report = analyzer.finish();    // nota, reps avaliadas, estatísticas
final req = CoachRequest.forSession(report); // skill + números para o LLM
```

## Adicionar um movimento

1. Criar o perfil em `analysis/profiles/` (métricas, sinal da rep, fase concêntrica e verificações).
2. Incluir em `allProfiles` e mapear os ids em `catalog/movement_catalog.dart`.
3. Criar a skill em `coach/skills.dart` (os critérios numéricos saem do próprio perfil).
4. Testar com quadros sintéticos em `test/support/synthetic.dart`.

## Licenças

Só dependências com licença comercial: `camera`, `video_player`, `image_picker`, `path_provider` (BSD),
`google_mlkit_pose_detection` e `get_thumbnail_video` (MIT). Nenhum dataset de pesquisa é usado; os limites
são valores iniciais da literatura, calibrados com as reps marcadas pelos personais (`training/`).
