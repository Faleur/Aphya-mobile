import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/session.dart';

import '../../components/ui.dart';
import '../../utils/app_colors.dart';

/// Fond de carte et calcul d'itinéraire : les mêmes que le site (pharmacy_route.js).
/// CARTO (données OpenStreetMap) ; OSRM pour le tracé sur la route.
/// OpenStreetMap d'abord (CARTO affiche maintenant « API KEY REQUIRED »
/// sans clé) ; CARTO en secours si une tuile ne charge pas.
const _tiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _tilesBackup =
    'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';
const _osrm = 'https://router.project-osrm.org/route/v1/driving/';
const kinshasa = LatLng(-4.325, 15.322);

/// Un lieu à afficher sur la carte (pharmacie, position partagée…).
class MapPlace {
  const MapPlace({
    required this.name,
    required this.lat,
    required this.lon,
    this.id,
    this.address = '',
    this.phone = '',
    this.status = '',
    this.isOpen,
  });

  factory MapPlace.fromPharmacy(Map<String, dynamic> p) => MapPlace(
    id: p['id'] as int?,
    name: '${p['name'] ?? 'Pharmacie'}',
    lat: (p['lat'] as num).toDouble(),
    lon: (p['lon'] as num).toDouble(),
    address: [
      p['address'],
      p['commune'],
      p['city'],
    ].whereType<String>().where((s) => s.isNotEmpty).toSet().join(', '),
    phone: '${p['phone'] ?? ''}',
    status: '${p['status'] ?? ''}',
    isOpen: p['is_open'] as bool?,
  );

  static bool hasPosition(Map<String, dynamic> p) =>
      p['lat'] is num && p['lon'] is num;

  final int? id;
  final String name;
  final double lat;
  final double lon;
  final String address;
  final String phone;
  final String status;
  final bool? isOpen;

  LatLng get point => LatLng(lat, lon);
}

/// Couche de tuiles commune à toutes les cartes de l'application.
TileLayer aphyaTiles() => TileLayer(
  urlTemplate: _tiles,
  fallbackUrl: _tilesBackup,
  userAgentPackageName: 'cd.aphya.app',
  maxZoom: 19,
);

Widget mapAttribution() => const Align(
  alignment: Alignment.bottomLeft,
  child: Padding(
    padding: EdgeInsets.all(4),
    child: Text(
      '© Contributeurs OpenStreetMap',
      style: TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
    ),
  ),
);

/// Position du téléphone (demande l'autorisation si besoin) ; null si refusée.
Future<Position?> currentPosition({bool ask = true}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && ask) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  } catch (_) {
    return null;
  }
}

