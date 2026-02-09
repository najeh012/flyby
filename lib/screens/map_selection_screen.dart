// lib/screens/map_selection_screen.dart
import 'dart:math'; // Needed for Point-in-Polygon check
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:cloud_firestore/cloud_firestore.dart'; // Import Firestore

// --- Helper extension for parsing LatLng safely (Included Here) ---
extension LatLngFromJson on LatLng {
  static LatLng? fromJson(Map<String, dynamic>? json) {
    if (json == null) {
       print("LatLngFromJson Error: Received null map");
       return null;
    }
    // Check if keys exist and are numbers
    final latValue = json['latitude'];
    final lngValue = json['longitude'];

    if (latValue is num && lngValue is num) {
      final lat = latValue.toDouble();
      final lng = lngValue.toDouble();
      // Optional: Add validation for coordinate ranges
      if (lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0) {
         // print("LatLngFromJson Success for $json"); // Optional success log
         return LatLng(lat, lng);
      } else {
         print("LatLngFromJson Error: Invalid coordinate range in $json");
         return null;
      }
    } else {
       print("LatLngFromJson Error: 'latitude'(${latValue?.runtimeType}) or 'longitude'(${lngValue?.runtimeType}) missing or not numbers in $json");
       return null; // Keys missing or not numbers
    }
  }
}
// --- End Helper Extension ---


class MapSelectionScreen extends StatefulWidget {
  const MapSelectionScreen({super.key});

  @override
  State<MapSelectionScreen> createState() => _MapSelectionScreenState();
}

class _MapSelectionScreenState extends State<MapSelectionScreen> {
  GoogleMapController? _mapController;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // State for user selection/drawing
  Set<Polygon> _userPolygons = {};
  List<LatLng> _drawingPoints = [];
  bool _isDrawingPolygon = false;
  LatLng? _selectedLocation;

  // State for restricted zones
  Set<Polygon> _restrictedZones = {};
  bool _isLoadingZones = true;

  final _searchController = TextEditingController();

  // Initial map position (Tunisia)
  final LatLng _initialCameraPosition = const LatLng(36.8065, 10.1815);
  final double _initialZoomLevel = 7.0;

  @override
  void initState() {
    super.initState();
    _loadRestrictedZones(); // Load zones when the screen initializes
  }

