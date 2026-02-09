import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MapViewScreen extends StatelessWidget {
  final String? placeName;
  final LatLng? location;
  final List<LatLng>? polygonPoints;

  MapViewScreen({this.placeName, this.location, this.polygonPoints});

  @override
  Widget build(BuildContext context) {
    Set<Polygon> polygons = {};
    if (polygonPoints != null && polygonPoints!.length > 2) {
      polygons.add(
        Polygon(
          polygonId: PolygonId('area'),
          points: polygonPoints!,
          fillColor: Colors.purple.withOpacity(0.2),
          strokeColor: Colors.purple,
          strokeWidth: 2,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Map View')),
      body: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: location ?? LatLng(36.8, 10.18), // Fallback center
          zoom: 14,
        ),
        polygons: polygons,
        markers: {
          if (location != null)
            Marker(
              markerId: MarkerId('location'),
              position: location!,
              infoWindow: InfoWindow(title: placeName),
            )
        },
      ),
    );
  }
}
