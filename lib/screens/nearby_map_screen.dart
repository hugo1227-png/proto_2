import '../widgets/direct_map.dart'
    if (dart.library.js_interop) '../widgets/direct_map_web.dart';

import 'dart:ui' as ui;
import 'dart:async';

import '../services/maps_readiness.dart'
    if (dart.library.js_interop) '../services/maps_readiness_web.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/action_feedback.dart';

import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../models/place.dart';
import '../services/discovery_service.dart';
import '../services/context_search.dart';
import '../services/favorites_service.dart';
import '../services/gundua_api_client.dart';
import '../services/location_service.dart';
import '../services/place_service.dart';
import '../services/place_search_service.dart';
import '../theme/gundua_theme.dart';
import '../widgets/location_picker.dart';
import '../widgets/place_photo.dart';
import 'place_details_screen.dart';

class NearbyMapScreen extends StatefulWidget {
  const NearbyMapScreen({super.key});
  @override
  State<NearbyMapScreen> createState() => _NearbyMapScreenState();
}

class _NearbyMapScreenState extends State<NearbyMapScreen> {
  static const _accent = GunduaTheme.accent;
  static const _ink = GunduaTheme.ink;
  static const _categories = <_Category>[
    _Category(
      'Restaurantes',
      'catering.restaurant',
      Icons.restaurant,
      GunduaTheme.accent,
    ),
    _Category(
      'Monumentos',
      'tourism.sights',
      Icons.account_balance,
      Color(0xFF5965A8),
    ),
    _Category(
      'Museus',
      'entertainment.museum',
      Icons.museum,
      Color(0xFF805398),
    ),
    _Category(
      'Natureza',
      'natural,leisure.park',
      Icons.park,
      Color(0xFF24574D),
    ),
    _Category(
      'Cultura',
      'entertainment.culture',
      Icons.theater_comedy,
      Color(0xFFAA526D),
    ),
    _Category('Praias', 'beach', Icons.beach_access, Color(0xFF287C9C)),
    _Category(
      'Praças',
      'tourism.sights.square',
      Icons.location_city,
      Color(0xFF927347),
    ),
  ];
  static const _clusterId = ClusterManagerId('gundua_places');
  static const _configured = bool.fromEnvironment('GUNDUA_GOOGLE_MAPS');
  bool get _mapSupported =>
      _configured &&
      (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);
  bool get _mapEnabled => _mapSupported && _mapsReady && !_mapsFailed;
  bool _mapsReady = false;
  bool _mapsFailed = false;
  bool _checkingMap = false;
  Timer? _mapWatch;
  DateTime? _mapStarted;
  int _mapAttempt = 0;

  void _retryMap() {
    _mapWatch?.cancel();
    if (_mapsFailed) retryMaps();
    if (!_mapSupported || !mounted) return;
    setState(() {
      _mapsFailed = false;
      _mapsReady = false;
      _checkingMap = true;
      _listMode = false;
      _map = null;
      _webMove = null;
      _mapStarted = null;
      _mapAttempt++;
    });
    final start = DateTime.now();
    void check() {
      if (!mounted) return;
      final ready = mapsReady();
      if (mapsAuthFailed() ||
          (!ready && DateTime.now().difference(start).inSeconds >= 35) ||
          (!_listMode &&
              _center != null &&
              _mapStarted != null &&
              _map == null &&
              _webMove == null &&
              DateTime.now().difference(_mapStarted!).inSeconds >= 35)) {
        _mapWatch?.cancel();
        setState(() {
          _mapsFailed = true;
          _mapsReady = false;
          _checkingMap = false;
          _map = null;
          _webMove = null;
        });
        return;
      }
      if (ready && !_mapsReady) {
        setState(() {
          _mapsReady = true;
          _checkingMap = false;
        });
        if (!kIsWeb) {
          _makeIcons().catchError((Object _) {});
        }
      }
      if (ready && _center != null && !_listMode && _mapStarted == null) {
        _mapStarted = DateTime.now();
      }
    }

    _mapWatch = Timer.periodic(
      const Duration(milliseconds: 400),
      (_) => check(),
    );
    check();
  }

