import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_palette.dart';
import '../../../data/backup/file_io.dart';
import '../../../models/run.dart';

/// Baixar as ruas do OpenStreetMap. Os testes desligam (sem rede).
bool mapTilesEnabled = true;

const _osmTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _osmCopyright = 'https://www.openstreetmap.org/copyright';

/// Zoom de rua (dá para ler o nome das ruas ao redor).
const _streetZoom = 17.0;

/// Mapa do trajeto com as ruas do OpenStreetMap. Trechos sem GPS (pausa ou
/// tela apagada) aparecem tracejados.
///
/// [live]: durante a corrida, centraliza em [current] (a posição de agora, mesmo
/// com sinal fraco) já no zoom de rua, e não aceita arrastar (evita mexer sem
/// querer). Fora dela, enquadra o trajeto todo.
class RouteMap extends StatefulWidget {
  final List<RoutePoint> route;
  final RoutePoint? current;
  final double? height;
  final bool live;
  const RouteMap(
    this.route, {
    this.current,
    this.height = 220,
    this.live = false,
    super.key,
  });

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _controller = MapController();
  bool _ready = false;
  bool _tilesFailed = false;

  static LatLng _ll(RoutePoint p) => LatLng(p.lat, p.lng);

  RoutePoint? get _here =>
      widget.current ?? (widget.route.isEmpty ? null : widget.route.last);

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    final here = _here;
    if (widget.live && _ready && here != null) {
      try {
        final z = _controller.camera.zoom;
        _controller.move(_ll(here), z < 14 ? _streetZoom : z);
      } catch (_) {}
    }
  }

  /// Trechos contínuos e as ligações sem GPS entre eles.
  (List<List<LatLng>>, List<List<LatLng>>) _split() {
    final solid = <List<LatLng>>[];
    final gaps = <List<LatLng>>[];
    for (var i = 0; i < widget.route.length; i++) {
      final p = widget.route[i];
      if (i == 0 || p.gap) {
        if (i > 0) gaps.add([_ll(widget.route[i - 1]), _ll(p)]);
        solid.add([]);
      }
      solid.last.add(_ll(p));
    }
    return (solid, gaps);
  }

  MapOptions _options(Color bg, RoutePoint here) {
    final pts = [for (final p in widget.route) _ll(p)];
    final fit = !widget.live && pts.length > 1
        ? CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(pts),
            padding: const EdgeInsets.all(28),
            maxZoom: _streetZoom,
          )
        : null;
    return MapOptions(
      initialCenter: _ll(here),
      initialZoom: _streetZoom,
      initialCameraFit: fit,
      backgroundColor: bg,
      onMapReady: () => _ready = true,
      interactionOptions: InteractionOptions(
        flags: widget.live
            ? InteractiveFlag.pinchZoom
            : InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
    );
  }

  Widget _dot(Color fill, {double size = 14}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: fill,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2.5),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
    ),
  );

  Widget _badge(BuildContext context, String text, {VoidCallback? onTap}) {
    final p = context.pal;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: p.card.withValues(alpha: .88),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: TextStyle(fontSize: 10.5, color: p.text)),
      ),
    );
  }

  void _onTileError() {
    if (_tilesFailed) return;
    // o erro chega durante o desenho: marca no próximo quadro
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _tilesFailed = true);
    });
  }

  Widget _frame(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: widget.height == null
        ? child
        : SizedBox(height: widget.height, width: double.infinity, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final here = _here;
    if (here == null) {
      // ainda sem nenhuma leitura: nada de mostrar o planeta inteiro
      return _frame(
        Container(
          color: p.cardAlt,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.my_location_rounded, color: p.muted),
              const SizedBox(height: 6),
              Text(
                'Procurando sua localização…',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (solid, gaps) = _split();
    final first = widget.route.isEmpty ? null : _ll(widget.route.first);
    return _frame(
      FlutterMap(
        mapController: _controller,
        options: _options(p.cardAlt, here),
        children: [
          if (mapTilesEnabled)
            TileLayer(
              urlTemplate: _osmTiles,
              userAgentPackageName: 'gymflow.app',
              tileBuilder: dark ? darkModeTileBuilder : null,
              errorTileCallback: (_, _, _) => _onTileError(),
            ),
          PolylineLayer(
            polylines: [
              for (final g in gaps)
                Polyline(
                  points: g,
                  color: p.muted,
                  strokeWidth: 3,
                  pattern: StrokePattern.dashed(segments: const [8, 8]),
                ),
              for (final s in solid)
                if (s.length > 1)
                  Polyline(
                    points: s,
                    color: p.volt,
                    strokeWidth: 5,
                    borderColor: const Color(0xFF111111),
                    borderStrokeWidth: 2,
                  ),
            ],
          ),
          MarkerLayer(
            markers: [
              if (first != null && !widget.live && widget.route.length > 1)
                Marker(point: first, child: _dot(p.highlight)),
              Marker(
                point: _ll(widget.live ? here : widget.route.last),
                width: widget.live ? 22 : 14,
                height: widget.live ? 22 : 14,
                child: _dot(
                  widget.live ? const Color(0xFF1C7ED6) : p.danger,
                  size: widget.live ? 22 : 14,
                ),
              ),
            ],
          ),
          if (_tilesFailed)
            Align(
              alignment: Alignment.topLeft,
              child: _badge(context, 'Sem internet: só o trajeto'),
            ),
          if (mapTilesEnabled)
            Align(
              alignment: Alignment.bottomRight,
              child: _badge(
                context,
                '© OpenStreetMap',
                onTap: () => openUrl(_osmCopyright),
              ),
            ),
        ],
      ),
    );
  }
}
