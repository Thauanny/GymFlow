import 'dart:convert';

/// Erro ao abrir um link de convite (link cortado, antigo ou de outro app).
class VolleyInviteException implements Exception {
  final String message;
  const VolleyInviteException(this.message);
  @override
  String toString() => message;
}

/// Uma pelada na ficha que vai no convite.
class CardPelada {
  final DateTime date;
  final String place, teamName;
  final int wins, losses;

  const CardPelada({
    required this.date,
    required this.place,
    this.teamName = '',
    this.wins = 0,
    this.losses = 0,
  });

  Map<String, dynamic> toJson() => {
    'd': date.toIso8601String().split('T').first,
    if (place.isNotEmpty) 'l': place,
    if (teamName.isNotEmpty) 't': teamName,
    'w': wins,
    'x': losses,
  };

  factory CardPelada.fromJson(Map<String, dynamic> j) => CardPelada(
    date: DateTime.tryParse(j['d'] as String? ?? '') ?? DateTime.now(),
    place: (j['l'] as String?) ?? '',
    teamName: (j['t'] as String?) ?? '',
    wins: (j['w'] as num?)?.toInt() ?? 0,
    losses: (j['x'] as num?)?.toInt() ?? 0,
  );
}

/// A ficha do jogador: presenças, vitórias e as peladas dele.
///
/// Ela viaja dentro do link porque ainda não há banco de dados: o aparelho de
/// quem abre o convite não tem como ler os dados do organizador.
class VolleyCard {
  final int peladas, matches, wins, losses;
  final List<CardPelada> history;

  const VolleyCard({
    this.peladas = 0,
    this.matches = 0,
    this.wins = 0,
    this.losses = 0,
    this.history = const [],
  });

  double get winRate => matches == 0 ? 0 : wins / matches;

  Map<String, dynamic> toJson() => {
    'p': peladas,
    'm': matches,
    'w': wins,
    'x': losses,
    'h': [for (final h in history) h.toJson()],
  };

  factory VolleyCard.fromJson(Map<String, dynamic> j) => VolleyCard(
    peladas: (j['p'] as num?)?.toInt() ?? 0,
    matches: (j['m'] as num?)?.toInt() ?? 0,
    wins: (j['w'] as num?)?.toInt() ?? 0,
    losses: (j['x'] as num?)?.toInt() ?? 0,
    history: [
      for (final h in (j['h'] as List? ?? const []))
        CardPelada.fromJson(Map<String, dynamic>.from(h as Map)),
    ],
  );
}

/// Convite que o organizador manda para o jogador assumir o próprio registro.
///
/// O registro do jogador já existe (criado pelo organizador) e é identificado
/// por [playerId], nunca pelo nome. O [token] é o segredo do convite: só quem
/// recebeu o link consegue vincular a conta, o que evita alguém assumir o
/// histórico de outra pessoa. Enquanto não existe conta, abrir o link só
/// guarda a ficha no armazenamento do aparelho de quem abriu.
class VolleyInvite {
  static const currentVersion = 1;

  final int version;
  final String playerId, token, playerName, organizer;
  final VolleyCard card;
  final DateTime sentAt;

  const VolleyInvite({
    required this.playerId,
    required this.token,
    required this.playerName,
    required this.sentAt,
    this.organizer = '',
    this.card = const VolleyCard(),
    this.version = currentVersion,
  });

  Map<String, dynamic> toJson() => {
    'v': version,
    'pid': playerId,
    'tk': token,
    'n': playerName,
    if (organizer.isNotEmpty) 'o': organizer,
    'c': card.toJson(),
    'at': sentAt.toIso8601String(),
  };

  /// Código que vai na URL do convite.
  String encode() {
    final json = utf8.encode(jsonEncode(toJson()));
    // sem o `=` do fim: link mais curto e sem problema ao colar no WhatsApp
    return base64Url.encode(json).replaceAll('=', '');
  }

  static VolleyInvite decode(String code) {
    try {
      final padded = code.padRight((code.length + 3) ~/ 4 * 4, '=');
      final json = jsonDecode(utf8.decode(base64Url.decode(padded)));
      final map = Map<String, dynamic>.from(json as Map);
      final id = map['pid'];
      final token = map['tk'];
      if (id is! String || id.isEmpty || token is! String) {
        throw const VolleyInviteException('Convite sem jogador.');
      }
      final version = (map['v'] as num?)?.toInt() ?? 1;
      if (version > currentVersion) {
        throw const VolleyInviteException(
          'Este convite foi criado numa versão mais nova do GymFlow. '
          'Atualize o app e abra o link de novo.',
        );
      }
      return VolleyInvite(
        version: version,
        playerId: id,
        token: token,
        playerName: (map['n'] as String?) ?? '',
        organizer: (map['o'] as String?) ?? '',
        card: VolleyCard.fromJson(
          Map<String, dynamic>.from(map['c'] as Map? ?? const {}),
        ),
        sentAt: DateTime.tryParse(map['at'] as String? ?? '') ?? DateTime.now(),
      );
    } on VolleyInviteException {
      rethrow;
    } catch (_) {
      throw const VolleyInviteException(
        'Não deu para ler este convite. Peça ao organizador para enviar o '
        'link de novo (ele pode ter sido cortado na mensagem).',
      );
    }
  }
}

/// Convite aceito, guardado no aparelho de quem abriu o link.
///
/// É o vínculo que uma conta futura vai usar: quando o login existir, a conta
/// se liga a [playerId] com este [token] e o jogador encontra as presenças e
/// vitórias que já estão aqui.
class VolleyLink {
  final String playerId, token, playerName, organizer;
  final VolleyCard card;
  final DateTime claimedAt, sentAt;

  const VolleyLink({
    required this.playerId,
    required this.token,
    required this.playerName,
    required this.claimedAt,
    required this.sentAt,
    this.organizer = '',
    this.card = const VolleyCard(),
  });

  factory VolleyLink.fromInvite(VolleyInvite i, {DateTime? at}) => VolleyLink(
    playerId: i.playerId,
    token: i.token,
    playerName: i.playerName,
    organizer: i.organizer,
    card: i.card,
    sentAt: i.sentAt,
    claimedAt: at ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'pid': playerId,
    'tk': token,
    'n': playerName,
    if (organizer.isNotEmpty) 'o': organizer,
    'c': card.toJson(),
    'at': claimedAt.toIso8601String(),
    's': sentAt.toIso8601String(),
  };

  static VolleyLink? fromJson(Map<String, dynamic> j) {
    final id = j['pid'];
    if (id is! String || id.isEmpty) return null;
    return VolleyLink(
      playerId: id,
      token: (j['tk'] as String?) ?? '',
      playerName: (j['n'] as String?) ?? '',
      organizer: (j['o'] as String?) ?? '',
      card: VolleyCard.fromJson(
        Map<String, dynamic>.from(j['c'] as Map? ?? const {}),
      ),
      claimedAt: DateTime.tryParse(j['at'] as String? ?? '') ?? DateTime.now(),
      sentAt: DateTime.tryParse(j['s'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