  void _toggleMap() {
    setState(() {
      _listMode = !_listMode;
      _map = null;
      _webMove = null;
      _mapStarted = null;
    });
  }

  final _service = PlaceService();
  final _favorites = FavoritesService();
  final _cards = PageController(viewportFraction: .88, keepPage: false);
  final _icons = <String, BitmapDescriptor>{};
  final _selected = <String>{}; // empty = all categories
  final _favoriteIds = <String>{};
  final _favoriteBusy = <String>{};
  Set<String> _recommended = {};
  Map<String, Map<String, dynamic>> _sourceRows = {};
  List<Place> _places = [];
  GoogleMapController? _map;
  void Function(LatLng, double)? _webMove;
  AppLocation? _location;
  LatLng? _center;
  LatLng? _cameraTarget;
  LatLng? _lastSearch;
  double _zoom = 13;
  int _radius = 5000;
  int _request = 0;
  int _selectionIndex = 0;
  bool _loading = false;
  bool _partial = false;
  bool _satellite = false;
  bool _onlyFavorites = false;
  bool _onlyRecommended = false;
  bool _onlyCommunity = false;
  bool _onlyBudget = false;
  bool _onlyRated = false;
  bool _listMode = false;
  bool _suppressCardMove = false;
  bool _cameraMoved = false;
  String? _error;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    LocationPreferenceService.selection.addListener(_locationChanged);
    _restoreLocation();
    _loadFavorites();
    if (_mapSupported) _retryMap();
  }

  @override
  void dispose() {
    _mapWatch?.cancel();
    _disposed = true;
    _request++;
    LocationPreferenceService.selection.removeListener(_locationChanged);
    _cards.dispose();
    // GoogleMap owns and disposes its controller when unmounted.
    super.dispose();
  }

  Future<void> _restoreLocation() async {
    try {
      final location = await LocationPreferenceService().getSelected();
      if (!mounted || _disposed || _location != null) return;
      if (location != null) _applyLocation(location);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível restaurar a localização.');
      }
    }
  }

  void _locationChanged() {
    final location = LocationPreferenceService.selection.value;
    if (!mounted) return;
    if (location == null) {
      _request++;
      setState(() {
        _location = null;
        _center = null;
        _places = [];
        _loading = false;
        _error = null;
        _map = null;
        _webMove = null;
        _mapStarted = null;
      });
    } else {
      _applyLocation(location);
    }
  }

  void _applyLocation(AppLocation location) {
    final target = LatLng(location.latitude, location.longitude);
    if (_location?.latitude == location.latitude &&
        _location?.longitude == location.longitude &&
        _location?.label == location.label &&
        _location?.isDeviceLocation == location.isDeviceLocation) {
      return;
    }
    setState(() {
      _location = location;
      _center = target;
      _cameraTarget = target;
      _lastSearch = null;
      _cameraMoved = false;
      _zoom = 13;
      _places = [];
      _recommended = {};
    });
    _move(target, 13);
    _load(target);
  }

  Future<void> _chooseLocation() async {
    final location = await LocationPicker.show(context);
    if (mounted && location != null) _applyLocation(location);
  }

  Future<void> _gps() async {
    try {
      final position = await LocationService.getCurrentPosition();
      if (!mounted) return;
      final location = AppLocation(
        label: 'Perto de ti',
        latitude: position.latitude,
        longitude: position.longitude,
        isDeviceLocation: true,
      );
      await LocationPreferenceService().save(location);
      if (mounted) {
        _applyLocation(location);
        _move(LatLng(position.latitude, position.longitude), 14);
      }
    } catch (_) {
      if (mounted) {
        _message(
          'GPS indisponível. Autoriza a localização ou escolhe uma cidade.',
        );
      }
    }
  }

  Future<void> _move(LatLng target, double zoom) async {
    if (kIsWeb) {
      _webMove?.call(target, zoom);
      return;
    }
    try {
      await _map?.animateCamera(CameraUpdate.newLatLngZoom(target, zoom));
    } catch (_) {
      /* map not yet ready */
    }
  }

  void _message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));

  Future<void> _loadFavorites() async {
    try {
      if (GunduaApiClient.isConfigured && !await GunduaApiClient().hasSession) {
        return;
      }
      final favorites = await _favorites.getFavorites();
      if (!mounted) return;
      setState(() {
        _favoriteIds
          ..clear()
          ..addAll(favorites.map(_favorites.getPlaceId));
      });
    } catch (_) {
      /* browsing remains available */
    }
  }

  Map<String, dynamic> _payload(Place p) => {
    ...?_sourceRows[p.id],
    ...p.toMap(),
  };
  bool _saved(Place p) =>
      _favoriteIds.contains(_favorites.getPlaceId(_payload(p)));
  Future<void> _toggleFavorite(Place p) async {
    if (_favoriteBusy.contains(p.id)) return;
    setState(() => _favoriteBusy.add(p.id));
    try {
      final saved = _saved(p)
          ? await _favorites.removeFavorite(_payload(p))
          : await _favorites.addFavorite(_payload(p));
      if (!mounted) return;
      setState(() {
        final id = _favorites.getPlaceId(_payload(p));
        if (saved) {
          _favoriteIds.add(id);
        } else {
          _favoriteIds.remove(id);
        }
        _selectionIndex = 0;
      });
      _resetCards();
    } catch (_) {
      if (mounted) {
        _message('Não foi possível guardar. Confirma a sessão e a ligação.');
      }
    } finally {
      if (mounted) setState(() => _favoriteBusy.remove(p.id));
    }
  }

  Future<Set<String>> _recommend(List<Place> candidates, LatLng center) async {
    // Reuse scores only for independently sourced map candidates. Never add
    // raw Google Places records or any additional candidates from the profile.
    if (!GunduaApiClient.isConfigured || !await GunduaApiClient().hasSession) {
      return {};
    }
    try {
      final api = GunduaApiClient();
      final profile = await api.get('/me/discovery') as Map;
      final weights = (profile['weights'] as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
      );
      final visited = (profile['visited'] as List)
          .map((v) => v.toString())
          .toSet();
      // Preserve canonical OSM IDs even though Place.toMap uses the provider ID.
      for (final p in candidates) {
        if (visited.contains(_favorites.getPlaceId(_payload(p)))) {
          visited.add(_favorites.getPlaceId(p.toMap()));
        }
      }
      final community = <String, double>{};
      try {
        final query = Uri(
          queryParameters: {
            'lat': '${center.latitude}',
            'lon': '${center.longitude}',
          },
        ).query;
        final result = await api.get('/me/discovery/community?$query') as Map;
        final ids = candidates.map((p) => p.id).toSet();
        for (final item in (result['items'] as List).whereType<Map>()) {
          if (item['place'] is! Map || item['score'] is! num) continue;
          final id = (item['place'] as Map)['placeId']?.toString();
          final score = (item['score'] as num).toDouble();
          if (id != null &&
              ids.contains(id) &&
              score.isFinite &&
              score > 0 &&
              score <= 1) {
            community[id] = score;
          }
        }
      } catch (_) {
        /* personal scores still work */
      }
      final ranked = DiscoveryService.rank(
        candidates,
        weights,
        visited,
        community: community,
      );
      if (!ranked.personalized) return {};
      return ranked.places
          .where(
            (p) =>
                (community[p.id] ?? 0) > 0 ||
                [
                  p.category,
                  ...p.categories,
                ].any((c) => (weights[DiscoveryService.category(c)] ?? 0) > 0),
          )
          .take(8)
          .map((p) => p.id)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _load(LatLng center) async {
    final request = ++_request;
    final radius = _radius;
    final categories = _categories
        .where((c) => _selected.isEmpty || _selected.contains(c.label))
        .toList();
    setState(() {
      _loading = true;
      _error = null;
      _partial = false;
      _lastSearch = center;
      _cameraMoved = false;
      _places = [];
      _sourceRows = {};
      _recommended = {};
      _selectionIndex = 0;
    });
    final batches = await Future.wait(
      categories.map((c) async {
        try {
          return await _service.getNearbyPlaces(
            latitude: center.latitude,
            longitude: center.longitude,
            radiusMeters: radius,
            limit: 30,
            categoryFilter: c.api,
            mapCatalogOnly: true,
          );
        } catch (_) {
          return null;
        }
      }),
    );
    if (!mounted || request != _request) return;
    if (batches.every((b) => b == null)) {
      setState(() {
        _loading = false;
        _error = 'Não foi possível pesquisar nesta zona. Tenta novamente.';
      });
      return;
    }
    final places = <String, Place>{};
    final sources = <String, Map<String, dynamic>>{};
    for (var i = 0; i < batches.length; i++) {
      for (final row in batches[i] ?? <Map<String, dynamic>>[]) {
        if (row['latitude'] is! num ||
            row['longitude'] is! num ||
            !PlaceSearchService.matchesCategory(row, categories[i].label)) {
          continue;
        }
        try {
          final p = Place.fromMap({
            ...row,
            'categoryLabel': categories[i].label,
          });
          if (!p.latitude.isFinite ||
              !p.longitude.isFinite ||
              p.latitude.abs() > 90 ||
              p.longitude.abs() > 180) {
            continue;
          }
          final distance = Geolocator.distanceBetween(
            center.latitude,
            center.longitude,
            p.latitude,
            p.longitude,
          );
          if (distance <= radius) {
            places.putIfAbsent(
              p.id,
              () => p.copyWith(distanceMeters: distance),
            );
            sources.putIfAbsent(p.id, () => row);
          }
        } catch (_) {
          /* one malformed record must not break the map */
        }
      }
    }
    final results = places.values.toList()
      ..sort(
        (a, b) => (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0),
      );
    setState(() {
      _places = results;
      _sourceRows = sources;
      _recommended = {};
      _selectionIndex = 0;
      _partial = batches.any((b) => b == null);
      _loading = false;
    });
    _resetCards();
    final recommendations = await _recommend(results, center);
    if (mounted && request == _request) {
      setState(() {
        _recommended = recommendations;
      });
    }
  }

  void _resetCards() {
    _suppressCardMove = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_cards.hasClients) _cards.jumpToPage(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _suppressCardMove = false;
      });
    });
  }

  List<Place> get _visible => _places
      .where(
        (p) =>
            (!_onlyFavorites || _saved(p)) &&
            (!_onlyRecommended || _recommended.contains(p.id)) &&
            (!_onlyCommunity || _sourceRows[p.id]?['userSubmitted'] == true) &&
            (!_onlyBudget || ContextSearch.hasLowPrice(_payload(p))) &&
            (!_onlyRated || (p.rating != null && p.rating! >= 4)),
      )
      .toList();

  void _filterCategory(String? label) {
    setState(() {
      if (label == null) {
        _selected.clear();
      } else if (!_selected.add(label)) {
        _selected.remove(label);
      }
    });
    final target = _cameraTarget ?? _center;
    if (target != null) _load(target);
  }

  void _select(Place p, {bool move = true}) {
    final list = _visible;
    final index = list.indexWhere((item) => item.id == p.id);
    if (index < 0) return;
    setState(() => _selectionIndex = index);
    if (_cards.hasClients) {
      _cards.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
    if (move) _move(LatLng(p.latitude, p.longitude), _zoom < 14 ? 14 : _zoom);
  }

  Future<void> _details(Place p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlaceDetailsScreen(place: _payload(p))),
    );
    if (mounted) _loadFavorites();
  }

  String _distance(double? value) => value == null
      ? ''
      : value < 1000
      ? '${value.round()} m'
      : '${(value / 1000).toStringAsFixed(1)} km';
  _Category _category(String label) => _categories.firstWhere(
    (c) => c.label == label,
    orElse: () => _categories.first,
  );

  Future<BitmapDescriptor?> _drawIcon(
    IconData icon,
    Color color, {
    bool selected = false,
    bool recommended = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(2);
    final paint = Paint()..color = const Color(0x44000000);
    canvas.drawCircle(const Offset(20, 22), 19, paint);
    canvas.drawCircle(
      const Offset(20, 20),
      19,
      paint..color = selected ? _accent : Colors.white,
    );
    canvas.drawCircle(
      const Offset(20, 20),
      selected ? 15 : 17,
      paint..color = color,
    );
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 21,
          color: Colors.white,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(20 - painter.width / 2, 20 - painter.height / 2),
    );
    if (recommended) {
      canvas.drawCircle(const Offset(32, 8), 8, paint..color = Colors.white);
      canvas.drawCircle(const Offset(32, 8), 6, paint..color = _accent);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(80, 84);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final descriptor = bytes == null
        ? null
        : BitmapDescriptor.bytes(
            bytes.buffer.asUint8List(),
            width: 40,
            height: 42,
          );
    image.dispose();
    picture.dispose();
    painter.dispose();
    return descriptor;
  }

  Future<void> _makeIcons() async {
    final result = <String, BitmapDescriptor>{};
    for (final category in _categories) {
      for (final selected in [false, true]) {
        for (final recommended in [false, true]) {
          final descriptor = await _drawIcon(
            category.icon,
            category.color,
            selected: selected,
            recommended: recommended,
          );
          if (descriptor != null) {
            result['${category.label}:$selected:$recommended'] = descriptor;
          }
        }
      }
    }
    final gps = await _drawIcon(Icons.my_location, const Color(0xFF2869D8));
    if (gps != null) result['gps'] = gps;
    if (mounted) setState(() => _icons.addAll(result));
  }

  String? _selectedId(List<Place> places) => places.isEmpty
      ? null
      : places[_selectionIndex.clamp(0, places.length - 1).toInt()].id;

  Set<Marker> _markers(List<Place> places) => {
    if (_location?.isDeviceLocation == true && _center != null)
      Marker(
        markerId: const MarkerId('gundua_gps'),
        position: _center!,
        anchor: const Offset(.5, .5),
        icon: _icons['gps'] ?? BitmapDescriptor.defaultMarker,
        infoWindow: const InfoWindow(title: 'Última localização GPS'),
      ),
    for (final p in places)
      Marker(
        markerId: MarkerId(p.id),
        position: LatLng(p.latitude, p.longitude),
        clusterManagerId: kIsWeb ? null : _clusterId,
        consumeTapEvents: true,
        anchor: const Offset(.5, .5),
        icon:
            _icons['${p.category}:${p.id == _selectedId(places)}:${_recommended.contains(p.id)}'] ??
            BitmapDescriptor.defaultMarker,
        onTap: () => _select(p, move: false),
      ),
  };

  Widget _chip(
    String text,
    IconData icon,
    bool selected,
    VoidCallback action,
  ) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: FilterChip(
      label: Text(text),
      avatar: Icon(icon, size: 17),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => action(),
      selectedColor: GunduaTheme.coralSoft,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? _accent : GunduaTheme.line),
      labelStyle: TextStyle(
        color: selected ? _accent : _ink,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _mapButton(IconData icon, String label, VoidCallback action) =>
      PointerInterceptor(
        child: Material(
          elevation: 3,
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: IconButton(
            tooltip: label,
            onPressed: action,
            icon: Icon(icon, color: _ink),
          ),
        ),
      );

  Widget _card(Place p, {bool compact = false}) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    elevation: 0,
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _details(p),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(
                GunduaTheme.nestedRadius(GunduaTheme.cardRadius, 10),
              ),
              child: SizedBox(
                width: 92,
                height: 94,
                child: p.imageUrl?.isNotEmpty == true
                    ? PlacePhoto(url: p.imageUrl)
                    : ColoredBox(
                        color: GunduaTheme.sage,
                        child: Icon(
                          _category(p.category).icon,
                          color: _category(p.category).color,
                          size: 30,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_recommended.contains(p.id))
                    const Text(
                      'Recomendado para ti',
                      style: TextStyle(
                        fontSize: 11,
                        color: _accent,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else if (_sourceRows[p.id]?['userSubmitted'] == true)
                    const Text(
                      'Comunidade GUNDUA',
                      style: TextStyle(
                        fontSize: 11,
                        color: GunduaTheme.forest,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  Text(
                    '${p.category} · ${_distance(p.distanceMeters)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GunduaTheme.tabularNumbers.copyWith(
                      fontSize: 12,
                      color: GunduaTheme.muted,
                    ),
                  ),
                  if (!compact)
                    Text(
                      p.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: GunduaTheme.muted,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: _saved(p)
                  ? 'Remover dos favoritos'
                  : 'Guardar nos favoritos',
              onPressed: _favoriteBusy.contains(p.id)
                  ? null
                  : () => _toggleFavorite(p),
              icon: ActionFeedback(
                active: _saved(p),
                busy: _favoriteBusy.contains(p.id),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final center = _center;
    final attempt = _mapAttempt;
    return Scaffold(
      backgroundColor: GunduaTheme.canvas,
      appBar: AppBar(
        title: const Text('Explorar no mapa'),
        backgroundColor: GunduaTheme.canvas,
        actions: [
          if (_mapEnabled)
            IconButton(
              onPressed: _toggleMap,
              tooltip: _listMode ? 'Ver mapa' : 'Ver lista',
              icon: Icon(
                _listMode ? Icons.map_outlined : Icons.view_list_outlined,
              ),
            ),
          IconButton(
            onPressed: _chooseLocation,
            tooltip: 'Escolher localização',
            icon: const Icon(Icons.place_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                child: ListTile(
                  leading: const Icon(Icons.search, color: _accent),
                  title: Text(
                    _location?.label ?? 'Escolher localização',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _chooseLocation,
                ),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip(
                    'Todos',
                    Icons.apps,
                    _selected.isEmpty,
                    () => _filterCategory(null),
                  ),
                  for (final c in _categories)
                    _chip(
                      c.label,
                      c.icon,
                      _selected.contains(c.label),
                      () => _filterCategory(c.label),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip('Favoritos', Icons.favorite_border, _onlyFavorites, () {
                    setState(() {
                      _onlyFavorites = !_onlyFavorites;
                      _selectionIndex = 0;
                    });
                    _resetCards();
                  }),
                  _chip('Para ti', Icons.auto_awesome, _onlyRecommended, () {
                    setState(() {
                      _onlyRecommended = !_onlyRecommended;
                      _selectionIndex = 0;
                    });
                    _resetCards();
                  }),
                  _chip(
                    'Comunidade',
                    Icons.groups_outlined,
                    _onlyCommunity,
                    () {
                      setState(() {
                        _onlyCommunity = !_onlyCommunity;
                        _selectionIndex = 0;
                      });
                      _resetCards();
                    },
                  ),
                  _chip('Económico', Icons.payments_outlined, _onlyBudget, () {
                    setState(() {
                      _onlyBudget = !_onlyBudget;
                      _selectionIndex = 0;
                    });
                    _resetCards();
                  }),
                  _chip('4+ estrelas', Icons.star_outline, _onlyRated, () {
                    setState(() {
                      _onlyRated = !_onlyRated;
                      _selectionIndex = 0;
                    });
                    _resetCards();
                  }),
                  PopupMenuButton<int>(
                    tooltip: 'Raio de pesquisa',
                    onSelected: (value) {
                      setState(() => _radius = value);
                      final target = _cameraTarget ?? _center;
                      if (target != null) _load(target);
                    },
                    itemBuilder: (_) => [
                      for (final radius in [1000, 5000, 10000, 20000])
                        PopupMenuItem(
                          value: radius,
                          child: Text('${radius ~/ 1000} km'),
                        ),
                    ],
                    child: Chip(
                      avatar: const Icon(Icons.tune, size: 16),
                      label: Text(
                        '${_radius ~/ 1000} km',
                        style: GunduaTheme.tabularNumbers,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_loading)
              const LinearProgressIndicator(minHeight: 2, color: _accent),
            if (_error != null || _partial)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _error ?? 'Algumas categorias estão indisponíveis.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (_error != null)
                      TextButton(
                        onPressed: center == null
                            ? _chooseLocation
                            : () => _load(_cameraTarget ?? center),
                        child: const Text('Tentar novamente'),
                      ),
                  ],
                ),
              ),
            if (center == null)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.map_outlined, size: 48, color: _accent),
                      const SizedBox(height: 12),
                      const Text('Escolhe uma cidade para explorar.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _chooseLocation,
                        child: const Text('Escolher localização'),
                      ),
                      TextButton.icon(
                        onPressed: _gps,
                        icon: const Icon(Icons.my_location),
                        label: const Text('Usar GPS'),
                      ),
                    ],
                  ),
                ),
              )
            else if (!_mapEnabled || _listMode)
              Expanded(
                child: Column(
                  children: [
                    if (!_mapEnabled)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            if (_checkingMap)
                              const LinearProgressIndicator(minHeight: 2),
                            Text(
                              _checkingMap
                                  ? 'A carregar o mapa. Já podes explorar a lista.'
                                  : !_mapSupported
                                  ? 'O mapa não está disponível neste dispositivo. Explora os lugares na lista.'
                                  : 'Mapa indisponível. Continua a explorar os lugares na lista.',
                              textAlign: TextAlign.center,
                            ),
                            if (_mapsFailed)
                              TextButton.icon(
                                onPressed: _retryMap,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Tentar novamente'),
                              ),
                            if (_mapsFailed && kIsWeb)
                              const Text(
                                'Se o problema continuar, verifica a ligação e atualiza a página.',
                                textAlign: TextAlign.center,
                              ),
                          ],
                        ),
                      ),
                    if (visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _loading
                              ? 'A procurar lugares…'
                              : 'Sem lugares para estes filtros.',
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (_, i) =>
                              _card(visible[i], compact: true),
                        ),
                      ),
                  ],
                ),
              )
            else ...[
              Expanded(
                child: Stack(
                  children: [
                    if (kIsWeb)
                      buildDirectMap(
                        key: ValueKey(attempt),
                        center: _cameraTarget ?? center,
                        zoom: _zoom,
                        satellite: _satellite,
                        places: [
                          if (_location?.isDeviceLocation == true &&
                              _center != null)
                            {
                              'id': 'gundua_gps',
                              'lat': _center!.latitude,
                              'lng': _center!.longitude,
                              'title': 'Última localização GPS',
                              'color': '#2869D8',
                              'selected': false,
                            },
                          for (final p in visible)
                            {
                              'id': p.id,
                              'lat': p.latitude,
                              'lng': p.longitude,
                              'title': p.name,
                              'color':
                                  '#${_category(p.category).color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
                              'selected': p.id == _selectedId(visible),
                            },
                        ],
                        onReady: (move) {
                          if (mounted &&
                              _mapEnabled &&
                              !_listMode &&
                              attempt == _mapAttempt) {
                            _webMove = move;
                          }
                        },
                        onCamera: (target, zoom) {
                          if (!mounted ||
                              !_mapEnabled ||
                              _listMode ||
                              attempt != _mapAttempt)
                            return;
                          _cameraTarget = target;
                          _zoom = zoom;
                          final last = _lastSearch;
                          if (last != null) {
                            final moved =
                                Geolocator.distanceBetween(
                                  last.latitude,
                                  last.longitude,
                                  target.latitude,
                                  target.longitude,
                                ) >
                                300;
                            if (moved != _cameraMoved) {
                              setState(() => _cameraMoved = moved);
                            }
                          }
                        },
                        onTap: (id) {
                          if (!mounted || attempt != _mapAttempt) return;
                          for (final p in _visible) {
                            if (p.id == id) {
                              _select(p, move: false);
                              break;
                            }
                          }
                        },
                        onError: (message) {
                          if (!mounted || attempt != _mapAttempt) return;
                          debugPrint('[GUNDUA Maps] $message');
                          _mapWatch?.cancel();
                          setState(() {
                            _mapsFailed = true;
                            _mapsReady = false;
                            _checkingMap = false;
                            _webMove = null;
                          });
                        },
                      )
                    else
                      GoogleMap(
                        key: ValueKey(attempt),
                        initialCameraPosition: CameraPosition(
                          target: _cameraTarget ?? center,
                          zoom: _zoom,
                        ),
                        onMapCreated: (controller) {
                          if (mounted &&
                              _mapEnabled &&
                              !_listMode &&
                              attempt == _mapAttempt) {
                            _map = controller;
                          }
                        },
                        markers: _markers(visible),
                        clusterManagers: kIsWeb
                            ? <ClusterManager>{}
                            : {ClusterManager(clusterManagerId: _clusterId)},
                        mapType: _satellite
                            ? MapType.satellite
                            : MapType.normal,
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        mapToolbarEnabled: false,
                        compassEnabled: false,
                        rotateGesturesEnabled: false,
                        tiltGesturesEnabled: false,
                        onCameraMove: (position) {
                          _cameraTarget = position.target;
                          _zoom = position.zoom;
                        },
                        onCameraIdle: () {
                          final target = _cameraTarget;
                          final last = _lastSearch;
                          if (target != null && last != null) {
                            final moved =
                                Geolocator.distanceBetween(
                                  last.latitude,
                                  last.longitude,
                                  target.latitude,
                                  target.longitude,
                                ) >
                                300;
                            if (mounted && moved != _cameraMoved) {
                              setState(() => _cameraMoved = moved);
                            }
                          }
                        },
                      ),
                    if (_cameraMoved)
                      Positioned(
                        top: 12,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: PointerInterceptor(
                            child: FilledButton.tonalIcon(
                              onPressed: _loading
                                  ? null
                                  : () => _load(_cameraTarget ?? center),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Pesquisar nesta zona'),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 12,
                      top: 66,
                      child: Column(
                        children: [
                          _mapButton(Icons.my_location, 'Usar GPS', _gps),
                          const SizedBox(height: 8),
                          _mapButton(
                            Icons.layers_outlined,
                            'Alternar satélite',
                            () => setState(() => _satellite = !_satellite),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visible.length} lugares · ${_radius ~/ 1000} km',
                        style: GunduaTheme.tabularNumbers.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (visible.isNotEmpty)
                      Text(
                        '${(_selectionIndex + 1).clamp(1, visible.length)}/${visible.length}',
                        style: GunduaTheme.tabularNumbers.copyWith(
                          fontSize: 12,
                          color: GunduaTheme.muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _loading
                        ? 'A procurar lugares…'
                        : 'Sem lugares para estes filtros.',
                  ),
                )
              else
                SizedBox(
                  height: 124,
                  child: PageView.builder(
                    controller: _cards,
                    itemCount: visible.length,
                    onPageChanged: (i) {
                      if (i >= visible.length) return;
                      setState(() => _selectionIndex = i);
                      final p = visible[i];
                      if (!_suppressCardMove) {
                        _move(LatLng(p.latitude, p.longitude), _zoom);
                      }
                    },
                    itemBuilder: (_, i) => _card(visible[i]),
                  ),
                ),
            ],
            if (center != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 3, 8, 5),
                child: Text(
                  'GUNDUA — Descobre mais.',
                  style: const TextStyle(
                    fontSize: 10,
                    color: GunduaTheme.muted,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Category {
  final String label, api;
  final IconData icon;
  final Color color;
  const _Category(this.label, this.api, this.icon, this.color);
}
