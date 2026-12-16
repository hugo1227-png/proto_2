import 'package:flutter/material.dart';

import '../widgets/content_state.dart';

import '../services/travel_preferences.dart';
import '../widgets/demo_friends.dart';
import '../widgets/action_feedback.dart';

import 'package:geolocator/geolocator.dart';

import '../theme/gundua_theme.dart';

import '../models/place.dart';
import '../services/discovery_service.dart';
import '../services/community_places_store.dart';
import '../services/favorites_service.dart';
import '../services/gundua_api_client.dart';
import '../services/location_service.dart';
import '../services/place_service.dart';
import '../services/recently_viewed_service.dart';
import '../services/weekly_highlights_service.dart';
import 'landmark_scan_screen.dart';
import 'nearby_map_screen.dart';
import 'place_details_screen.dart';
import '../widgets/location_picker.dart';
import '../widgets/place_photo.dart';
import '../widgets/friends_feed.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onGoExplore,
    this.onSearch,
    this.refreshToken = 0,
  });

  final VoidCallback? onGoExplore;
  final ValueChanged<String>? onSearch;
  final int refreshToken;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color background = GunduaTheme.canvas;
  static const Color textColor = GunduaTheme.ink;
  static const Color secondaryColor = GunduaTheme.muted;
  static const Color accentColor = GunduaTheme.accent;
  static const Color cardColor = Colors.white;

  final TextEditingController _searchController = TextEditingController();
  final PlaceService _placeService = PlaceService();
  final FavoritesService _favoritesService = FavoritesService();
  final RecentlyViewedService _recentlyViewedService = RecentlyViewedService();

  List<Map<String, dynamic>> _recentlyViewedPlaces = [];
  List<Place> _hiddenGems = [];
  bool _personalized = false;
  bool _collaborative = false;
  int _recommendationRequest = 0;
  List<Place> _topPlaces = [];
  List<Place> _ratedTopPlaces = [];
  Map<String, dynamic>? _weeklyPlace;
  String? _ratingsError;
  bool _loadingRatings = false;
  int _locationRequestId = 0;
  int _ratingsRequestId = 0;
  final Set<String> _favoritePlaceIds = {};
  final Set<String> _favoriteBusy = {};
  bool _loadingWeekly = true;
  bool _weeklyFailed = false;
  final Map<String, Future<String?>> _imageFutures = {};

  String _locationName = 'Localização por definir';
  bool _loadingRecentlyViewed = true;
  bool _isLoadingNearby = false;
  bool _loadingRecommendations = false;
  bool _recommendationsFailed = false;
  AppLocation? _selectedLocation;
  int _homeTab = 0;
  bool _openingPlace = false;
  String? _nearbyError;

  @override
  void initState() {
    super.initState();
    LocationPreferenceService.selection.addListener(_onLocationChanged);
    TravelPreferencesService.changed.addListener(_refreshRecommendations);
    CommunityPlacesStore.instance.added.addListener(_onPlaceAdded);
    CommunityPlacesStore.instance.load();
    _loadWeeklyHighlight();
    _loadRecentlyViewed();
    _loadFavoriteIds();
    _restoreSelectedLocation();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadRecentlyViewed();
      _loadFavoriteIds();
      _loadWeeklyHighlight();
      CommunityPlacesStore.instance.load();
      _refreshRecommendations();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _locationRequestId++;
    _ratingsRequestId++;
    LocationPreferenceService.selection.removeListener(_onLocationChanged);
    TravelPreferencesService.changed.removeListener(_refreshRecommendations);
    CommunityPlacesStore.instance.added.removeListener(_onPlaceAdded);
    super.dispose();
  }

  Future<void> _loadRecentlyViewed() async {
    try {
      final places = await _recentlyViewedService.getRecentlyViewed();
      if (!mounted) {
        return;
      }
      setState(() {
        _recentlyViewedPlaces = places;
        _loadingRecentlyViewed = false;
      });
    } catch (error) {
      debugPrint('Erro ao carregar histórico: $error');
      if (mounted) {
        setState(() => _loadingRecentlyViewed = false);
      }
    }
  }

  Future<void> _loadFavoriteIds() async {
    try {
      final favorites = await _favoritesService.getFavorites();
      if (!mounted) {
        return;
      }
      setState(() {
        _favoritePlaceIds
          ..clear()
          ..addAll(favorites.map(_favoritesService.getPlaceId));
      });
    } catch (error) {
      debugPrint('Erro ao carregar favoritos: $error');
    }
  }

  Future<void> _clearRecentlyViewed() async {
    await _recentlyViewedService.clear();
    if (!mounted) {
      return;
    }
    setState(() => _recentlyViewedPlaces = []);
  }

  void _submitSearch() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      widget.onGoExplore?.call();
      return;
    }
    FocusScope.of(context).unfocus();
    widget.onSearch?.call(query);
  }

  void _onPlaceAdded() {
    if (mounted) _loadNearbyContent();
  }

  Future<void> _loadWeeklyHighlight() async {
    if (!mounted) return;
    setState(() {
      _loadingWeekly = true;
      _weeklyFailed = false;
    });
    try {
      final place = GunduaApiClient.isConfigured
          ? await WeeklyHighlightsService().communityMostVisited()
          : await WeeklyHighlightsService().mostViewedByMe();
      if (mounted) {
        setState(() => _weeklyPlace = place);
      }
    } catch (error) {
      debugPrint('Não foi possível carregar o destaque semanal: $error');
      if (mounted) setState(() => _weeklyFailed = true);
    } finally {
      if (mounted) setState(() => _loadingWeekly = false);
    }
  }

  void _onLocationChanged() {
    final location = LocationPreferenceService.selection.value;
    if (!mounted || location == null) {
      return;
    }
    if (_selectedLocation?.latitude == location.latitude &&
        _selectedLocation?.longitude == location.longitude &&
        _selectedLocation?.label == location.label) {
      return;
    }
    setState(() => _selectedLocation = location);
    _loadNearbyContent(location: location);
    _loadRatedPlaces();
  }

  Future<void> _restoreSelectedLocation() async {
    final location = await LocationPreferenceService().getSelected();
    if (!mounted || location == null) {
      return;
    }
    if (_selectedLocation?.latitude == location.latitude &&
        _selectedLocation?.longitude == location.longitude) {
      return;
    }
    setState(() => _selectedLocation = location);
    _loadRatedPlaces();
    await _loadNearbyContent(location: location);
  }

  Future<void> _chooseLocation() async {
    await LocationPicker.show(context);
    // LocationPicker persiste a selecção; o listener actualiza as páginas.
  }

  Future<void> _loadNearbyContent({AppLocation? location}) async {
    final requestId = ++_locationRequestId;
    final selected = location ?? _selectedLocation;
    if (selected == null) {
      return;
    }

    setState(() {
      _isLoadingNearby = true;
      _locationName = selected.label;
      _nearbyError = null;
      _topPlaces = [];
      _hiddenGems = [];
      _loadingRecommendations = false;
      _recommendationsFailed = false;
      _personalized = false;
      _collaborative = false;
    });
    _recommendationRequest++;

    try {
      final nearby = await _placeService.getNearbyPlaces(
        latitude: selected.latitude,
        longitude: selected.longitude,
        radiusMeters: 20000,
        limit: 100,
        categoryFilter:
            'tourism,entertainment,leisure.park,beach,catering.restaurant',
      );

      final places = <Place>[];
      final seen = <String>{};
      for (final item in nearby) {
        final place = Place.fromMap(item);
        if (place.latitude == 0 && place.longitude == 0) {
          continue;
        }
        if (!seen.add(place.id)) {
          continue;
        }
        final distance = Geolocator.distanceBetween(
          selected.latitude,
          selected.longitude,
          place.latitude,
          place.longitude,
        );
        if (distance <= 20000) {
          places.add(place.copyWith(distanceMeters: distance));
        }
      }
      places.sort(
        (a, b) => (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0),
      );

      if (!mounted || requestId != _locationRequestId) {
        return;
      }
      setState(() {
        _topPlaces = places.take(100).toList();
        _isLoadingNearby = false;
      });
      await _refreshRecommendations();
    } catch (error) {
      if (!mounted || requestId != _locationRequestId) {
        return;
      }
      setState(() {
        _isLoadingNearby = false;
        _nearbyError =
            'Não foi possível carregar lugares próximos. Tenta novamente.';
      });
    }
  }

  final _discoveryService = DiscoveryService();
  Future<void> _refreshRecommendations() async {
    final request = ++_recommendationRequest;
    if (!mounted) return;
    setState(() {
      _loadingRecommendations = true;
      _recommendationsFailed = false;
    });
    try {
      final result = await _discoveryService.recommend(
        List<Place>.of(_topPlaces),
        location: _selectedLocation,
      );
      if (!mounted || request != _recommendationRequest) return;
      setState(() {
        _hiddenGems = result.places;
        _personalized = result.personalized;
        _collaborative = result.collaborative;
      });
    } catch (error) {
      debugPrint('Erro ao carregar recomendações: $error');
      if (mounted && request == _recommendationRequest) {
        setState(() => _recommendationsFailed = true);
      }
    } finally {
      if (mounted && request == _recommendationRequest) {
        setState(() => _loadingRecommendations = false);
      }
    }
  }

  Future<void> _loadRatedPlaces() async {
    final selected = _selectedLocation;
    if (selected == null) return;
    final requestId = ++_ratingsRequestId;
    setState(() {
      _loadingRatings = true;
      _ratedTopPlaces = [];
      _ratingsError = null;
    });
    try {
      final rated = await _placeService.getGoogleTop100Places(
        latitude: selected.latitude,
        longitude: selected.longitude,
      );
      final places = rated.map(Place.fromMap).toList();
      if (!mounted || requestId != _ratingsRequestId) {
        return;
      }
      setState(() {
        _ratedTopPlaces = places;
        _loadingRatings = false;
      });
    } catch (error) {
      if (!mounted || requestId != _ratingsRequestId) {
        return;
      }
      setState(() {
        _loadingRatings = false;
        _ratingsError = error is PlaceRatingsUnavailable
            ? error.message
            : 'Classificações indisponíveis de momento.';
      });
    }
  }

  Widget _exploreAction() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: GunduaTheme.pageInset),
    child: FilledButton.icon(
      onPressed: widget.onGoExplore,
      icon: const Icon(Icons.explore_outlined),
      label: const Text('Explorar lugares'),
    ),
  );

  Widget _weeklyBanner() {
    final data = _weeklyPlace;
    final place = data == null ? null : Place.fromMap(data);
    if (_loadingWeekly && place == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: GunduaTheme.pageInset),
        child: LinearProgressIndicator(minHeight: 3),
      );
    }
    if (place == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: GunduaTheme.pageInset),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _weeklyFailed
                    ? 'Não foi possível carregar o destaque.'
                    : 'Os lugares mais visitados vão aparecer aqui.',
                style: const TextStyle(color: secondaryColor, fontSize: 13),
              ),
            ),
            if (_weeklyFailed)
              TextButton(
                onPressed: _loadWeeklyHighlight,
                child: const Text('Tentar novamente'),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: GunduaTheme.pageInset),
      child: Material(
        color: GunduaTheme.surface,
        borderRadius: BorderRadius.circular(GunduaTheme.heroRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openPlace(data!),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                height: (MediaQuery.sizeOf(context).width * .53)
                    .clamp(180.0, 340.0)
                    .toDouble(),
                child: _placeImage(place),
              ),
              Padding(
                padding: const EdgeInsets.all(GunduaTheme.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: GunduaTheme.ink,
                      ),
                    ),
                    if (_locality(place).isNotEmpty) ...[
                      const SizedBox(height: GunduaTheme.spaceXs),
                      Text(
                        _locality(place),
                        style: const TextStyle(color: GunduaTheme.muted),
                      ),
                    ],
                    const SizedBox(height: GunduaTheme.spaceMd),
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Ver local',
                            style: TextStyle(
                              color: GunduaTheme.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: GunduaTheme.accent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFavorite(Place place) async {
    final id = _favoritesService.getPlaceId(place.toMap());
    if (_favoriteBusy.contains(id)) return;
    setState(() => _favoriteBusy.add(id));
    try {
      final saved = await _favoritesService.toggleFavorite(place.toMap());
      if (!mounted) {
        return;
      }
      setState(() {
        if (saved) {
          _favoritePlaceIds.add(id);
        } else {
          _favoritePlaceIds.remove(id);
        }
      });
      await _refreshRecommendations();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível guardar o favorito.')),
      );
    } finally {
      if (mounted) setState(() => _favoriteBusy.remove(id));
    }
  }

  Future<String?> _loadImage(Place place) => _imageFutures.putIfAbsent(
    place.id,
    () => _placeService.searchPlaceImage(
      [
        place.name,
        place.locality ?? place.address,
      ].where((part) => part.trim().isNotEmpty).join(', '),
    ),
  );

  Future<void> _openPlace(Map<String, dynamic> place) async {
    if (_openingPlace) {
      return;
    }
    _openingPlace = true;
    final navigator = Navigator.of(context);
    try {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PlaceDetailsScreen(place: Map<String, dynamic>.from(place)),
        ),
      );
      if (!mounted) {
        return;
      }
      await _loadRecentlyViewed();
      await _loadFavoriteIds();
      await _loadWeeklyHighlight();
      await _refreshRecommendations();
    } catch (error, stackTrace) {
      debugPrint('Não foi possível abrir os detalhes: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir este local.')),
      );
    } finally {
      _openingPlace = false;
    }
  }

  String _formatDistance(double? meters) {
    if (meters == null) {
      return 'Distância por calcular';
    }
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  String _locality(Place place) {
    if (place.locality?.trim().isNotEmpty == true) {
      return place.locality!;
    }
    final parts = place.address.split(',').map((part) => part.trim()).toList();
    return parts.length > 1 ? parts[parts.length - 2] : place.address;
  }

  Widget _sectionTitle(String title, String subtitle, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        GunduaTheme.pageInset,
        GunduaTheme.sectionGap,
        GunduaTheme.pageInset,
        GunduaTheme.spaceMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(color: secondaryColor, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }

  Widget _placeImage(Place place) =>
      PlacePhoto(url: place.imageUrl, imageFuture: _loadImage(place));

  final Set<String> _dismissPending = {};
  Future<void> _dismissRecommendation(Place place) async {
    if (_dismissPending.contains(place.id)) return;
    setState(() => _dismissPending.add(place.id));
    try {
      if (!await GunduaApiClient().hasSession) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Inicia sessão para personalizar as sugestões.'),
            ),
          );
        }
        return;
      }
      await _discoveryService.dismiss(place);
      if (!mounted) return;
      ++_recommendationRequest;
      setState(
        () => _hiddenGems = _hiddenGems.where((p) => p.id != place.id).toList(),
      );
      await _refreshRecommendations();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vamos mostrar menos sugestões deste género.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível guardar a escolha. Tenta novamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _dismissPending.remove(place.id));
    }
  }

  Widget _buildGemCard(Place place) {
    final id = _favoritesService.getPlaceId(place.toMap());
    final isFavorite = _favoritePlaceIds.contains(id);

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPlace(place.toMap()),
        splashColor: accentColor.withValues(alpha: 0.10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _placeImage(place),
                  if (GunduaApiClient.isConfigured)
                    Positioned(
                      top: 9,
                      left: 9,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: PopupMenuButton<String>(
                          tooltip: 'Opções da sugestão',
                          enabled: !_dismissPending.contains(place.id),
                          onSelected: (_) => _dismissRecommendation(place),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'dismiss',
                              child: Text('Não tenho interesse'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    top: 9,
                    right: 9,
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: isFavorite
                            ? 'Remover dos favoritos'
                            : 'Adicionar aos favoritos',
                        visualDensity: VisualDensity.compact,
                        onPressed: _favoriteBusy.contains(id)
                            ? null
                            : () => _toggleFavorite(place),
                        icon: ActionFeedback(
                          active: isFavorite,
                          busy: _favoriteBusy.contains(id),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: textColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (place.distanceMeters != null) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.near_me_outlined,
                          color: accentColor,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatDistance(place.distanceMeters),
                          style: const TextStyle(
                            color: textColor,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    _locality(place),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: secondaryColor, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopCard(Place place, int index, {bool ranked = true}) {
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPlace(place.toMap()),
        splashColor: accentColor.withValues(alpha: 0.10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _placeImage(place),
                  if (ranked)
                    Positioned(
                      left: 9,
                      top: 9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: textColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          '#${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _locality(place),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: secondaryColor, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (place.rating != null) ...[
                        const Icon(
                          Icons.star_rounded,
                          color: GunduaTheme.rating,
                          size: 13,
                        ),
                        Text(
                          ' ${place.rating!.toStringAsFixed(1)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                      ],
                      if (place.distanceMeters != null)
                        Text(
                          _formatDistance(place.distanceMeters),
                          style: const TextStyle(
                            color: textColor,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationMessage() {
    final message = _nearbyError ?? 'Escolhe uma cidade ou permita o GPS.';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 22),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GunduaTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: const TextStyle(
              color: secondaryColor,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _isLoadingNearby ? null : _chooseLocation,
            icon: _isLoadingNearby
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accentColor,
                    ),
                  )
                : const Icon(Icons.my_location_outlined, size: 17),
            label: Text(
              _isLoadingNearby ? 'A localizar...' : 'Escolher localização',
            ),
            style: TextButton.styleFrom(foregroundColor: accentColor),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 15, 20, 16),
                child: Row(
                  children: [
                    const Text(
                      'gundua',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Identificar lugar por fotografia',
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LandmarkScanScreen(),
                          ),
                        );
                        if (mounted) {
                          await _loadRecentlyViewed();
                          await _refreshRecommendations();
                        }
                      },
                      icon: const Icon(
                        Icons.camera_alt_outlined,
                        color: textColor,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mapa de descoberta',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NearbyMapScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.map_outlined, color: textColor),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: Row(
                  children: List.generate(2, (index) {
                    final selected = _homeTab == index;
                    final label = index == 0 ? 'For You' : 'Friends';
                    return Padding(
                      padding: const EdgeInsets.only(right: 26),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _homeTab = index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Column(
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? textColor : secondaryColor,
                                ),
                              ),
                              const SizedBox(height: 7),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                height: 3,
                                width: selected ? 54 : 0,
                                decoration: BoxDecoration(
                                  color: accentColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            if (_homeTab == 0) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _submitSearch(),
                    decoration: InputDecoration(
                      hintText: 'Lugar, restaurante ou experiência',
                      hintStyle: const TextStyle(
                        color: secondaryColor,
                        fontSize: 13,
                      ),
                      prefixIcon: const Icon(Icons.search, color: textColor),
                      suffixIcon: IconButton(
                        tooltip: 'Pesquisar',
                        onPressed: _submitSearch,
                        icon: const Icon(Icons.arrow_forward, color: textColor),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: GunduaTheme.line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: textColor),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _exploreAction()),
              SliverToBoxAdapter(
                child: _sectionTitle('Destaque da semana', ''),
              ),
              SliverToBoxAdapter(child: _weeklyBanner()),
              SliverToBoxAdapter(
                child: AnimatedBuilder(
                  animation: CommunityPlacesStore.instance,
                  builder: (context, _) {
                    final added = CommunityPlacesStore.instance.places;
                    if (added.isEmpty) return const SizedBox.shrink();
                    final places = added.map(Place.fromMap).toList();
                    return Column(
                      children: [
                        _sectionTitle(
                          'Descobertas da comunidade',
                          GunduaApiClient.isConfigured
                              ? 'Partilhadas pelos exploradores'
                              : 'Guardadas neste dispositivo',
                        ),
                        SizedBox(
                          height: 280,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            scrollDirection: Axis.horizontal,
                            itemCount: places.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) => SizedBox(
                              width: 232,
                              child: _buildGemCard(places[index]),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (!_loadingRecentlyViewed &&
                  _recentlyViewedPlaces.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _sectionTitle(
                    'Vistos recentemente',
                    '',
                    action: TextButton(
                      onPressed: _clearRecentlyViewed,
                      child: const Text(
                        'Limpar',
                        style: TextStyle(color: accentColor),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 186,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      scrollDirection: Axis.horizontal,
                      itemCount: _recentlyViewedPlaces.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, index) {
                        final place = _recentlyViewedPlaces[index];
                        final name = (place['name'] ?? 'Destino').toString();
                        final recentPlace = Place.fromMap(place);
                        final location =
                            (place['locality'] ?? place['location'] ?? '')
                                .toString();
                        return SizedBox(
                          width: 150,
                          child: Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _openPlace(place),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _placeImage(recentPlace)),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: textColor,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          location,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: secondaryColor,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: _sectionTitle(
                  _selectedLocation == null
                      ? 'Perto de ti'
                      : 'Perto de ti · $_locationName',
                  '',
                  action: IconButton(
                    tooltip: 'Alterar localização',
                    onPressed: _chooseLocation,
                    icon: const Icon(
                      Icons.my_location_outlined,
                      color: accentColor,
                    ),
                  ),
                ),
              ),
              if (_topPlaces.isEmpty)
                SliverToBoxAdapter(
                  child: _isLoadingNearby
                      ? const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: GunduaTheme.pageInset,
                          ),
                          child: LinearProgressIndicator(minHeight: 3),
                        )
                      : _buildLocationMessage(),
                )
              else
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 260,
                    child: CarouselView(
                      onTap: (index) => _openPlace(_topPlaces[index].toMap()),
                      itemExtent: 224,
                      shrinkExtent: 204,
                      children: _topPlaces
                          .take(100)
                          .toList()
                          .asMap()
                          .entries
                          .map(
                            (entry) => _buildTopCard(
                              entry.value,
                              entry.key,
                              ranked: false,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: _sectionTitle(
                  _selectedLocation == null
                      ? 'Top 100'
                      : 'Top 100 · $_locationName',
                  '',
                ),
              ),
              if (_ratedTopPlaces.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_loadingRatings)
                          const LinearProgressIndicator(minHeight: 2)
                        else ...[
                          Text(
                            _selectedLocation == null
                                ? 'Escolhe uma localização para ver o Top 100.'
                                : (_ratingsError ??
                                      'Ainda não há classificações disponíveis.'),
                            style: const TextStyle(
                              color: secondaryColor,
                              fontSize: 13,
                            ),
                          ),
                          if (_topPlaces.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Explora mais perto de ti.',
                              style: TextStyle(
                                color: secondaryColor,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          TextButton(
                            onPressed: _selectedLocation == null
                                ? _chooseLocation
                                : _loadRatedPlaces,
                            child: Text(
                              _selectedLocation == null
                                  ? 'Escolher localização'
                                  : 'Tentar novamente',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 260,
                    child: CarouselView(
                      onTap: (index) =>
                          _openPlace(_ratedTopPlaces[index].toMap()),
                      itemExtent: 224,
                      shrinkExtent: 204,
                      children: _ratedTopPlaces
                          .asMap()
                          .entries
                          .map((entry) => _buildTopCard(entry.value, entry.key))
                          .toList(),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: _sectionTitle(
                  'Gundua recomenda',
                  _collaborative
                      ? 'Lugares escolhidos a partir dos teus gostos'
                      : (_personalized
                            ? 'Escolhidos para ti'
                            : 'Descobertas perto de ti'),

                ),
              ),
              if (_hiddenGems.isEmpty &&
                  (_isLoadingNearby || _loadingRecommendations))
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: GunduaTheme.pageInset,
                    ),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      semanticsLabel: 'A carregar recomendações',
                    ),
                  ),
                )
              else if (_hiddenGems.isEmpty && _recommendationsFailed)
                SliverToBoxAdapter(
                  child: ContentRetry(
                    message: 'Não foi possível carregar as recomendações.',
                    onRetry: _refreshRecommendations,
                  ),
                )
              else if (_hiddenGems.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Text(
                      _selectedLocation == null
                          ? 'Escolhe uma localização para receber recomendações.'
                          : 'Ainda não há recomendações disponíveis nesta zona.',
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 270,
                    child: CarouselView(
                      onTap: (index) => _openPlace(_hiddenGems[index].toMap()),
                      itemExtent: 238,
                      shrinkExtent: 210,
                      children: _hiddenGems.map(_buildGemCard).toList(),
                    ),
                  ),
                ),
            ],
            if (_homeTab == 1)
              const SliverToBoxAdapter(
                child: DemoAccess(
                  demo: DemoFriendsFeed(),
                  regular: FriendsFeed(),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 138)),
          ],
        ),
      ),
    );
  }
}
