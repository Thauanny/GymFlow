import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/core/utils/run_format.dart';
import 'package:gymflow/domain/running/geo.dart';
import 'package:gymflow/domain/running/interval_runner.dart';
import 'package:gymflow/domain/running/run_plans.dart';
import 'package:gymflow/models/run.dart';

void main() {
  group('formatação', () {
    test('ritmo, tempo e km', () {
      expect(formatPace(332), '5:32');
      expect(formatPace(null), '--');
      expect(formatRunTime(2527), '42:07');
      expect(formatRunTime(3930), '1:05:30');
      expect(formatKm(5.2), '5,20');
    });

    test('leitura do que a pessoa digita', () {
      expect(parseKm('5,2'), 5.2);
      expect(parseKm('5.2'), 5.2);
      expect(parseKm('0'), isNull);
      expect(parseKm('abc'), isNull);
      expect(parseDuration('42:07'), 2527);
      expect(parseDuration('1:05:30'), 3930);
      expect(parseDuration('40'), 2400); // só minutos
      expect(parseDuration('10:75'), isNull);
      expect(parseDuration(''), isNull);
    });
  });

  group('RunEntry', () {
    test('ritmo e velocidade', () {
      final r = RunEntry(
        id: 'a',
        date: DateTime(2026, 11, 4),
        km: 5,
        seconds: 1800,
      );
      expect(r.paceSecPerKm, 360);
      expect(r.speedKmh, closeTo(10, .001));
    });

    test('vai e volta do JSON, com trajeto', () {
      final r = RunEntry(
        id: 'a',
        date: DateTime(2026, 11, 4, 7, 30),
        km: 3.1,
        seconds: 1000,
        type: 'long',
        source: 'gps',
        notes: 'manhã fria',
        route: const [
          RoutePoint(-23.55052, -46.63331),
          RoutePoint(-23.5506, -46.6334),
        ],
      );
      final back = RunEntry.fromJson(r.toJson());
      expect(back.km, 3.1);
      expect(back.type, 'long');
      expect(back.notes, 'manhã fria');
      expect(back.route, hasLength(2));
      expect(back.route.first.lat, closeTo(-23.55052, 1e-5));
    });
  });

  group('GPS', () {
    // ~111 m por 0,001° de latitude
    GeoFix fix(double lat, int sec, {double acc = 5}) =>
        GeoFix(lat, -46.0, acc, sec * 1000);

    test('haversine: 0,001° de latitude ≈ 111 m', () {
      expect(haversineM(-23.0, -46.0, -23.001, -46.0), closeTo(111, 1));
    });

    test('soma a distância de pontos bons', () {
      final t = RunTracker();
      for (var i = 0; i < 11; i++) {
        t.add(fix(-23.0 + i * 0.0001, i * 3)); // ~11 m a cada 3 s (3,7 m/s)
      }
      expect(t.distanceM, closeTo(111, 3));
      expect(t.points, hasLength(11));
    });

    test('ignora leitura imprecisa, tremida parado e salto impossível', () {
      final t = RunTracker();
      expect(t.add(fix(-23.0, 0)), isTrue);
      expect(t.add(fix(-23.0001, 3, acc: 80)), isFalse); // impreciso
      expect(t.add(fix(-23.00001, 3)), isFalse); // ~1 m: tremida
      expect(t.add(fix(-23.05, 4)), isFalse); // 5 km em 1 s: salto
      expect(t.distanceM, 0);
      expect(t.add(fix(-23.0001, 6)), isTrue);
      expect(t.distanceM, closeTo(11, 1));
    });

    test('pausar não soma o deslocamento feito parado', () {
      final t = RunTracker()..add(fix(-23.0, 0));
      t.pause();
      expect(t.add(fix(-23.01, 600)), isTrue); // recomeça sem somar 1,1 km
      expect(t.distanceM, 0);
    });

    test('trajeto simplificado nunca passa do limite', () {
      final t = RunTracker();
      for (var i = 0; i < 2000; i++) {
        t.add(fix(-23.0 + i * 0.0001, i * 3));
      }
      final s = t.simplified(max: 300);
      expect(s.length, lessThanOrEqualTo(301));
      expect(s.last.lat, t.points.last.lat);
    });
  });

  group('sessão com intervalos', () {
    test('acha o trecho pelo tempo', () {
      const r = IntervalRunner([
        Segment(SegmentKind.warmup, 300),
        Segment(SegmentKind.run, 60),
        Segment(SegmentKind.walk, 90),
      ]);
      expect(r.totalSeconds, 450);
      expect(r.at(0).index, 0);
      expect(r.at(299).remaining, 1);
      final p = r.at(300);
      expect(p.index, 1);
      expect(p.remaining, 60);
      expect(r.at(361).index, 2);
      expect(r.at(450).finished, isTrue);
    });
  });

  group('planos', () {
    test('Do sofá aos 5 km: 9 semanas, 3 treinos por semana', () {
      expect(couchTo5k.weeks, 9);
      expect(couchTo5k.sessions, hasLength(27));
      for (final s in couchTo5k.sessions) {
        expect(s.segments.first.kind, SegmentKind.warmup);
        expect(s.segments.last.kind, SegmentKind.cooldown);
        expect(s.minutes, inInclusiveRange(20, 50), reason: s.title);
      }
      // semana 1: 5 + 8×(1+1,5) + 5 = 30 min
      expect(couchTo5k.sessions.first.minutes, 30);
    });

    test('De 5 km para 10 km: longão cresce até 70 min', () {
      expect(fiveTo10k.weeks, 6);
      expect(fiveTo10k.sessions, hasLength(18));
      expect(fiveTo10k.sessions.last.title, contains('70'));
    });

    test('planById', () {
      expect(planById('c25k'), couchTo5k);
      expect(planById('nada'), isNull);
    });
  });
}
