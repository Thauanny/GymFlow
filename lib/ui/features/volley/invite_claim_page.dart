import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../data/volley/invite_url.dart';
import '../../../data/volley/volley_invite.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/page_body.dart';
import '../../widgets/toast.dart';
import 'player_card_page.dart';

/// Vê se o app foi aberto por um link de convite e, se foi, abre a tela de
/// confirmação. Fica em volta da tela principal.
class VolleyInviteGate extends StatefulWidget {
  final Widget child;
  const VolleyInviteGate({required this.child, super.key});

  @override
  State<VolleyInviteGate> createState() => _VolleyInviteGateState();
}

class _VolleyInviteGateState extends State<VolleyInviteGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    final code = inviteCodeInUrl();
    if (code == null || !mounted) return;
    try {
      final invite = VolleyInvite.decode(code);
      clearInviteFromUrl();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => InviteClaimPage(invite: invite),
        ),
      );
    } on VolleyInviteException catch (e) {
      clearInviteFromUrl();
      showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// O jogador abriu o link do organizador: aqui ele confirma que é a pessoa do
/// convite. Enquanto não existe login, confirmar guarda a ficha **neste
/// aparelho**; quando a conta existir, ela se liga a este mesmo registro.
class InviteClaimPage extends StatelessWidget {
  final VolleyInvite invite;
  const InviteClaimPage({required this.invite, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.watch<VolleyCubit>();
    final current = cubit.state.link;
    // este aparelho já tem a ficha de outra pessoa?
    final otherName = current != null && current.playerId != invite.playerId
        ? current.playerName
        : null;
    final card = invite.card;
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: 'Seu vôlei',
        subtitle: invite.organizer.isEmpty
            ? 'Alguém do seu grupo te mandou este link.'
            : '${invite.organizer} te mandou este link.',
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(invite.playerName.toUpperCase(), style: AppText.display(32)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _Stat('${card.peladas}', 'presenças'),
                    _Stat('${card.wins}', 'vitórias'),
                    _Stat(
                      card.matches == 0
                          ? '—'
                          : '${(card.winRate * 100).round()}%',
                      'aproveitamento',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Confirmando, esta ficha fica guardada neste aparelho e aparece '
            'no GymFlow em Vôlei. O registro continua sendo o mesmo que o '
            'organizador usa nas peladas, então quando o app tiver login a sua '
            'conta se liga a ele e você já encontra as suas presenças e '
            'vitórias.',
            style: TextStyle(color: p.muted, height: 1.4),
          ),
          if (otherName != null) ...[
            const SizedBox(height: 14),
            AppCard(
              color: p.warn.withValues(alpha: .12),
              borderColor: p.warn,
              child: Text(
                'Este aparelho já está com a ficha de $otherName. '
                'Confirmar troca para a de ${invite.playerName}.',
                style: TextStyle(color: p.text, height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () {
              context.read<VolleyCubit>().claimInvite(invite);
              showToast(context, 'Pronto! Sua ficha está no app.');
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const PlayerCardPage()),
              );
            },
            icon: const Icon(Icons.check_rounded),
            label: Text('Sou ${invite.playerName}'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Não sou eu'),
          ),
          const SizedBox(height: 14),
          Text(
            'Se o link não é seu, é só não confirmar: cada link vale para um '
            'jogador só, e quem organiza pode gerar outro.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  const _Stat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppText.display(34)),
        Text(
          label.toUpperCase(),
          style: AppText.eyebrow(p.muted).copyWith(fontSize: 10.5),
        ),
      ],
    );
  }
}
