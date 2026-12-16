import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

@JS('gunduaDirectMapCreate')
external JSObject _create(
  JSObject element,
  JSNumber lat,
  JSNumber lng,
  JSNumber zoom,
  JSBoolean satellite,
  JSString places,
  JSFunction onReady,
  JSFunction onCamera,
  JSFunction onTap,
  JSFunction onError,
);
@JS('gunduaDirectMapUpdate')
external void _update(JSObject handle, JSString places, JSBoolean satellite);
@JS('gunduaDirectMapMove')
external void _move(JSObject handle, JSNumber lat, JSNumber lng, JSNumber zoom);
@JS('gunduaDirectMapDispose')
external void _dispose(JSObject handle);

Widget buildDirectMap({
  required Key key,
  required LatLng center,
  required double zoom,
  required bool satellite,
  required List<Map<String, Object?>> places,
  required void Function(void Function(LatLng, double)) onReady,
  required void Function(LatLng, double) onCamera,
  required void Function(String) onTap,
  required void Function(String) onError,
}) => _DirectMap(
  key: key,
  center: center,
  zoom: zoom,
  satellite: satellite,
  places: places,
  onReady: onReady,
  onCamera: onCamera,
  onTap: onTap,
  onError: onError,
);

class _DirectMap extends StatefulWidget {
  const _DirectMap({
    super.key,
    required this.center,
    required this.zoom,
    required this.satellite,
    required this.places,
    required this.onReady,
    required this.onCamera,
    required this.onTap,
    required this.onError,
  });
  final LatLng center;
  final double zoom;
  final bool satellite;
  final List<Map<String, Object?>> places;
  final void Function(void Function(LatLng, double)) onReady;
  final void Function(LatLng, double) onCamera;
  final void Function(String) onTap, onError;
  @override
  State<_DirectMap> createState() => _DirectMapState();
}

class _DirectMapState extends State<_DirectMap> {
  JSObject? _handle;
  String? _lastPlaces;
  bool? _lastSatellite;

  void _cameraMove(LatLng target, double zoom) {
    final handle = _handle;
    if (mounted && handle != null) {
      _move(handle, target.latitude.toJS, target.longitude.toJS, zoom.toJS);
    }
  }

  void _elementCreated(Object element) {
    if (!mounted) return;
    try {
      final places = jsonEncode(widget.places);
      _handle = _create(
        element as JSObject,
        widget.center.latitude.toJS,
        widget.center.longitude.toJS,
        widget.zoom.toJS,
        widget.satellite.toJS,
        places.toJS,
        (() {
          if (mounted) widget.onReady(_cameraMove);
        }).toJS,
        ((JSNumber lat, JSNumber lng, JSNumber zoom) {
          if (mounted)
            widget.onCamera(
              LatLng(lat.toDartDouble, lng.toDartDouble),
              zoom.toDartDouble,
            );
        }).toJS,
        ((JSString id) {
          if (mounted) widget.onTap(id.toDart);
        }).toJS,
        ((JSString message) {
          if (mounted) widget.onError(message.toDart);
        }).toJS,
      );
      _lastPlaces = places;
      _lastSatellite = widget.satellite;
    } catch (_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          widget.onError('Não foi possível iniciar a vista Web do mapa.');
      });
    }
  }

  @override
  void didUpdateWidget(covariant _DirectMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final handle = _handle;
    if (handle == null) return;
    final places = jsonEncode(widget.places);
    if (places != _lastPlaces || widget.satellite != _lastSatellite) {
      _update(handle, places.toJS, widget.satellite.toJS);
      _lastPlaces = places;
      _lastSatellite = widget.satellite;
    }
  }

  @override
  void dispose() {
    final handle = _handle;
    _handle = null;
    if (handle != null) _dispose(handle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'div',
    onElementCreated: _elementCreated,
  );
}