  @override
  void dispose() {
    _searchController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  // --- Fetch restricted zones from Firestore with DETAILED LOGGING ---
  Future<void> _loadRestrictedZones() async {
    if (!mounted) return;
    setState(() => _isLoadingZones = true);
    print("--- Loading restricted zones START ---");
    try {
      QuerySnapshot snapshot = await _firestore.collection('restricted_zones').get();
      print("Fetched ${snapshot.docs.length} documents from 'restricted_zones'.");
      Set<Polygon> loadedPolygons = {};

      // --- Loop through Firestore documents ---
      for (var doc in snapshot.docs) {
        print("\nProcessing zone doc ID: ${doc.id}"); // Log doc ID
        final data = doc.data() as Map<String, dynamic>?;
        if (data == null) {
           print("  ERROR: Document data is null for ${doc.id}");
           continue; // Skip to next document
        }

        // --- Check 'points' field ---
        final pointsListObject = data['points']; // Get the raw field value
        print("  'points' field type: ${pointsListObject?.runtimeType}");

        if (pointsListObject is List) { // Check if it's a List
          final pointsList = pointsListObject; // Cast to List
          print("  'points' is a List with ${pointsList.length} potential points.");

          if (pointsList.length < 3) {
             print("  WARNING: Skipping zone ${doc.id} - points list has < 3 items.");
             continue; // Skip to next document if not enough points initially
          }

          // --- Process each point in the list ---
          List<LatLng> polygonPoints = []; // Store valid points for this polygon
          int pointIndex = 0;
          for (var p in pointsList) {
            print("    Point Index [$pointIndex]: Raw data = $p (Type: ${p.runtimeType})");
            LatLng? parsedLatLng; // To store the result of parsing

            if (p is GeoPoint) {
              print("      Point is GeoPoint: Lat=${p.latitude}, Lon=${p.longitude}");
              // Basic range check for GeoPoint
              if (p.latitude >= -90.0 && p.latitude <= 90.0 && p.longitude >= -180.0 && p.longitude <= 180.0) {
                 parsedLatLng = LatLng(p.latitude, p.longitude);
              } else {
                 print("      WARNING: GeoPoint coordinates out of range.");
              }
            } else if (p is Map<String, dynamic>) {
              // Use the robust extension (which now includes logging)
              parsedLatLng = LatLngFromJson.fromJson(p);
              print("      Point is Map: Parsed LatLng = $parsedLatLng");
            } else {
              print("      WARNING: Skipping invalid point data format (not GeoPoint or Map): $p");
            }

            // Add to list only if parsing was successful
            if (parsedLatLng != null) {
               polygonPoints.add(parsedLatLng);
            }
            pointIndex++;
          } // End loop through pointsList

          print("  Finished processing points for ${doc.id}. Found ${polygonPoints.length} VALID LatLng points.");

          // --- Check if enough points remain AFTER parsing ---
          if (polygonPoints.length >= 3) {
             final polygonId = PolygonId("restricted_${doc.id}");
             loadedPolygons.add(Polygon(
                polygonId: polygonId, points: polygonPoints,
                fillColor: Colors.red.withOpacity(0.35),
                strokeColor: Colors.red.withOpacity(0.7),
                strokeWidth: 1, consumeTapEvents: false,
             ));
             print("    ✅ Successfully created Polygon object for ${doc.id}");
          } else {
             // This is the warning you were seeing
             print("    ⚠️ WARNING: Restricted zone ${doc.id} has < 3 valid points AFTER parsing. Skipping polygon creation.");
          }
        } else {
           print("  ERROR: 'points' field is not a List for zone ${doc.id}. Skipping.");
        }
      } // end for loop over documents

      // --- Update state after processing all docs ---
      if (mounted) {
        setState(() {
          _restrictedZones = loadedPolygons;
          _isLoadingZones = false;
        });
        print("\n--- Loading restricted zones FINISH ---");
        print("Loaded ${_restrictedZones.length} final restricted zones.");
        // print("Final _restrictedZones state: $_restrictedZones"); // Can be verbose
      }
    } catch (e, stacktrace) {
      print("==== FATAL ERROR loading restricted zones ====");
      print("Error: $e");
      print("Stacktrace: $stacktrace");
      print("==========================================");
      if (mounted) {
        setState(() => _isLoadingZones = false);
        ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text('Fatal error loading zones: $e'), backgroundColor: Colors.red));
      }
    }
  }
  // --- END Load Restricted Zones ---


  // --- Point-in-Polygon Check (Ray Casting Algorithm) ---
  bool _isPointInsidePolygons(LatLng point, Set<Polygon> polygons) {
    for (final polygon in polygons) {
      if (_isPointInsideSinglePolygon(point, polygon.points)) {
        // print("Point $point is INSIDE restricted zone ${polygon.polygonId.value}");
        return true;
      }
    }
    return false;
  }

  bool _isPointInsideSinglePolygon(LatLng point, List<LatLng> polygonVertices) {
    if (polygonVertices.length < 3) return false;
    int intersectCount = 0;
    for (int j = 0; j < polygonVertices.length; j++) {
       LatLng vertA = polygonVertices[j];
       LatLng vertB = polygonVertices[(j + 1) % polygonVertices.length];
       if (_rayCastIntersect(point, vertA, vertB)) {
          intersectCount++;
       }
    }
    return (intersectCount % 2) == 1; // Odd = inside
 }

  bool _rayCastIntersect(LatLng point, LatLng vertA, LatLng vertB) {
    double pointLat = point.latitude; double pointLon = point.longitude;
    double vertALat = vertA.latitude; double vertALon = vertA.longitude;
    double vertBLat = vertB.latitude; double vertBLon = vertB.longitude;

    // Sort vertices by latitude
    if (vertALat > vertBLat) {
       final tempLat = vertALat; final tempLon = vertALon;
       vertALat = vertBLat; vertALon = vertBLon;
       vertBLat = tempLat; vertBLon = tempLon;
    }
    // Rule 1 & 2: Point is outside vertical bounds or strictly to the right of bounding box
    if (pointLat < vertALat || pointLat >= vertBLat || pointLon >= max(vertALon, vertBLon)) {
       return false;
    }
    // Rule 3: Point is strictly to the left of bounding box
    if (pointLon < min(vertALon, vertBLon)) {
       return true;
    }
    // Rule 4: Calculate intersection of ray with edge line segment
    double edgeLon;
    if ((vertBLat - vertALat).abs() < 1e-9) { // Handle horizontal line segment case
       edgeLon = min(vertALon, vertBLon); // Use the left endpoint's longitude
    } else {
       // Calculate the slope of the edge (lon changes per unit lat)
       double slope = (vertBLon - vertALon) / (vertBLat - vertALat);
       // Calculate the longitude on the edge at the point's latitude
       edgeLon = vertALon + (pointLat - vertALat) * slope;
    }
    // Check if the point's longitude is less than the edge's longitude at that latitude
    return pointLon < edgeLon;
  }
  // --- END Point-in-Polygon Check ---


  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
     print("Map Created.");
  }

  // Validate tap location
  void _onMapTapped(LatLng location) {
    // print("Map tapped at: $location"); // Can be verbose
    if (_isLoadingZones) return;

    if (_isPointInsidePolygons(location, _restrictedZones)) {
       print("Tap rejected: Inside restricted zone.");
       if(mounted) ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Cannot select location within a restricted zone.'), backgroundColor: Colors.orange));
       return;
    }

    // If tap is valid, proceed
    if (_isDrawingPolygon) {
      setState(() => _drawingPoints.add(location));
      // print("Added point to drawing. Total points: ${_drawingPoints.length}");
    } else {
      setState(() { _selectedLocation = location; _userPolygons.clear(); _drawingPoints.clear(); });
      print("Selected single location: $_selectedLocation");
    }
  }

  Future<void> _handleSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();

    setState(() { _selectedLocation = null; _userPolygons.clear(); _drawingPoints.clear(); _isDrawingPolygon = false; });
    print("Searching for: '$query'");

    try {
      List<geo.Location> locations = await geo.locationFromAddress(query);
      if (!mounted) return;

      if (locations.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Location not found'))); return;
      }

      final targetLocation = LatLng(locations.first.latitude, locations.first.longitude);

      // Validate search result before moving/selecting
      if (_isPointInsidePolygons(targetLocation, _restrictedZones)) {
         print("Search result rejected: Inside restricted zone.");
         ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Searched location is within a restricted zone.'), backgroundColor: Colors.orange));
         return;
      }

      _mapController?.animateCamera( CameraUpdate.newLatLngZoom(targetLocation, 15.0));
      setState(() => _selectedLocation = targetLocation); // Select the valid searched location
      print("Moved to and selected searched location: $targetLocation");

    } catch (e) {
       print("Error during search: $e");
       if (mounted) ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text('Error searching: $e'), backgroundColor: Colors.red));
    }
  }


  void _toggleDrawingMode() {
     setState(() {
       _isDrawingPolygon = !_isDrawingPolygon; _drawingPoints.clear(); _selectedLocation = null;
     });
     print("Drawing mode toggled: $_isDrawingPolygon");
  }

  // Validate points before finishing polygon
  void _finishPolygon() {
    if (_drawingPoints.length < 3) {
       if(mounted) ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Polygon requires at least 3 points')));
      return;
    }
    // Check if any vertex is inside a restricted zone
    if (_drawingPoints.any((point) => _isPointInsidePolygons(point, _restrictedZones))) {
       print("Polygon rejected: Vertex inside a restricted zone.");
       if(mounted) ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Cannot draw polygon vertices inside restricted zones.'), backgroundColor: Colors.orange));
       return;
    }

    final uniquePolygonId = PolygonId("userpoly_${DateTime.now().millisecondsSinceEpoch}");
    final pointsForPolygon = List<LatLng>.from(_drawingPoints);

    setState(() {
      final newUserPolygon = Polygon( polygonId: uniquePolygonId, points: pointsForPolygon,
          fillColor: Colors.green.withOpacity(0.3), strokeColor: Colors.green.withOpacity(0.7),
          strokeWidth: 2, consumeTapEvents: true, onTap: () => print("Tapped user polygon ${uniquePolygonId.value}") );
      _userPolygons.clear(); _userPolygons.add(newUserPolygon); // Replace previous user polygon
      print("Finished user polygon ${uniquePolygonId.value} with ${pointsForPolygon.length} points.");
      _drawingPoints.clear(); _isDrawingPolygon = false; // Exit drawing mode
    });
  }

  void _clearSelections() {
     setState(() { _selectedLocation = null; _userPolygons.clear(); _drawingPoints.clear(); _isDrawingPolygon = false; });
     print("Cleared selections.");
  }

  Future<void> _submitSelection() async {
    // Re-validate before submitting
    if (_selectedLocation != null && _isPointInsidePolygons(_selectedLocation!, _restrictedZones)) {
        if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selected point is invalid.'), backgroundColor: Colors.red)); return;
    }
    if (_userPolygons.isNotEmpty && _userPolygons.first.points.any((point) => _isPointInsidePolygons(point, _restrictedZones))) {
       if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Drawn area conflicts with restricted zones.'), backgroundColor: Colors.red)); return;
    }

    Map<String, dynamic>? resultData;
    String? placeName; String? placeAddress;

    try {
      if (_userPolygons.isNotEmpty) {
        final polygon = _userPolygons.first; // Assuming only one user polygon
        final polygonData = [ polygon.points.map((p) => {'latitude': p.latitude, 'longitude': p.longitude}).toList() ]; // Ensure format List<List<Map>>
        // Basic centroid calculation for reverse geocoding name/address
        double centerLat = 0, centerLng = 0;
        for (var p in polygon.points) { centerLat += p.latitude; centerLng += p.longitude; }
        centerLat /= polygon.points.length; centerLng /= polygon.points.length;
        try {
            List<geo.Placemark> placemarks = await geo.placemarkFromCoordinates( centerLat, centerLng);
            if (placemarks.isNotEmpty) {
               final pm = placemarks.first;
               placeName = pm.locality ?? pm.subAdministrativeArea ?? 'Selected Area';
               placeAddress = [pm.street, pm.locality, pm.postalCode, pm.country].where((s) => s != null && s.isNotEmpty).join(', ');
            }
        } catch (e) { print("Rev geocode error for polygon center: $e"); }
        resultData = { 'polygons': polygonData, 'location': null, 'placeName': placeName ?? 'Selected Area', 'placeAddress': placeAddress ?? '' };
      }
      else if (_selectedLocation != null) {
         try {
           List<geo.Placemark> placemarks = await geo.placemarkFromCoordinates( _selectedLocation!.latitude, _selectedLocation!.longitude);
           if (placemarks.isNotEmpty) {
             final pm = placemarks.first;
             placeName = pm.name ?? pm.street ?? pm.locality ?? '';
             placeAddress = [pm.street, pm.locality, pm.postalCode, pm.country].where((s) => s != null && s.isNotEmpty).join(', ');
           }
         } catch (e) { print("Rev geocode error for point: $e"); }
        resultData = { 'location': { 'latitude': _selectedLocation!.latitude, 'longitude': _selectedLocation!.longitude }, 'placeName': placeName ?? '', 'placeAddress': placeAddress ?? '', 'polygons': null };
      } else {
         if(mounted) ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Please select a location or draw an area.'))); return;
      }
      if (mounted) Navigator.pop(context, resultData);
    } catch (e) { print("==== ERROR during _submitSelection ====\nError: $e"); if (mounted) ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text('Error preparing selection: $e'), backgroundColor: Colors.red));}
  }

  // --- Build Method ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Flight Zone'),
        actions: [
          IconButton( tooltip: 'Clear Selections', icon: const Icon(Icons.clear_all), onPressed: _clearSelections),
          IconButton( tooltip: _isDrawingPolygon ? 'Cancel Drawing' : 'Draw Polygon Area', icon: Icon(_isDrawingPolygon ? Icons.cancel_outlined : Icons.timeline_outlined), onPressed: _toggleDrawingMode),
          IconButton( tooltip: 'Confirm Selection', icon: const Icon(Icons.check_circle_outline), onPressed: _submitSelection),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _isLoadingZones
            ? const Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(), SizedBox(height: 10), Text("Loading Zones...")],)))
            : Expanded(child: _buildMapWithOverlays()),
        ],
      ),
       floatingActionButton: _isDrawingPolygon && _drawingPoints.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _finishPolygon, label: const Text('Finish Area'), icon: const Icon(Icons.check),
              backgroundColor: _drawingPoints.length < 3 ? Colors.grey[400] : Theme.of(context).floatingActionButtonTheme.backgroundColor,
              foregroundColor: _drawingPoints.length < 3 ? Colors.grey[700] : Theme.of(context).floatingActionButtonTheme.foregroundColor,
            )
          : null,
       floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  // --- Widget Builder Methods ---

  Widget _buildSearchBar() {
    // This code is complete and seems correct based on previous context.
    return Padding(
      padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 4.0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search city, place...',
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12.0),
                 suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton( icon: const Icon(Icons.clear), onPressed: () { _searchController.clear(); FocusScope.of(context).unfocus(); setState(() {}); }, ) : null,
              ),
              onChanged: (value) { setState(() {}); },
              onSubmitted: (_) => _handleSearch(),
              textInputAction: TextInputAction.search,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal( tooltip: 'Search', icon: const Icon(Icons.search), onPressed: _handleSearch ),
        ],
      ),
    );
  }

  Widget _buildMapWithOverlays() {
     // Combine all polygon sets for display
     Set<Polygon> allPolygons = {};
     allPolygons.addAll(_restrictedZones); // Restricted zones (red)
     allPolygons.addAll(_userPolygons);    // Completed user polygon (green)

     // Add preview for polygon being drawn (orange)
     if (_isDrawingPolygon && _drawingPoints.length >= 2) {
        allPolygons.add(Polygon(
           polygonId: const PolygonId('drawing_preview'), points: _drawingPoints,
           fillColor: Colors.orange.withOpacity(0.2), strokeColor: Colors.orange.withOpacity(0.5),
           strokeWidth: 1, consumeTapEvents: false,
        ));
     }

    // Combine all markers
    Set<Marker> markers = {};
    if (_selectedLocation != null && !_isDrawingPolygon) {
       markers.add(Marker( markerId: const MarkerId('selectedLocation'), position: _selectedLocation!, icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)));
    }
    if (_isDrawingPolygon) {
       markers.addAll(_drawingPoints.map((p) => Marker( markerId: MarkerId('draw_pt_${p.hashCode}'), position: p, icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange), anchor: const Offset(0.5, 0.5))));
    }

    // Combine all polylines
    Set<Polyline> polylines = {};
    if (_isDrawingPolygon && _drawingPoints.length > 1) {
       polylines.add(Polyline( polylineId: const PolylineId('drawingPolyline'), points: _drawingPoints, color: Colors.orange.withOpacity(0.8), width: 3, patterns: [PatternItem.dash(10), PatternItem.gap(10)]));
       if (_drawingPoints.length >= 3) { // Show closing line hint
           polylines.add(Polyline( polylineId: const PolylineId('drawingPolyline_closing'), points: [_drawingPoints.last, _drawingPoints.first], color: Colors.orange.withOpacity(0.4), width: 2, patterns: [PatternItem.dot]));
       }
    }

    return GoogleMap(
      onMapCreated: _onMapCreated,
      initialCameraPosition: CameraPosition( target: _initialCameraPosition, zoom: _initialZoomLevel ),
      onTap: _onMapTapped,
      markers: markers,
      polygons: allPolygons,
      polylines: polylines,
      myLocationEnabled: true, myLocationButtonEnabled: true,
      zoomControlsEnabled: true, mapType: MapType.hybrid,
      padding: const EdgeInsets.only(bottom: 60), // Avoid FAB overlap
    );
  }
} // End of _MapSelectionScreenState