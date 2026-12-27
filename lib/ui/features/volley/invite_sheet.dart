import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../data/backup/file_io.dart';
import '../../../data/volley/invite_url.dart';
import '../../../data/volley/volley_invite.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/toast.dart';

/// Mostra o convite do jogador: o link que ele abre para assumir o próprio
/// registro (presenças, vitórias e histórico).
Future<void> showInvite(BuildContext context, String playerId) async {
  final cubit = context.read<VolleyCubit>();
  final invite = cubit.inviteFor(playerId);
  if (invite == null) return;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _InviteSheet(playerId: playerId, invite: invite),
    ),
  );
}

class _InviteSheet extends StatefulWidget {
  final String playerId;
  final VolleyInvite invite;
  const _InviteSheet({required this.playerId, required this.invite});

  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  late VolleyInvite _invite = widget.invite;

  String get _link => inviteLink(_invite.encode());

  String get _message =>
      'Oi, ${_invite.playerName}! Este é o seu link do vôlei'
      '${_invite.organizer.isEmpty ? '' : ' (${_invite.organizer})'}: '
      'abra para ver as suas presenças e vitórias.\n\n$_link\n\n'
      'O link é só seu, não repasse.';

  void _copy() {
    Clipboard.setData(ClipboardData(text: _link));
    showToast(context, 'Link copiado. Mande só para a pessoa certa.');
  }

  void _whatsapp() {
    try {
      openUrl('https://wa.me/?text=${Uri.encodeComponent(_message)}');
    } on UnsupportedError {
      _copy();
    }
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
      context,
      title: 'Gerar outro link?',
      message:
          'O link anterior deixa de valer. Use isto se o link foi parar no '
          'grupo ou com a pessoa errada.',
      confirm: 'Gerar',
    );
    if (!ok || !mounted) return;
    final fresh = context.read<VolleyCubit>().resetInvite(widget.playerId);
    if (fresh != null) setState(() => _invite = fresh);
    if (mounted) showToast(context, 'Link novo gerado.');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final card = _invite.card;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Link de ${_invite.playerName}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Mande este link direto para a pessoa, no privado. Quem abrir '
                'passa a ver a ficha dela neste aparelho; por isso o link não '
                'vai no grupo — assim ninguém assume o histórico de outro.',
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.cardAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SelectableText(
                  _link,
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Vai no link: ${card.peladas} '
                '${card.peladas == 1 ? 'presença' : 'presenças'}, '
                '${card.wins} ${card.wins == 1 ? 'vitória' : 'vitórias'} e as '
                'últimas peladas. Quando o GymFlow tiver conta, ela se liga a '
                'este mesmo registro e nada se perde.',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _whatsapp,
                icon: const Icon(Icons.send_rounded),
                label: const Text('Enviar no WhatsApp'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _copy,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar link'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('Gerar outro link'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