double metersBetween(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

String formatDistance(double meters) => meters < 1000
    ? '${(meters / 10).round() * 10} m'
    : '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0).replaceAll('.', ',')} km';

String formatMinutes(double minutes) {
  final m = minutes.round().clamp(1, 100000);
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return '$h h${r > 0 ? ' ${r.toString().padLeft(2, '0')}' : ''}';
}

enum TravelMode { car, moto, foot }

/// Une étape du trajet, en français.
class RouteStep {
  const RouteStep(this.text, this.point, this.meters, this.icon);

  final String text;
  final LatLng point;
  final double meters;
  final IconData icon;
}

/// Trajet calculé (ou estimé en ligne droite si le service ne répond pas).
class RouteResult {
  const RouteResult({
    required this.points,
    required this.meters,
    required this.carSeconds,
    required this.steps,
    this.estimated = false,
  });

  final List<LatLng> points;
  final double meters;
  final double carSeconds;
  final List<RouteStep> steps;
  final bool estimated;

  /// Durée selon le moyen de transport (circulation de Kinshasa, comme le site).
  double minutes(TravelMode mode) {
    final km = meters / 1000;
    switch (mode) {
      case TravelMode.foot:
        return km / 4.8 * 60;
      case TravelMode.moto:
        return estimated ? km / 30 * 60 : carSeconds / 60 * 0.85;
      case TravelMode.car:
        return estimated ? km / 22 * 60 : carSeconds / 60 * 1.25;
    }
  }

  static RouteResult straight(LatLng from, LatLng to) {
    final m = metersBetween(from, to) * 1.3;
    return RouteResult(
      points: [from, to],
      meters: m,
      carSeconds: m / 1000 / 22 * 3600,
      steps: [
        RouteStep('Dirigez-vous vers la destination', from, m, Icons.north),
        RouteStep('Vous êtes arrivé', to, 0, Icons.flag_rounded),
      ],
      estimated: true,
    );
  }
}

/// Itinéraire par la route (OSRM). Ligne droite estimée en cas d'échec.
Future<RouteResult> fetchRoute(LatLng from, LatLng to) async {
  final url = Uri.parse(
    '$_osrm${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
    '?overview=full&geometries=geojson&steps=true',
  );
  try {
    final res = await http.get(url).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return RouteResult.straight(from, to);
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final routes = j['routes'] as List? ?? const [];
    if (routes.isEmpty) return RouteResult.straight(from, to);
    final r = routes.first as Map<String, dynamic>;
    final coords = ((r['geometry'] as Map)['coordinates'] as List)
        .cast<List>()
        .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
        .toList();
    final steps = <RouteStep>[];
    for (final leg in (r['legs'] as List? ?? const [])) {
      for (final s in ((leg as Map)['steps'] as List? ?? const [])) {
        steps.add(_step(s as Map<String, dynamic>));
      }
    }
    return RouteResult(
      points: coords,
      meters: (r['distance'] as num).toDouble(),
      carSeconds: (r['duration'] as num).toDouble(),
      steps: steps,
    );
  } catch (_) {
    return RouteResult.straight(from, to);
  }
}

RouteStep _step(Map<String, dynamic> s) {
  final m = s['maneuver'] as Map<String, dynamic>;
  final loc = (m['location'] as List).cast<num>();
  final type = '${m['type'] ?? ''}';
  final mod = '${m['modifier'] ?? ''}';
  final name = '${s['name'] ?? ''}'.trim();
  const dirs = {
    'left': 'à gauche',
    'right': 'à droite',
    'slight left': 'légèrement à gauche',
    'slight right': 'légèrement à droite',
    'sharp left': 'franchement à gauche',
    'sharp right': 'franchement à droite',
    'straight': 'tout droit',
    'uturn': 'demi-tour',
  };
  final dir = dirs[mod] ?? '';
  final on = name.isEmpty ? '' : ' sur $name';
  String text;
  switch (type) {
    case 'depart':
      text = 'Partez$on';
    case 'arrive':
      text = 'Vous êtes arrivé à destination';
    case 'roundabout':
    case 'rotary':
      final exit = m['exit'];
      text = exit != null
          ? 'Au rond-point, prenez la ${exit == 1 ? '1re' : '${exit}e'} sortie$on'
          : 'Prenez le rond-point$on';
    case 'fork':
      text = 'À la bifurcation, restez $dir$on';
    case 'end of road':
      text = 'Au bout de la route, tournez $dir$on';
    case 'continue':
    case 'new name':
      text = mod == 'uturn' ? 'Faites demi-tour$on' : 'Continuez $dir$on';
    case 'merge':
      text = 'Rejoignez la voie$on';
    default:
      text = mod == 'uturn'
          ? 'Faites demi-tour$on'
          : mod == 'straight'
          ? 'Continuez tout droit$on'
          : 'Tournez $dir$on';
  }
  IconData icon = Icons.straight_rounded;
  if (type == 'arrive') {
    icon = Icons.flag_rounded;
  } else if (type == 'roundabout' || type == 'rotary') {
    icon = Icons.roundabout_right_rounded;
  } else if (mod.contains('left')) {
    icon = Icons.turn_left_rounded;
  } else if (mod.contains('right')) {
    icon = Icons.turn_right_rounded;
  } else if (mod == 'uturn') {
    icon = Icons.u_turn_left_rounded;
  }
  return RouteStep(
    text.replaceAll(RegExp(r'\s+'), ' ').trim(),
    LatLng(loc[1].toDouble(), loc[0].toDouble()),
    (s['distance'] as num? ?? 0).toDouble(),
    icon,
  );
}

/// Carte plein écran : ma position, la pharmacie, le trajet et le guidage,
/// sans quitter l'application.
class RouteMapView extends StatefulWidget {
  const RouteMapView({super.key, required this.destination, this.onShop});

  final MapPlace destination;

  /// Ouvrir la boutique de la pharmacie (facultatif).
  final VoidCallback? onShop;

  @override
  State<RouteMapView> createState() => _RouteMapViewState();
}

class _RouteMapViewState extends State<RouteMapView> {
  final _map = MapController();
  LatLng? _me;
  double _accuracy = 30;
  RouteResult? _route;
  TravelMode _mode = TravelMode.car;
  bool _locating = true;
  bool _navigating = false;
  bool _arrived = false;
  int _step = 0;
  StreamSubscription<Position>? _watch;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);

  LatLng get _to => widget.destination.point;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final pos = await currentPosition();
    if (!mounted) return;
    if (pos == null) {
      setState(() => _locating = false);
      showMessage(
        context,
        'Position indisponible : activez la localisation pour voir le trajet.',
      );
      return;
    }
    _me = LatLng(pos.latitude, pos.longitude);
    _accuracy = pos.accuracy;
    await _computeRoute();
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _computeRoute() async {
    final from = _me;
    if (from == null) return;
    setState(() => _route = RouteResult.straight(from, _to));
    _fit();
    final r = await fetchRoute(from, _to);
    if (!mounted) return;
    setState(() {
      _route = r;
      _step = 0;
    });
    if (!_navigating) _fit();
  }

  void _fit() {
    final pts = [?_me, _to, ...?_route?.points];
    if (pts.length < 2) return;
    try {
      _map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.fromLTRB(40, 110, 40, 300),
          maxZoom: 17,
        ),
      );
    } catch (_) {}
  }

  void _start() {
    if (_me == null) {
      _locate();
      return;
    }
    setState(() {
      _navigating = true;
      _arrived = false;
    });
    _map.move(_me!, 17);
    _watch?.cancel();
    _watch =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
          ),
        ).listen(
          _onMove,
          onError: (_) {
            if (mounted) showMessage(context, 'Position perdue.');
          },
        );
  }

  void _stop() {
    _watch?.cancel();
    _watch = null;
    setState(() => _navigating = false);
    _fit();
  }

  void _onMove(Position p) {
    if (!mounted) return;
    final me = LatLng(p.latitude, p.longitude);
    final route = _route;
    var step = _step;
    if (route != null) {
      // Étape suivante atteinte : on passe à la suivante.
      while (step + 1 < route.steps.length &&
          metersBetween(me, route.steps[step + 1].point) < 25) {
        step++;
      }
    }
    final arrived = metersBetween(me, _to) < 40;
    setState(() {
      _me = me;
      _accuracy = p.accuracy;
      _step = step;
      _arrived = arrived;
    });
    _map.move(me, _map.camera.zoom < 15 ? 17 : _map.camera.zoom);
    if (arrived) {
      _watch?.cancel();
      _watch = null;
      return;
    }
    // Sorti du trajet : nouveau calcul (au plus toutes les 15 s).
    if (route != null &&
        !route.estimated &&
        DateTime.now().difference(_lastReroute).inSeconds > 15) {
      final off = route.points
          .map((pt) => metersBetween(me, pt))
          .fold<double>(double.infinity, (a, b) => a < b ? a : b);
      if (off > 70) {
        _lastReroute = DateTime.now();
        _computeRoute();
      }
    }
  }

  void _showSteps() {
    final r = _route;
    if (r == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Étapes du trajet',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            if (r.estimated)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Text(
                  'Trajet routier indisponible : direction à vol d’oiseau.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                itemCount: r.steps.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final s = r.steps[i];
                  return ListTile(
                    leading: Icon(s.icon, color: AppColors.primary),
                    title: Text(s.text),
                    trailing: s.meters > 0
                        ? Text(
                            formatDistance(s.meters),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    final r = _route;
    final next = (r != null && _step + 1 < r.steps.length)
        ? r.steps[_step + 1]
        : null;
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _to,
              initialZoom: 15,
              onMapReady: _fit,
            ),
            children: [
              aphyaTiles(),
              if (r != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: r.points,
                      strokeWidth: 6,
                      color: AppColors.primary,
                      borderStrokeWidth: 3,
                      borderColor: Colors.white,
                      pattern: r.estimated
                          ? StrokePattern.dotted(spacingFactor: 2)
                          : const StrokePattern.solid(),
                    ),
                  ],
                ),
              if (_me != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _me!,
                      radius: _accuracy,
                      useRadiusInMeter: true,
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderColor: AppColors.primary.withValues(alpha: 0.3),
                      borderStrokeWidth: 1,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _to,
                    width: 44,
                    height: 52,
                    alignment: Alignment.topCenter,
                    child: const _Pin(),
                  ),
                  if (_me != null)
                    Marker(
                      point: _me!,
                      width: 24,
                      height: 24,
                      child: const _MeDot(),
                    ),
                ],
              ),
              mapAttribution(),
            ],
          ),
          // Barre du haut : retour + consigne de guidage.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RoundButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Retour',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                  if (_navigating && (next != null || _arrived))
                    Expanded(
                      child: _Instruction(
                        icon: _arrived ? Icons.flag_rounded : next!.icon,
                        text: _arrived
                            ? 'Vous êtes arrivé : ${d.name}'
                            : next!.text,
                        distance: _arrived || _me == null
                            ? ''
                            : formatDistance(metersBetween(_me!, next!.point)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 300,
            child: _RoundButton(
              icon: Icons.my_location_rounded,
              tooltip: 'Ma position',
              onTap: () {
                if (_me != null) {
                  _map.move(_me!, 16);
                } else {
                  _locate();
                }
              },
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _Panel(
              place: d,
              route: r,
              mode: _mode,
              locating: _locating,
              hasPosition: _me != null,
              navigating: _navigating,
              onMode: (m) => setState(() => _mode = m),
              onLocate: _locate,
              onStart: _navigating ? _stop : _start,
              onSteps: _showSteps,
              onShop: widget.onShop,
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.place,
    required this.route,
    required this.mode,
    required this.locating,
    required this.hasPosition,
    required this.navigating,
    required this.onMode,
    required this.onLocate,
    required this.onStart,
    required this.onSteps,
    this.onShop,
  });

  final MapPlace place;
  final RouteResult? route;
  final TravelMode mode;
  final bool locating;
  final bool hasPosition;
  final bool navigating;
  final ValueChanged<TravelMode> onMode;
  final VoidCallback onLocate;
  final VoidCallback onStart;
  final VoidCallback onSteps;
  final VoidCallback? onShop;

  @override
  Widget build(BuildContext context) {
    final r = route;
    String arrival(double min) {
      final t = DateTime.now().add(Duration(minutes: min.round()));
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 16)],
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconTile(Icons.local_pharmacy_rounded, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      [
                        if (place.address.isNotEmpty) place.address,
                        if (r != null)
                          '${formatDistance(r.meters)}${r.estimated ? ' (estimé)' : ''}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (place.status.isNotEmpty)
                StatusDot(
                  place.status,
                  color: place.isOpen == true
                      ? AppColors.success
                      : AppColors.textSecondary,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (r == null)
            OutlinedButton.icon(
              onPressed: locating ? null : onLocate,
              icon: locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
              label: Text(
                locating ? 'Recherche de votre position…' : 'Me localiser',
              ),
            )
          else
            Row(
              children: [
                for (final (m, icon, label) in const [
                  (TravelMode.car, Icons.directions_car_rounded, 'Voiture'),
                  (TravelMode.moto, Icons.two_wheeler_rounded, 'Moto'),
                  (TravelMode.foot, Icons.directions_walk_rounded, 'À pied'),
                ]) ...[
                  Expanded(
                    child: _ModeTile(
                      icon: icon,
                      label: label,
                      time: formatMinutes(r.minutes(m)),
                      eta: 'Arrivée ${arrival(r.minutes(m))}',
                      selected: m == mode,
                      onTap: () => onMode(m),
                    ),
                  ),
                  if (m != TravelMode.foot) const SizedBox(width: 8),
                ],
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: hasPosition ? onStart : onLocate,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: navigating
                        ? AppColors.danger
                        : AppColors.primary,
                  ),
                  icon: Icon(
                    navigating ? Icons.stop_rounded : Icons.navigation_rounded,
                  ),
                  label: Text(navigating ? 'Arrêter' : 'Démarrer'),
                ),
              ),
              const SizedBox(width: 8),
              _SquareButton(
                icon: Icons.format_list_bulleted_rounded,
                tooltip: 'Étapes',
                onTap: r == null ? null : onSteps,
              ),
              if (place.phone.isNotEmpty) ...[
                const SizedBox(width: 8),
                _SquareButton(
                  icon: Icons.call_rounded,
                  tooltip: 'Appeler',
                  onTap: () {
                    SessionScope.read(context).api.record('call');
                    launchUrl(
                      Uri(scheme: 'tel', path: place.phone.replaceAll(' ', '')),
                    );
                  },
                ),
              ],
              if (onShop != null) ...[
                const SizedBox(width: 8),
                _SquareButton(
                  icon: Icons.storefront_rounded,
                  tooltip: 'Boutique',
                  onTap: onShop,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.icon,
    required this.label,
    required this.time,
    required this.eta,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String time;
  final String eta;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? AppColors.primarySoft : AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.border,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: InkWell(
      customBorder: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(height: 2),
            Text(
              time,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
            Text(
              eta,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textHint),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Instruction extends StatelessWidget {
  const _Instruction({
    required this.icon,
    required this.text,
    required this.distance,
  });

  final IconData icon;
  final String text;
  final String distance;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12)],
    ),
    child: Row(
      children: [
        Icon(icon, color: Colors.white, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (distance.isNotEmpty)
                Text(
                  distance,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              Text(
                text,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const CircleBorder(),
    elevation: 3,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, color: AppColors.textPrimary),
    ),
  );
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: tooltip,
    onPressed: onTap,
    style: IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      side: const BorderSide(color: AppColors.border),
    ),
    icon: Icon(icon, color: AppColors.primary),
  );
}

class _Pin extends StatelessWidget {
  const _Pin({this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: small ? 30 : 38,
        height: small ? 30 : 38,
        decoration: BoxDecoration(
          color: AppColors.success,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
        ),
        child: Icon(
          Icons.local_pharmacy_rounded,
          color: Colors.white,
          size: small ? 15 : 19,
        ),
      ),
      if (!small) Container(width: 3, height: 10, color: AppColors.success),
    ],
  );
}

class _MeDot extends StatelessWidget {
  const _MeDot();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.primary,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6)],
    ),
  );
}

/// Carte compacte des pharmacies (onglet Find) : touchez une pharmacie
/// pour voir l'itinéraire.
class PharmaciesMap extends StatelessWidget {
  const PharmaciesMap({
    super.key,
    required this.places,
    required this.onSelect,
    this.me,
    this.height = 230,
  });

  final List<MapPlace> places;
  final ValueChanged<MapPlace> onSelect;
  final LatLng? me;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pts = [for (final p in places) p.point, ?me];
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          key: ValueKey('${places.length}-$me'),
          options: MapOptions(
            initialCenter: me ?? (pts.isNotEmpty ? pts.first : kinshasa),
            initialZoom: 12,
            initialCameraFit: pts.length > 1
                ? CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(pts),
                    padding: const EdgeInsets.all(36),
                    maxZoom: 15,
                  )
                : null,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          ),
          children: [
            aphyaTiles(),
            MarkerLayer(
              markers: [
                for (final p in places)
                  Marker(
                    point: p.point,
                    width: 34,
                    height: 34,
                    child: GestureDetector(
                      onTap: () => onSelect(p),
                      child: Tooltip(
                        message: p.name,
                        child: const _Pin(small: true),
                      ),
                    ),
                  ),
                if (me != null)
                  Marker(
                    point: me!,
                    width: 22,
                    height: 22,
                    child: const _MeDot(),
                  ),
              ],
            ),
            mapAttribution(),
          ],
        ),
      ),
    );
  }
}

/// Ouvre la carte de l'itinéraire vers une pharmacie (dans l'application).
void openRoute(BuildContext context, MapPlace place, {VoidCallback? onShop}) {
  SessionScope.read(context).api.record('route');
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => RouteMapView(destination: place, onShop: onShop),
    ),
  );
}
