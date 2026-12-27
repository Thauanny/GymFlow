import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/domain/volley/name_list.dart';

void main() {
  test('lê a lista numerada do grupo', () {
    final names = parseNameList('''
Lista de vôlei sábado 🏐
1. João
2 - Maria Silva
3) Pedro 🏐
*4.* Ana (leva a bola)
- Carlos
''');
    expect(names, ['João', 'Maria Silva', 'Pedro', 'Ana', 'Carlos']);
  });

  test('tira repetidos e linhas que não são nome', () {
    final names = parseNameList('''
Confirmados:
1. joão
2. João
Pix: 11999998888
Horário 9h
''');
    expect(names, ['João']);
  });

  test('aceita nomes separados por vírgula e com apóstrofo', () {
    expect(
      parseNameList("João, Maria D'Ávila, Pedro"),
      ["João", "Maria D'Ávila", "Pedro"],
    );
  });

  test('texto vazio não vira jogador', () {
    expect(parseNameList('   \n\n 1. \n•'), isEmpty);
  });
}
