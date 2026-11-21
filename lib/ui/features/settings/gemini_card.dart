import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../ai/gemini/gemini_settings.dart';
import '../../../ai/gemini/gemini_thinking.dart';
import '../../../core/theme/app_palette.dart';
import '../../../data/backup/file_io.dart';
import '../../widgets/app_card.dart';

const _aiStudioUrl = 'https://aistudio.google.com/apikey';

/// Chave do Gemini (plano grátis do Google AI Studio): melhora a escolha dos
/// exercícios e a leitura do objetivo escrito.
class GeminiCard extends StatefulWidget {
  const GeminiCard({super.key});

  @override
  State<GeminiCard> createState() => _GeminiCardState();
}

class _GeminiCardState extends State<GeminiCard> {
  final _key = TextEditingController();
  bool _editing = false;
  List<String>? _models;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _loadModels() async {
    final list = await context.read<GeminiSettingsCubit>().freeModels();
    if (mounted) setState(() => _models = list);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<GeminiSettingsCubit>();
    final s = cubit.state;
    final p = context.pal;
    final showField = !s.hasKey || _editing;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: p.muted),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'IA do Google (Gemini)',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (s.hasKey)
                Switch(value: s.enabled, onChanged: cubit.setEnabled),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Com uma chave grátis do Google AI Studio, o Gemini escolhe os '
            'exercícios mais adequados ao seu objetivo, nível e queixas (ex.: '
            '"dor no joelho") e entende o texto livre do objetivo. Sem chave, '
            'o app continua montando os treinos pelas próprias regras.',
            style: TextStyle(fontSize: 13, color: p.muted),
          ),
          const SizedBox(height: 12),
          if (showField) ...[
            TextField(
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                hintText: 'Cole aqui a chave (começa com "AIza")',
                prefixIcon: Icon(Icons.key_rounded),
              ),
              onSubmitted: (_) => _save(cubit),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: s.checking ? null : () => _save(cubit),
                  child: Text(s.checking ? 'Testando...' : 'Salvar chave'),
                ),
                TextButton.icon(
                  onPressed: () => openUrl(_aiStudioUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Criar chave grátis'),
                ),
                if (_editing)
                  TextButton(
                    onPressed: () => setState(() => _editing = false),
                    child: const Text('Cancelar'),
                  ),
              ],
            ),
          ] else ...[
            Text(
              'Chave salva: ${s.maskedKey}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _ModelPicker(
              current: s.model,
              models: _models,
              onOpen: _loadModels,
              onChanged: cubit.setModel,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<GeminiThinking>(
              initialValue: s.thinking,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Raciocínio'),
              items: [
                for (final t in GeminiThinking.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (v) => v == null ? null : cubit.setThinking(v),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                s.thinking.note,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _editing = true;
                    _key.clear();
                  }),
                  child: const Text('Trocar chave'),
                ),
                TextButton(
                  onPressed: cubit.removeKey,
                  style: TextButton.styleFrom(foregroundColor: p.danger),
                  child: const Text('Remover chave'),
                ),
              ],
            ),
          ],
          if (s.message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                s.message,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: s.ok ? p.highlight : (s.checking ? p.muted : p.warn),
                ),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'A chave fica só neste aparelho e não entra no backup. O plano '
            'grátis tem limite diário; se ele acabar, o app troca de modelo '
            'e, em último caso, volta às regras próprias.',
            style: TextStyle(fontSize: 11.5, color: p.muted),
          ),
        ],
      ),
    );
  }

  Future<void> _save(GeminiSettingsCubit cubit) async {
    await cubit.saveKey(_key.text);
    if (mounted && cubit.state.ok) {
      setState(() {
        _editing = false;
        _key.clear();
        _models = null;
      });
    }
  }
}

/// Modelo preferido: automático (recomendado) ou um Flash grátis da conta.
class _ModelPicker extends StatelessWidget {
  final String? current;
  final List<String>? models;
  final VoidCallback onOpen;
  final ValueChanged<String?> onChanged;
  const _ModelPicker({
    required this.current,
    required this.models,
    required this.onOpen,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final list = {...?models, ?current}.toList();
    if (models == null) {
      return TextButton.icon(
        onPressed: onOpen,
        icon: const Icon(Icons.tune_rounded, size: 18),
        label: Text('Modelo: ${current ?? 'automático (Flash mais recente)'}'),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: current ?? '',
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Modelo (todos grátis)'),
      items: [
        const DropdownMenuItem(
          value: '',
          child: Text('Automático (recomendado)'),
        ),
        for (final m in list) DropdownMenuItem(value: m, child: Text(m)),
      ],
      onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
    );
  }
}
