import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

class RepLabelState {
  final RepVerdict? verdict;
  final Set<String> errors;
  const RepLabelState({this.verdict, this.errors = const {}});
}

/// Formulário de marcação de uma rep pelo personal.
class RepLabelCubit extends Cubit<RepLabelState> {
  /// Verificações que a análise automática reprovou nesta rep: viram a
  /// sugestão inicial quando o personal marca "errada".
  final Set<String> failed;

  RepLabelCubit({RepLabel? current, this.failed = const {}})
    : super(
        RepLabelState(verdict: current?.verdict, errors: {...?current?.errors}),
      );

  void setVerdict(RepVerdict? v) {
    final errors = v == RepVerdict.incorrect && state.errors.isEmpty
        ? {...failed}
        : state.errors;
    emit(RepLabelState(verdict: v, errors: errors));
  }

  void toggleError(String id, bool on) => emit(
    RepLabelState(
      verdict: state.verdict,
      errors: on ? {...state.errors, id} : ({...state.errors}..remove(id)),
    ),
  );

  /// A marcação pronta, ou null sem veredito.
  RepLabel? build(String note) {
    final v = state.verdict;
    if (v == null) return null;
    return RepLabel(
      v,
      errors: v == RepVerdict.incorrect ? state.errors.toList() : const [],
      note: note.trim(),
    );
  }
}
