import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../domain/volley/name_list.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/toast.dart';
import 'volley_bits.dart';

/// Etapa 2: escolher quem vai jogar. Traz o cadastro de peladas anteriores,
/// cria jogador novo e cola a lista do grupo.
Future<void> showAddPlayers(BuildContext context, String peladaId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: context.read<VolleyCubit>(),
        child: _AddPlayersSheet(peladaId: peladaId),
      ),
    );

class _AddPlayersSheet extends StatefulWidget {
  final String peladaId;
  const _AddPlayersSheet({required this.peladaId});

  @override
  State<_AddPlayersSheet> createState() => _AddPlayersSheetState();
}

class _AddPlayersSheetState extends State<_AddPlayersSheet> {
  final _search = TextEditingController();
  final _chosen = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_chosen.isEmpty) {
      Navigator.pop(context);
      return;
    }
    context.read<VolleyCubit>().addParticipants(widget.peladaId, _chosen);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.watch<VolleyCubit>();
    final pelada = cubit.state.pelada(widget.peladaId);
    if (pelada == null) return const SizedBox.shrink();
    final already = {for (final x in pelada.participants) x.playerId};
    final query = _search.text.trim().toLowerCase();
    final roster = [
      for (final player in cubit.state.roster)
        if (query.isEmpty || player.name.toLowerCase().contains(query)) player,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Quem vai jogar',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Os jogadores ficam cadastrados e você reaproveita na '
                    'próxima pelada.',
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _newPlayer(context),
                          icon: const Icon(Icons.person_add_alt_rounded, size: 18),
                          label: const Text('Novo'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pasteList(context),
                          icon: const Icon(Icons.content_paste_rounded, size: 18),
                          label: const Text('Colar lista'),
                        ),
                      ),
                    ],
                  ),
                  if (cubit.state.roster.length > 6) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded),
                        hintText: 'Procurar no cadastro',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Flexible(
              child: roster.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Ninguém no cadastro ainda. Use "Novo" ou cole a '
                        'lista do grupo.',
                        style: TextStyle(color: p.muted),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: roster.length,
                      itemBuilder: (_, i) {
                        final player = roster[i];
                        final inPelada = already.contains(player.id);
                        return CheckboxListTile(
                          value: inPelada || _chosen.contains(player.id),
                          onChanged: inPelada
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    _chosen.add(player.id);
                                  } else {
                                    _chosen.remove(player.id);
                                  }
                                }),
                          title: Text(player.name),
                          subtitle: inPelada
                              ? Text(
                                  'já está nesta pelada',
                                  style: TextStyle(color: p.muted, fontSize: 12),
                                )
                              : null,
                          secondary: LevelChip(player.level),
                          controlAffinity: ListTileControlAffinity.leading,
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _confirm,
                  child: Text(
                    _chosen.isEmpty
                        ? 'Fechar'
                        : 'Adicionar ${_chosen.length} à pelada',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _newPlayer(BuildContext context) async {
    final created = await showPlayerForm(context);
    if (created != null) setState(() => _chosen.add(created));
  }

  Future<void> _pasteList(BuildContext context) async {
    final ids = await showPasteList(context);
    if (ids != null && ids.isNotEmpty) setState(() => _chosen.addAll(ids));
  }
}

/// Cadastra um jogador (nome e nível). Devolve o id criado.
/// Com [playerId] edita o registro existente e devolve o mesmo id.
Future<String?> showPlayerForm(BuildContext context, {String? playerId}) {
  final cubit = context.read<VolleyCubit>();
  final existing = playerId == null ? null : cubit.state.player(playerId);
  final name = TextEditingController(text: existing?.name ?? '');
  var level = existing?.level ?? VolleyLevel.intermediario;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(existing == null ? 'Novo jogador' : 'Editar jogador'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              const SizedBox(height: 16),
              Text('Nível', style: TextStyle(color: ctx.pal.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in VolleyLevel.values)
                    ChoiceChip(
                      label: Text(l.label),
                      selected: level == l,
                      onSelected: (_) => setState(() => level = l),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Só você vê o nível: ele serve para equilibrar os times.',
                style: TextStyle(color: ctx.pal.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final text = name.text.trim();
              if (text.isEmpty) return;
              if (existing != null) {
                cubit.renamePlayer(existing.id, text);
                cubit.setLevel(existing.id, level);
                Navigator.pop(ctx, existing.id);
                return;
              }
              Navigator.pop(ctx, cubit.addPlayer(text, level: level).id);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  ).whenComplete(name.dispose);
}

/// Cola a lista do WhatsApp e transforma em jogadores. Devolve os ids.
Future<List<String>?> showPasteList(BuildContext context) =>
    showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: context.read<VolleyCubit>(),
        child: const _PasteListSheet(),
      ),
    );

class _PasteListSheet extends StatefulWidget {
  const _PasteListSheet();

  @override
  State<_PasteListSheet> createState() => _PasteListSheetState();
}

class _PasteListSheetState extends State<_PasteListSheet> {
  final _text = TextEditingController();
  List<String>? _names;

  /// Nomes que já existem no cadastro e o organizador quer como registro novo
  /// (o segundo "João" do grupo).
  final _asNew = <String>{};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _parse() {
    final names = parseNameList(_text.text);
    if (names.isEmpty) {
      showToast(context, 'Nenhum nome reconhecido na lista.', error: true);
      return;
    }
    setState(() => _names = names);
  }

  void _import() {
    final cubit = context.read<VolleyCubit>();
    final result = cubit.importNames(_names!, asNew: _asNew);
    Navigator.pop(context, [for (final p in result.all) p.id]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final state = context.watch<VolleyCubit>().state;
    final names = _names;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Colar lista do WhatsApp',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Cole a lista do grupo como ela veio: a numeração e os emojis '
              'saem sozinhos.',
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (names == null) ...[
              TextField(
                controller: _text,
                maxLines: 8,
                minLines: 5,
                decoration: const InputDecoration(
                  alignLabelWithHint: true,
                  hintText: '1. João\n2 - Maria\n3) Pedro',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: _parse, child: const Text('Continuar')),
            ] else ...[
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final name in names)
                      _NameRow(
                        name: name,
                        existing: state.byName(name).firstOrNull,
                        asNew: _asNew.contains(name),
                        onAsNew: (v) => setState(
                          () => v ? _asNew.add(name) : _asNew.remove(name),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _import,
                child: Text('Usar ${names.length} nomes'),
              ),
              TextButton(
                onPressed: () => setState(() => _names = null),
                child: const Text('Voltar e corrigir'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  final String name;
  final VolleyPlayer? existing;
  final bool asNew;
  final ValueChanged<bool> onAsNew;

  const _NameRow({
    required this.name,
    required this.existing,
    required this.asNew,
    required this.onAsNew,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (existing != null)
                  Text(
                    asNew
                        ? 'vai virar um registro novo'
                        : 'já no cadastro: o mesmo jogador',
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (existing != null)
            TextButton(
              onPressed: () => onAsNew(!asNew),
              child: Text(asNew ? 'É o mesmo' : 'É outro'),
            )
          else
            Icon(Icons.person_add_alt_rounded, size: 18, color: p.muted),
        ],
      ),
    );
  }
}
