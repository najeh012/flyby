// lib/screens/super_admin_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_application_1/screens/dashboard_screen.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Adjust imports as needed
import '../services/auth_screen.dart'; // For logout

// Assuming LatLngFromJson extension is defined in a shared file or here
extension LatLngFromJson on LatLng {
  static LatLng? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final lat = (json['latitude'] as num?)?.toDouble();
    final lng = (json['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }
}


class SuperAdminScreen extends StatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  State<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends State<SuperAdminScreen> {
  GoogleMapController? _mapController;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // State for managing restricted zones
  Set<Polygon> _restrictedZones = {}; // Holds fetched/drawn restricted zones
  List<LatLng> _drawingPoints = []; // Points for the polygon currently being drawn or edited
  bool _isDrawing = false; // Toggles drawing mode for new zones
  bool _isLoadingZones = true; // Loading indicator
  String? _selectedZoneId; // ID of the zone selected for modification/deletion
  bool _isEditingZone = false; // Flag to indicate if we're in editing mode

  // Initial map position (Tunisia)
  final LatLng _initialCameraPosition = const LatLng(36.8065, 10.1815);
  final double _initialZoomLevel = 7.0;

  @override
  void initState() {
    super.initState();
    _loadRestrictedZones();
  }

  // --- Fetch existing restricted zones from Firestore ---
  Future<void> _loadRestrictedZones() async {
    setState(() => _isLoadingZones = true);
    print("Loading restricted zones...");
    try {
      QuerySnapshot snapshot = await _firestore.collection('restricted_zones').get();
      Set<Polygon> loadedPolygons = {};

      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>?;
        if (data != null && data.containsKey('points') && data['points'] is List) {
          final pointsList = data['points'] as List;
          List<LatLng> polygonPoints = pointsList.map((p) {
            // Assuming points are stored as GeoPoint or Map<String, double>
            if (p is GeoPoint) {
              return LatLng(p.latitude, p.longitude);
            } else if (p is Map<String, dynamic>) {
               // Use the extension, handle potential null
               return LatLngFromJson.fromJson(p);
            }
            return null; // Invalid point format
          }).whereType<LatLng>().toList(); // Filter out any null points

          if (polygonPoints.length >= 3) {
            final polygonId = PolygonId(doc.id); // Use document ID as polygon ID
            loadedPolygons.add(Polygon(
              polygonId: polygonId,
              points: polygonPoints,
              fillColor: Colors.red.withOpacity(0.4), // Distinct color for restricted zones
              strokeColor: Colors.red.withOpacity(0.8),
              strokeWidth: 2,
              consumeTapEvents: true,
              onTap: () => _handleZoneTap(polygonId.value), // Handle tap on existing zone
            ));
          }
        }
      }

      if (mounted) {
        setState(() {
          _restrictedZones = loadedPolygons;
          _isLoadingZones = false;
        });
        print("Loaded ${_restrictedZones.length} restricted zones.");
      }
    } catch (e) {
      print("Error loading restricted zones: $e");
      if (mounted) {
        setState(() => _isLoadingZones = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading zones: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
  }

  // Add points when tapping map in drawing mode OR editing mode
  void _onMapTapped(LatLng location) {
    if (_isDrawing || _isEditingZone) {
      setState(() {
        _drawingPoints.add(location);
        // If editing, visually update the polygon on the map immediately
        if (_isEditingZone && _selectedZoneId != null) {
           _updateLocalPolygonWithDrawingPoints(_selectedZoneId!);
        }
      });
       print("Added point: ${location.latitude}, ${location.longitude}. Drawing points: ${_drawingPoints.length}");
    }
  }

  // Helper to update the polygon in the local set with current drawing points
  void _updateLocalPolygonWithDrawingPoints(String zoneId) {
       final currentPolygon = _restrictedZones.firstWhere((p) => p.polygonId.value == zoneId);
       _restrictedZones.removeWhere((p) => p.polygonId.value == zoneId);
       _restrictedZones.add(
           Polygon(
               polygonId: currentPolygon.polygonId,
               points: List.from(_drawingPoints), // Use the updated drawing points
               fillColor: currentPolygon.fillColor,
               strokeColor: currentPolygon.strokeColor,
               strokeWidth: currentPolygon.strokeWidth,
               consumeTapEvents: currentPolygon.consumeTapEvents,
               onTap: currentPolygon.onTap,
           )
       );
  }


  // Toggle drawing mode on/off
  void _toggleDrawingMode() {
    setState(() {
      _isDrawing = !_isDrawing;
      _drawingPoints.clear(); // Clear any partial drawing when toggling
      _isEditingZone = false; // Cancel editing mode if active
      _selectedZoneId = null;
    });
      print("Drawing mode: $_isDrawing");
  }

   // Start editing an existing zone
   void _startEditing(String zoneId) {
      print("Starting edit for zone: $zoneId");
      final polygonToEdit = _restrictedZones.firstWhere((p) => p.polygonId.value == zoneId);

      setState(() {
         _selectedZoneId = zoneId;
         _isEditingZone = true;
         _isDrawing = false; // Exit drawing mode
         _drawingPoints = List.from(polygonToEdit.points); // Load existing points into drawing points
      });
       print("Editing mode started. Loaded ${_drawingPoints.length} points.");

   }

  // Cancel editing mode
  void _cancelEditing() {
     print("Editing cancelled.");
     setState(() {
        _isEditingZone = false;
        _selectedZoneId = null;
        _drawingPoints.clear(); // Clear drawing points
     });
     _loadRestrictedZones(); // Reload original zones to discard local changes
  }


  // Clear points for the polygon currently being drawn (used in both drawing and editing)
  void _clearDrawingPoints() {
    setState(() {
      _drawingPoints.clear();
       // If editing, also update the local polygon display
       if(_isEditingZone && _selectedZoneId != null){
            _updateLocalPolygonWithDrawingPoints(_selectedZoneId!);
       }
    });
    print("Cleared current drawing points.");
  }

  // --- Save the currently drawn polygon to Firestore ---
  Future<void> _saveDrawing() async {
    if (_drawingPoints.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restricted zone requires at least 3 points')),
      );
      return;
    }

    // Convert points to Firestore compatible format (List of Maps is common)
    final pointsToSave = _drawingPoints.map((p) => {
      'latitude': p.latitude,
      'longitude': p.longitude,
    }).toList();

    print("Saving new restricted zone with ${pointsToSave.length} points...");

    try {
      // Add to Firestore (consider adding more fields like 'name', 'reason', 'createdBy', 'createdAt')
      DocumentReference docRef = await _firestore.collection('restricted_zones').add({
        'points': pointsToSave,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': FirebaseAuth.instance.currentUser?.uid, // Store who created it
        // Add 'name' or 'reason' fields if needed
      });

      print("Zone saved with ID: ${docRef.id}");

      // Add the new polygon visually to the map immediately
      final newPolygonId = PolygonId(docRef.id);
      final newPolygon = Polygon(
        polygonId: newPolygonId,
        points: List.from(_drawingPoints), // Use the points that were drawn
        fillColor: Colors.red.withOpacity(0.4),
        strokeColor: Colors.red.withOpacity(0.8),
        strokeWidth: 2,
        consumeTapEvents: true,
        onTap: () => _handleZoneTap(newPolygonId.value),
      );

      if (mounted) {
        setState(() {
          _restrictedZones.add(newPolygon);
          _drawingPoints.clear(); // Clear drawing points
          _isDrawing = false; // Exit drawing mode
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restricted zone saved!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      print("Error saving restricted zone: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving zone: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

   // --- Save the currently edited polygon to Firestore ---
   Future<void> _saveEditedZone() async {
      if (_selectedZoneId == null || _drawingPoints.length < 3) {
         ScaffoldMessenger.of(context).showSnackBar(
           const SnackBar(content: Text('Cannot save invalid zone.')),
         );
         return;
      }

       // Convert points to Firestore compatible format
      final pointsToSave = _drawingPoints.map((p) => {
         'latitude': p.latitude,
         'longitude': p.longitude,
      }).toList();

      print("Saving edited zone: $_selectedZoneId with ${pointsToSave.length} points...");

      try {
         // Update the document in Firestore
         await _firestore.collection('restricted_zones').doc(_selectedZoneId).update({
            'points': pointsToSave,
            'updatedAt': FieldValue.serverTimestamp(), // Add an update timestamp
            // Update other fields if necessary
         });

         print("Zone $_selectedZoneId updated in Firestore.");

         if (mounted) {
            // Update the polygon in the local set (already updated in _onMapTapped, but ensure consistency)
            _updateLocalPolygonWithDrawingPoints(_selectedZoneId!);

            setState(() {
               _isEditingZone = false; // Exit editing mode
               _selectedZoneId = null;
               _drawingPoints.clear(); // Clear drawing points
            });

            ScaffoldMessenger.of(context).showSnackBar(
               const SnackBar(content: Text('Restricted zone updated!'), backgroundColor: Colors.blue),
            );
         }

      } catch (e) {
         print("Error saving edited zone: $e");
         if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
               SnackBar(content: Text('Error updating zone: $e'), backgroundColor: Colors.red),
            );
         }
      }
   }


  // --- Handle tapping on an *existing* restricted zone ---
  void _handleZoneTap(String zoneId) {
    print("Tapped existing zone: $zoneId");
    // Do not allow tapping on zones while drawing or already editing another
    if (_isDrawing || _isEditingZone) {
        return;
    }

    setState(() {
      _selectedZoneId = zoneId;
    });

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Manage Restricted Zone'),
        content: const Text('Choose an action for this zone.'),
        actions: [
           TextButton(
             onPressed: () {
               Navigator.of(ctx).pop(); // Close dialog
               _startEditing(zoneId); // Start editing
             },
             child: const Text('Edit'),
           ),
           TextButton(
             style: TextButton.styleFrom(foregroundColor: Colors.red),
             onPressed: () {
               Navigator.of(ctx).pop(); // Close dialog
               _deleteZone(zoneId); // Call deletion function
             },
             child: const Text('Delete'),
           ),
           TextButton(
             onPressed: () => Navigator.of(ctx).pop(),
             child: const Text('Cancel'),
           ),
        ],
      ),
    );
  }

  // --- Delete a zone from Firestore and the map ---
  Future<void> _deleteZone(String zoneId) async {
    print("Attempting to delete zone: $zoneId");
    try {
      await _firestore.collection('restricted_zones').doc(zoneId).delete();
      print("Zone deleted from Firestore.");
      if (mounted) {
        setState(() {
          // Remove from the local set to update the map
          _restrictedZones.removeWhere((p) => p.polygonId.value == zoneId);
          // If the deleted zone was the one being edited, cancel editing
          if (_selectedZoneId == zoneId) {
             _cancelEditing(); // This also clears drawing points and resets state
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restricted zone deleted.'), backgroundColor: Colors.orange),
        );
      }
    } catch (e) {
      print("Error deleting zone: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error deleting zone: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }


  Future<void> _logout() async {
    print("Super Admin logout...");
    try {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const AuthScreen()), // Go back to Auth
          (Route<dynamic> route) => false,
        );
      }
    } catch (e) {
      print("Error signing out: $e");
      // Show Snackbar
       if(mounted){
           ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text('Error signing out: $e'), backgroundColor: Colors.red),
           );
       }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine which polygons/polylines/markers to show
    Set<Polygon> currentPolygons = Set.from(_restrictedZones);
    Set<Polyline> currentPolylines = {};
    Set<Marker> currentMarkers = {};

    if (_isDrawing || _isEditingZone) {
        // Show the polygon being drawn/edited (preview)
        if (_drawingPoints.length >= 3) {
            currentPolygons.add(Polygon(
                 polygonId: const PolygonId('drawing_preview'), // Temporary ID
                 points: _drawingPoints,
                 fillColor: (_isEditingZone ? Colors.blue : Colors.orange).withOpacity(0.3), // Different color for editing
                 strokeColor: (_isEditingZone ? Colors.blueAccent : Colors.orange),
                 strokeWidth: 2,
                 zIndex: 1, // Bring to front
            ));
        }
        // Show the line being drawn/edited
        if (_drawingPoints.length > 1) {
             currentPolylines.add(Polyline(
                  polylineId: const PolylineId('drawing_line'),
                  points: _drawingPoints,
                  color: (_isEditingZone ? Colors.blue : Colors.orange).withOpacity(0.8),
                  width: 3,
                  zIndex: 1, // Bring to front
             ));
        }
        // Show the points being added/edited
         currentMarkers = _drawingPoints.map((p) => Marker(
              markerId: MarkerId('draw_pt_${p.hashCode}'),
              position: p,
              icon: BitmapDescriptor.defaultMarkerWithHue(_isEditingZone ? BitmapDescriptor.hueBlue : BitmapDescriptor.hueOrange),
              anchor: const Offset(0.5, 0.5),
              zIndex: 2, // Bring to front
          )).toSet();

         // When editing, remove the original polygon from the set to avoid drawing it twice
         if(_isEditingZone && _selectedZoneId != null){
             currentPolygons.removeWhere((p) => p.polygonId.value == _selectedZoneId);
         }
    }


    return Scaffold(
      appBar: AppBar(
        title: const Text('Super Admin - Manage Zones'),
        actions: [
            // Toggle Drawing Mode Button
            IconButton(
              icon: Icon(_isDrawing ? Icons.cancel : Icons.edit_location_alt_outlined), // Draw/Cancel icon
              tooltip: _isDrawing ? 'Cancel Drawing' : 'Draw New Zone',
              onPressed: _isEditingZone ? null : _toggleDrawingMode, // Disable while editing
            ),
            // Logout Button
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Logout',
              onPressed: _logout,
            ),
        ],
      ),
      body: Stack( // Use Stack to overlay buttons/indicators
        children: [
          GoogleMap(
            onMapCreated: _onMapCreated,
            initialCameraPosition: CameraPosition(
              target: _initialCameraPosition,
              zoom: _initialZoomLevel,
            ),
            polygons: currentPolygons, // Use the determined set of polygons
            polylines: currentPolylines, // Use the determined set of polylines
            markers: currentMarkers, // Use the determined set of markers
            onTap: _onMapTapped, // Handle adding points on tap
            mapType: MapType.hybrid,
            zoomControlsEnabled: true,
          ),
          // Loading Indicator
          if (_isLoadingZones)
              const Center(child: CircularProgressIndicator()),

          // Buttons for drawing/editing mode
          if (_isDrawing || _isEditingZone)
              Positioned(
                  bottom: 16,
                  left: 16,
                  right: 16,
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                          // Clear Button
                          ElevatedButton.icon(
                              onPressed: _clearDrawingPoints,
                              icon: const Icon(Icons.clear),
                              label: const Text('Clear Points'),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
                          ),
                          // Save or Save Changes Button
                          ElevatedButton.icon(
                              // Enable save only when polygon is valid (>= 3 points)
                              onPressed: _drawingPoints.length >= 3
                                  ? (_isDrawing ? _saveDrawing : _saveEditedZone)
                                  : null,
                              icon: Icon(_isDrawing ? Icons.save : Icons.check),
                              label: Text(_isDrawing ? 'Save Zone' : 'Save Changes'),
                              style: ElevatedButton.styleFrom(backgroundColor: _isDrawing ? Colors.green : Colors.blue),
                          ),
                          // Cancel Editing Button (only in editing mode)
                           if (_isEditingZone)
                              ElevatedButton.icon(
                                 onPressed: _cancelEditing,
                                 icon: const Icon(Icons.cancel_outlined),
                                 label: const Text('Cancel'),
                                 style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                              ),
                      ],
                  ),
              )
        ],
      ),
    );
  }
}

// Note: Ensure the LatLngFromJson extension is accessible in this file.
// If it's in a different file, make sure that file is imported correctly.
// If it was only defined in the DashboardScreen and hidden, you might need to
// define it here or in a separate shared utilities file.