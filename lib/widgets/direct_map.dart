import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

// Native platforms keep the existing GoogleMap widget.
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
}) => const SizedBox.shrink();
