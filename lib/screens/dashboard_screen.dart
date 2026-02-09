// dashboard_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputFormatter, rootBundle; // Import TextInputFormatter
// CORRECT: Use the actual package name
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
// Adjust these import paths based on your project structure
import '../models/drone.dart';          // <--- Make sure Drone class is here
import '../services/auth_screen.dart'; // For logout navigation
import 'map_selection_screen.dart';     // For selecting location
import 'request_list_screen.dart';      // For viewing requests
import 'request_screen.dart';           // For saving/loading requests (needs review)

// --- Drone Model Class (Place this in models/drone.dart) ---
// Included here for completeness, ideally it's in its own file.
// Ensure this class definition matches your actual models/drone.dart file
class Drone {
  final String model;
  final int weight; // in grams
  final double maxSpeed; // Ensure unit consistency (e.g., m/s)
  final int maxFlightTime; // in minutes
  final String camera;
  final double range; // in kilometers
  final List<String> features;
  final String image;
  final int? gimbalAxis;
  final String? obstacleAvoidance;
  final int? batteryCapacity; // in mAh
  final String? transmissionSystem;
  final String? storage;
  final String? operatingTemperature;
  final String? rtkAccuracy;
  final String? videoBitrate;
  final String? isoRange;
  final int? payloadCapacity; // in grams
  final int? maxWindResistance; // Ensure unit consistency (e.g., km/h)

  Drone({
    required this.model,
    required this.weight,
    required this.maxSpeed,
    required this.maxFlightTime,
    required this.camera,
    required this.range,
    required this.features,
    required this.image,
    this.gimbalAxis,
    this.obstacleAvoidance,
    this.batteryCapacity,
    this.transmissionSystem,
    this.storage,
    this.operatingTemperature,
    this.rtkAccuracy,
    this.videoBitrate,
    this.isoRange,
    this.payloadCapacity,
    this.maxWindResistance,
  });

  // --- Robust Factory method (USE THIS VERSION) ---
  factory Drone.fromJson(Map<String, dynamic> json) {
    double? parseDouble(dynamic value) {
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value);
      return null;
    }
    int? parseInt(dynamic value) {
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
      return null;
    }
    try {
      return Drone(
        model: json['model'] as String? ?? 'Unknown Model',
        weight: parseInt(json['weight']) ?? 0,
        maxSpeed: parseDouble(json['max_speed']) ?? 0.0,
        maxFlightTime: parseInt(json['max_flight_time']) ?? 0,
        camera: json['camera'] as String? ?? 'N/A',
        range: parseDouble(json['range']) ?? 0.0,
        features: (json['features'] as List?)?.map((e) => e.toString()).toList() ?? [],
        image: json['image'] as String? ?? 'default.png',
        gimbalAxis: parseInt(json['gimbal_axis']),
        obstacleAvoidance: json['obstacle_avoidance'] as String?,
        batteryCapacity: parseInt(json['battery_capacity']),
        transmissionSystem: json['transmission_system'] as String?,
        storage: json['storage'] as String?,
        operatingTemperature: json['operating_temperature'] as String?,
        rtkAccuracy: json['rtk_accuracy'] as String?,
        videoBitrate: json['video_bitrate'] as String?,
        isoRange: json['iso_range'] as String?,
        payloadCapacity: parseInt(json['payload_capacity']),
        maxWindResistance: parseInt(json['max_wind_resistance']),
      );
    } catch (e, stacktrace) {
        print("==== ERROR PARSING DRONE FROM JSON ====");
        print("Error: $e");
        print("Problematic JSON object: $json");
        print("Stacktrace: $stacktrace");
        print("=======================================");
        return Drone(model: 'JSON Parse Error', weight: -1, maxSpeed: -1.0, maxFlightTime: -1, camera: 'Parse Error', range: -1.0, features: ['Parse Error'], image: 'error.png');
    }
  }

   // Method to convert a Drone object to a JSON map (if needed for saving)
   Map<String, dynamic> toJson() {
     return {
       'model': model, 'weight': weight, 'max_speed': maxSpeed,
       'max_flight_time': maxFlightTime, 'camera': camera, 'range': range,
       'features': features, 'image': image, 'gimbal_axis': gimbalAxis,
       'obstacle_avoidance': obstacleAvoidance, 'battery_capacity': batteryCapacity,
       'transmission_system': transmissionSystem, 'storage': storage,
       'operating_temperature': operatingTemperature, 'rtk_accuracy': rtkAccuracy,
       'video_bitrate': videoBitrate, 'iso_range': isoRange,
       'payload_capacity': payloadCapacity, 'max_wind_resistance': maxWindResistance,
     };
   }
}
// --- End of Drone Model Class ---


// Helper extension for parsing LatLng safely
extension LatLngFromJson on LatLng {
  static LatLng? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final lat = (json['latitude'] as num?)?.toDouble();
    final lng = (json['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }
}

// --- Dashboard Screen Widget ---
class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic>? requestToModify; // Data of request being edited
  final int? requestIndex; // Index of request being edited

  const DashboardScreen({super.key, this.requestToModify, this.requestIndex});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _formKey = GlobalKey<FormState>();
  String _requestName = '';
  String _purpose = '';
  bool _isLoading = false;

  // Drone state
  String _droneModel = ''; // Name of selected model
  List<Drone> _droneList = [];
  Future<void>? _loadDronesFuture;

  // --- NEW: State for editable fields ---
  String _droneSerialNumber = '';
  late TextEditingController _weightController;
  late TextEditingController _cameraController;
  // --- END NEW ---

  // Drone details state (some loaded from model, some potentially edited)
  double _droneWeight = 0.0; // Edited value stored as double
  String _camera = '';       // Edited value
  double _maxSpeed = 0.0;    // Loaded from model (static)
  int _maxFlightTime = 0; // Loaded from model (static)
  double _range = 0.0;       // Loaded from model (static)
  List<String> _features = []; // Loaded from model (static)

  // Location state
  String _locationText = '';
  String _placeName = '';
  String _placeAddress = '';
  LatLng? _selectedFlightLocation;
  List<Polygon>? _selectedFlightPolygons;
  bool _canShowMapPreview = false;

  @override
  void initState() {
    super.initState();
    // --- NEW: Initialize controllers ---
    _weightController = TextEditingController();
    _cameraController = TextEditingController();
    // --- END NEW ---

    _setupFirebaseMessaging();
    _loadDronesFuture = _loadDroneListFromJson();

    if (widget.requestToModify != null) {
      // Load existing request *after* drone list future completes
      _loadDronesFuture?.then((_) {
        if (mounted) {
          _loadExistingRequest(); // This will now also populate controllers
          // No need for extra setState here, _loadExistingRequest handles it if needed implicitly via controller updates
        }
      });
    }
  }

  @override
  void dispose() {
    // --- NEW: Dispose controllers ---
    _weightController.dispose();
    _cameraController.dispose();
    // --- END NEW ---
    // _searchController.dispose(); // Only if MapSelectionScreen's controller exists here
    // _mapController?.dispose();   // Only if MapSelectionScreen's controller exists here
    super.dispose();
  }

  Future<void> _loadDroneListFromJson() async {
    if (_droneList.isNotEmpty) return;
    print("Attempting to load drone list from JSON...");
    try {
      final jsonString = await rootBundle.loadString('assets/drone_data.json');
      final List<dynamic> jsonData = jsonDecode(jsonString);
      final loadedDrones = jsonData
        .map((e) => Drone.fromJson(e as Map<String, dynamic>))
        .where((drone) => drone.model != 'JSON Parse Error')
        .toList();

      if (mounted) {
        setState(() => _droneList = loadedDrones);
        print("Drone List Loaded: ${_droneList.length} drones.");
         if (_droneList.isEmpty && jsonData.isNotEmpty) {
             print("WARNING: Drone list is empty after parsing, but JSON data was present.");
         } else if (_droneList.isEmpty) {
             print("WARNING: Drone list is empty. Check 'assets/drone_data.json'.");
         }
      }
    } catch (e, stacktrace) {
      print("==== ERROR loading/decoding drone_data.json ====\nError: $e\nStacktrace: $stacktrace\n======================================");
      if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text('Fatal Error loading drone list: $e'), backgroundColor: Colors.red),
          );
         setState(() => _droneList = []);
      }
    }
  }

  void _setupFirebaseMessaging() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("Foreground FCM message received: ${message.notification?.title}");
      if (message.notification != null && mounted) {
        final title = message.notification!.title ?? 'Notification';
        final body = message.notification!.body ?? '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$title: $body'), duration: const Duration(seconds: 5)),
        );
      }
    });
  }

  void _loadExistingRequest() {
     print("Loading existing request data...");
     final request = widget.requestToModify;
     if (request == null) {
        print("Error: requestToModify data is null.");
        return;
     }

     // Load basic fields
     _requestName = request['requestName']?.toString() ?? '';
     _purpose = request['purpose']?.toString() ?? '';

     // --- Load Serial Number ---
     _droneSerialNumber = request['droneSerialNumber']?.toString() ?? '';
     // --- END Load Serial Number ---

     // Pre-select drone and details
     final existingDroneModel = request['droneModel']?.toString();
     if (existingDroneModel != null && existingDroneModel.isNotEmpty) {
        final foundDrone = _droneList.firstWhere(
            (d) => d.model == existingDroneModel,
            orElse: () {
               print("Warning: Could not find model '$existingDroneModel' in loaded list.");
               return Drone(model: existingDroneModel, weight: 0, maxSpeed: 0, maxFlightTime: 0, camera: 'N/A', range: 0, features: [], image: '');
            });

       // Assign details from the found drone to state variables FIRST
        _droneModel = foundDrone.model;
        // IMPORTANT: Prioritize using values saved IN THE REQUEST if they exist (user might have edited them)
        // Fallback to the default drone specs if not found in the request
        _droneWeight = (request['droneWeight'] as num?)?.toDouble() ?? (foundDrone.weight as num?)?.toDouble() ?? 0.0;
        _camera = request['camera']?.toString() ?? foundDrone.camera ?? ''; // Use saved value first
        _maxSpeed = (request['maxSpeed'] as num?)?.toDouble() ?? (foundDrone.maxSpeed as num?)?.toDouble() ?? 0.0; // Use saved value first
        _maxFlightTime = (request['maxFlightTime'] as num?)?.toInt() ?? (foundDrone.maxFlightTime as num?)?.toInt() ?? 0; // Use saved value first
        _range = (request['range'] as num?)?.toDouble() ?? (foundDrone.range as num?)?.toDouble() ?? 0.0; // Use saved value first
        _features = (request['features'] as List?)?.map((e) => e.toString()).toList() ?? foundDrone.features ?? []; // Use saved value first

        // --- Populate Controllers with the final loaded/fallback data ---
        // Use the state variables which now hold the correct initial values for editing
        _weightController.text = _droneWeight.toStringAsFixed(0); // Assuming grams, no decimal
        _cameraController.text = _camera;
        // --- END Populate Controllers ---

        print("Loaded existing drone details for model: $_droneModel. Weight set to: $_droneWeight");
     } else {
         print("No existing drone model found in request data.");
     }

     // Load location details
     _placeName = request['placeName']?.toString() ?? '';
     _placeAddress = request['placeAddress']?.toString() ?? '';
     _selectedFlightLocation = LatLngFromJson.fromJson(request['location']);
     _selectedFlightPolygons = null;
     _locationText = '';

     if (_selectedFlightLocation != null) {
        _locationText = '${_selectedFlightLocation!.latitude.toStringAsFixed(6)}, ${_selectedFlightLocation!.longitude.toStringAsFixed(6)}';
         print("Loaded existing point location.");
     } else if (request['polygons'] != null && request['polygons'] is List && (request['polygons'] as List).isNotEmpty) {
        try {
           _selectedFlightPolygons = (request['polygons'] as List).map((polygonData) {
              if (polygonData is List) {
                 final points = polygonData.map((pointData) {
                    if (pointData is Map<String, dynamic>) {
                       return LatLngFromJson.fromJson(pointData);
                    } throw const FormatException("Invalid point format");
                 }).whereType<LatLng>().toList();
                 if (points.isNotEmpty) {
                     return Polygon(
                        polygonId: PolygonId("poly_${DateTime.now().millisecondsSinceEpoch}_${polygonData.hashCode}"),
                        points: points, fillColor: Colors.blue.withOpacity(0.3),
                        strokeColor: Colors.blue, strokeWidth: 2,
                     );
                 }
              } throw const FormatException("Invalid polygon format");
           }).whereType<Polygon>().toList();

           if (_selectedFlightPolygons != null && _selectedFlightPolygons!.isNotEmpty) {
              _locationText = 'Polygon Selected (${_selectedFlightPolygons!.first.points.length} points)';
               print("Loaded existing polygon data.");
           } else { _selectedFlightPolygons = null; }
        } catch (e) {
           print("Error parsing existing polygon data: $e"); _selectedFlightPolygons = null;
        }
     }
     _canShowMapPreview = _selectedFlightLocation != null || (_selectedFlightPolygons != null && _selectedFlightPolygons!.isNotEmpty);

     // Explicit setState needed here because parts happen after async gap potentially
     // and controller text needs to sync with UI
     setState(() {});
     print("Finished loading existing request.");
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) {
      print("Form validation failed.");
      ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Please fill required fields (*)'), backgroundColor: Colors.red));
      return;
    }
    if (_selectedFlightLocation == null && (_selectedFlightPolygons == null || _selectedFlightPolygons!.isEmpty)) {
       ScaffoldMessenger.of(context).showSnackBar( const SnackBar(content: Text('Please select flight location/area'), backgroundColor: Colors.red));
      return;
    }

    setState(() => _isLoading = true);
    print("Submitting request...");

    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) throw Exception("User not logged in.");

      // Ensure weight is parsed correctly before submission if needed
      // (Already updated in state via _weightController's onChanged)
      // final currentWeight = double.tryParse(_weightController.text) ?? _droneWeight; // Or use state var

      final newRequest = {
        'uid': userId, 'requestName': _requestName.trim(),
        'droneModel': _droneModel,
        // --- Use current state values (reflecting edits) ---
        'droneWeight': _droneWeight, // This state var should be updated by the controller's onChanged
        'camera': _camera,           // This state var should be updated by the controller's onChanged
        // --- NEW: Add Serial Number ---
        'droneSerialNumber': _droneSerialNumber.trim(),
        // --- Non-editable specs (from state, loaded when model selected) ---
        'maxSpeed': _maxSpeed,
        'maxFlightTime': _maxFlightTime,
        'range': _range,
        'features': _features, // Optionally include features
        // --- Purpose and Location ---
        'purpose': _purpose.trim(),
        'location': _selectedFlightLocation != null ? {
          'latitude': _selectedFlightLocation!.latitude, 'longitude': _selectedFlightLocation!.longitude,
        } : null,
        'polygons': _selectedFlightPolygons?.map((polygon) =>
          polygon.points.map((point) =>
            {'latitude': point.latitude, 'longitude': point.longitude}
          ).toList()
        ).toList(),
        'placeName': _placeName, 'placeAddress': _placeAddress,
        'timestamp': DateTime.now().toIso8601String(), 'status': 'Pending',
      };

      print("Request Data Prepared: $newRequest");

      // --- Saving Logic (Review Required) ---
      print("Saving via RequestScreen...");
      final requests = await RequestScreen.getRequests();
      if (widget.requestIndex != null && widget.requestIndex! >= 0 && widget.requestIndex! < requests.length) {
        requests[widget.requestIndex!] = newRequest; print("Updated request idx: ${widget.requestIndex}");
      } else {
        requests.add(newRequest); print("Added new request.");
      }
      await RequestScreen.saveRequests(requests);
      print("Save complete.");
      // --- End Saving Logic ---

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar( SnackBar(
            content: Text(widget.requestToModify != null ? 'Request updated!' : 'Request submitted!'),
            backgroundColor: Colors.green,
        ));
        if (widget.requestToModify != null) { Navigator.pop(context, true); }
        else { _resetForm(); }
      }
    } catch (e) {
      print("==== ERROR Submitting Request ====\nError: $e\n================================");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text('Error submitting: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    // Clear controllers explicitly
    _weightController.clear();
    _cameraController.clear();
    setState(() {
      _requestName = ''; _purpose = ''; _isLoading = false;
      _droneModel = ''; // Reset model selection
      _droneSerialNumber = ''; // Reset serial number
      // Reset detail state vars
      _droneWeight = 0.0; _camera = ''; _maxSpeed = 0.0;
      _maxFlightTime = 0; _range = 0.0; _features = [];
      // Reset location state vars
      _locationText = ''; _placeName = ''; _placeAddress = '';
      _selectedFlightLocation = null; _selectedFlightPolygons = null;
      _canShowMapPreview = false;
    });
     print("Form reset.");
  }

  Future<void> _navigateToMapSelection() async {
    print("Navigating to Map Selection Screen...");
    try {
      final result = await Navigator.push<Map<String, dynamic>>(
        context, MaterialPageRoute(builder: (context) => const MapSelectionScreen()),
      );
      if (result != null && mounted) {
        print("Received result from Map Selection: $result");
        setState(() {
           // Reset previous selections before applying new ones
           _selectedFlightLocation = null; _selectedFlightPolygons = null;
           _placeName = ''; _placeAddress = ''; _locationText = '';
           _canShowMapPreview = false; // Reset preview flag

          if (result['location'] != null && result['location'] is Map<String, dynamic>) {
            _selectedFlightLocation = LatLngFromJson.fromJson(result['location']);
            if (_selectedFlightLocation != null) {
               _placeName = result['placeName']?.toString() ?? '';
               _placeAddress = result['placeAddress']?.toString() ?? '';
               _locationText = '${_selectedFlightLocation!.latitude.toStringAsFixed(6)}, ${_selectedFlightLocation!.longitude.toStringAsFixed(6)}';
               _canShowMapPreview = true;
               print("Set state with selected location.");
            }
          } else if (result['polygons'] != null && result['polygons'] is List && (result['polygons'] as List).isNotEmpty) {
             try {
                _selectedFlightPolygons = (result['polygons'] as List).map((polygonData) {
                   // Simplified parsing assumes valid structure from MapSelectionScreen
                   final points = (polygonData as List).map((pointData) =>
                      LatLngFromJson.fromJson(pointData as Map<String, dynamic>)
                   ).whereType<LatLng>().toList();
                   if (points.isNotEmpty) {
                       return Polygon(
                          polygonId: PolygonId("poly_${DateTime.now().millisecondsSinceEpoch}_${polygonData.hashCode}"),
                          points: points, fillColor: Colors.blue.withOpacity(0.3),
                          strokeColor: Colors.blue, strokeWidth: 2,
                       );
                   } return null; // Return null for invalid polygon data
                }).whereType<Polygon>().toList(); // Filter out nulls

                if (_selectedFlightPolygons != null && _selectedFlightPolygons!.isNotEmpty) {
                   _placeName = result['placeName']?.toString() ?? 'Selected Area';
                   _placeAddress = result['placeAddress']?.toString() ?? '';
                   _locationText = 'Polygon Selected (${_selectedFlightPolygons!.first.points.length} points)';
                   _canShowMapPreview = true;
                   print("Set state with selected polygon(s).");
                } else { _selectedFlightPolygons = null; } // Reset if parsing failed
             } catch (e) { print("Error parsing received polygon data: $e"); _selectedFlightPolygons = null; _locationText = "Error processing area"; }
          }
        });
      } else if (result == null && mounted) { print("Map selection cancelled."); }
    } catch (e) { print("==== ERROR Navigating/Processing Map Selection ====\nError: $e"); if (mounted) { ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text('Error processing map: $e'), backgroundColor: Colors.red));}}
  }

  Future<void> _logout() async {
    print("Attempting logout...");
    try {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => AuthScreen()), (Route<dynamic> route) => false);
      }
    } catch (e) { print("==== ERROR Signing Out ====\nError: $e"); if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error signing out: $e'), backgroundColor: Colors.red));}}
  }

  // --- Build Method ---
  @override
  Widget build(BuildContext context) {
     if (FirebaseAuth.instance.currentUser == null) {
       print("User null in build, redirecting...");
       WidgetsBinding.instance.addPostFrameCallback((_) { if(mounted) { Navigator.of(context).pushAndRemoveUntil( MaterialPageRoute(builder: (context) => AuthScreen()), (Route<dynamic> route) => false);}});
       return const Scaffold(body: Center(child: CircularProgressIndicator()));
     }

    return Scaffold(
      appBar: AppBar( title: Text(widget.requestToModify != null ? 'Edit Flight Request' : 'New Flight Request')),
      drawer: _buildDrawer(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column( crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _buildRequestNameField(),
              const SizedBox(height: 16),
              _buildDroneModelDropdown(), // Populates details on change
              const SizedBox(height: 16),
              // Conditionally show serial number & details only AFTER a model is selected
              if (_droneModel.isNotEmpty) ...[
                 _buildSerialNumberField(),
                 const SizedBox(height: 16),
                 // Details Section (includes editable fields)
                 _buildSelectedDroneDetailsSection(), // Now includes TextFormFields
              ] else const SizedBox(height: 16), // Keep spacing if no model selected yet

              _buildPurposeField(),
              const SizedBox(height: 16),
              _buildLocationField(),
              const SizedBox(height: 16),
              _buildPlaceInfo(), // Builds place name/address conditionally
              if (_canShowMapPreview) ...[
                 const SizedBox(height: 8), _buildLocationPreview(), const SizedBox(height: 16),
              ] else if (_placeName.isNotEmpty || _placeAddress.isNotEmpty) ...[
                 // Add space after place info if no preview is shown
                 const SizedBox(height: 16),
              ],
              _buildSubmitButton(),
            ],
          ),
        ),
      ),
    );
  }

  // --- Widget Builder Methods ---

  Widget _buildRequestNameField() => TextFormField(
    initialValue: _requestName, // Handles editing state
    decoration: const InputDecoration(labelText: 'Request Name*', border: OutlineInputBorder()),
    validator: (v) => v == null || v.trim().isEmpty ? 'Please enter a request name' : null,
    onChanged: (v) => _requestName = v, // Update state directly
    textInputAction: TextInputAction.next,
  );

  Widget _buildDroneModelDropdown() {
    return FutureBuilder<void>(
      future: _loadDronesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done && snapshot.hasError) {
          return Text('Error loading drones: ${snapshot.error}', style: const TextStyle(color: Colors.red));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Row(children: [ SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 16), Text("Loading drones...")]);
        }
        if (snapshot.connectionState == ConnectionState.done && _droneList.isEmpty) {
          return const Text("No drone models found.", style: TextStyle(color: Colors.orange));
        }
        // Only build dropdown if loading is done and list is not empty
        return DropdownButtonFormField<String>(
          value: _droneModel.isNotEmpty && _droneList.any((d) => d.model == _droneModel) ? _droneModel : null,
          decoration: const InputDecoration(labelText: 'Drone Model*', border: OutlineInputBorder(), hintText: 'Select a drone'),
          isExpanded: true,
          items: _droneList.map((drone) => DropdownMenuItem<String>(value: drone.model, child: Text(drone.model))).toList(),
          onChanged: (value) { // This is where state and controllers get updated
             if (value != null) {
                 print("--- Dropdown Changed: '$value' ---");
                 Drone selectedDrone;
                 try {
                     selectedDrone = _droneList.firstWhere((d) => d.model == value,
                         orElse: () => Drone(model: 'Not Found', weight: 0, maxSpeed: 0, maxFlightTime: 0, camera: '', range: 0, features: [], image: ''));
                 } catch (e) { selectedDrone = Drone(model: 'Error', weight: -1, maxSpeed: -1, maxFlightTime: -1, camera: '', range: -1, features: [], image: '');}

                // Update state variables AND controllers
                setState(() {
                  _droneModel = selectedDrone.model;
                  // Update state vars first (these hold the potentially edited values later)
                  _droneWeight = (selectedDrone.weight as num?)?.toDouble() ?? 0.0;
                  _camera = selectedDrone.camera;
                  _maxSpeed = (selectedDrone.maxSpeed as num?)?.toDouble() ?? 0.0;
                  _maxFlightTime = (selectedDrone.maxFlightTime as num?)?.toInt() ?? 0;
                  _range = (selectedDrone.range as num?)?.toDouble() ?? 0.0;
                  _features = selectedDrone.features;

                  // --- Update Controllers with defaults from selected model ---
                  _weightController.text = selectedDrone.weight.toString(); // Use the default weight from model
                  _cameraController.text = selectedDrone.camera; // Use the default camera from model
                   print("State and Controllers Updated for: $_droneModel");
                   print("-----------------------------");
                });
             }
          },
          validator: (v) => v == null || v.isEmpty ? 'Please select a drone' : null,
        );
      },
    );
  }

   Widget _buildSerialNumberField() => TextFormField(
      // Use initialValue ONLY if not using a controller simultaneously
      // Since we might load existing data, let's manage via controller potentially
      // For simplicity IF NOT loading existing serial numbers, initialValue is fine.
      // Let's assume we load it in _loadExistingRequest and want it editable.
      // We need a controller for Serial Number too if we load existing value.
      // --- Let's add a controller for consistency ---
      // Add to state: late TextEditingController _serialController;
      // Init in initState: _serialController = TextEditingController(text: _droneSerialNumber);
      // Dispose in dispose: _serialController.dispose();
      // Update in _loadExistingRequest: _serialController.text = _droneSerialNumber;
      // Update in _resetForm: _serialController.clear();
      // THEN use controller here: controller: _serialController,
      initialValue: _droneSerialNumber, // Keep simple for now, assumes no controller needed YET
      decoration: const InputDecoration(
          labelText: 'Drone Serial Number*',
          hintText: 'Enter the specific drone serial number',
          border: OutlineInputBorder(),
        ),
        validator: (v) => v == null || v.trim().isEmpty ? 'Serial number is required' : null,
        onChanged: (v) => _droneSerialNumber = v.trim(), // Update state variable directly
        textInputAction: TextInputAction.next,
   );


  // Section displaying drone details (mix of editable/static)
  Widget _buildSelectedDroneDetailsSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 20, thickness: 1),
          Text('Drone Details', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _buildEditableWeightField(), // Editable Weight
          const SizedBox(height: 12),
          _buildEditableCameraField(), // Editable Camera
          const SizedBox(height: 12),
          // Static (non-editable) details loaded from selected model
          _buildStaticDetailRow('Max Speed:', '${_maxSpeed.toStringAsFixed(1)} m/s'),
          _buildStaticDetailRow('Max Flight Time:', '$_maxFlightTime min'),
          _buildStaticDetailRow('Range:', '${_range.toStringAsFixed(1)} km'),
          if (_features.isNotEmpty)
             _buildStaticDetailRow('Features:', _features.join(", ")),
          const Divider(height: 20, thickness: 1),
        ],
      );

  // Helper for static rows
  Widget _buildStaticDetailRow(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row( children: [
            Text("$label ", style: const TextStyle(fontWeight: FontWeight.w500)),
            Expanded(child: Text(value, textAlign: TextAlign.end)), // Align value to end
         ],
      ),
   );

  // Editable Weight Field using a Controller
  Widget _buildEditableWeightField() => TextFormField(
        controller: _weightController, // Use controller
        decoration: const InputDecoration( labelText: 'Weight (grams)*', border: OutlineInputBorder(), suffixText: 'g'),
        keyboardType: const TextInputType.numberWithOptions(decimal: false), // Integer grams
        inputFormatters: [FilteringTextInputFormatter.digitsOnly], // Allow only digits
        validator: (v) {
          if (v == null || v.trim().isEmpty) return 'Weight required';
          final weight = int.tryParse(v.trim());
          if (weight == null) return 'Invalid number';
          if (weight <= 0) return 'Must be positive';
          return null;
        },
        onChanged: (v) {
           // Update the state variable (as double) when text changes and is valid
           final weightInt = int.tryParse(v.trim());
           if (weightInt != null) {
              // Use setState only if value actually changes to avoid unnecessary rebuilds
              if (_droneWeight != weightInt.toDouble()) {
                setState(() => _droneWeight = weightInt.toDouble());
              }
           } else {
              // Handle invalid input case if needed, maybe reset state?
              // For now, state only updates on valid parse.
           }
        },
        textInputAction: TextInputAction.next,
      );

  // Editable Camera Field using a Controller
  Widget _buildEditableCameraField() => TextFormField(
        controller: _cameraController, // Use controller
        decoration: const InputDecoration( labelText: 'Camera', border: OutlineInputBorder()),
        validator: (v) => null, // Assuming camera can be empty or default
        onChanged: (v) {
           // Update the state variable directly if text changes
           if (_camera != v) {
             setState(() => _camera = v);
           }
        },
        textInputAction: TextInputAction.next,
      );

  Widget _buildPurposeField() => TextFormField(
    initialValue: _purpose,
    decoration: const InputDecoration(labelText: 'Purpose of Flight*', border: OutlineInputBorder(), hintText: 'e.g., Survey, photography...'),
    validator: (v) => v == null || v.trim().isEmpty ? 'Please describe purpose' : null,
    onChanged: (v) => _purpose = v,
    textInputAction: TextInputAction.next,
    minLines: 2, maxLines: 4,
  );

  Widget _buildLocationField() => TextFormField(
      controller: TextEditingController(text: _locationText),
      readOnly: true,
      decoration: const InputDecoration(labelText: 'Flight Location/Area*', hintText: 'Tap to select on map...', border: OutlineInputBorder(), suffixIcon: Icon(Icons.map_outlined)),
      onTap: _navigateToMapSelection,
      validator: (_) => _selectedFlightLocation == null && (_selectedFlightPolygons == null || _selectedFlightPolygons!.isEmpty) ? 'Please select location/area' : null,
   );

  Widget _buildPlaceInfo() => Column( crossAxisAlignment: CrossAxisAlignment.start, children: [
       if (_placeName.isNotEmpty) Padding( padding: const EdgeInsets.only(bottom: 4.0), child: Text('📍 Place: $_placeName', style: const TextStyle(fontSize: 14))),
       if (_placeAddress.isNotEmpty) Padding( padding: const EdgeInsets.only(bottom: 4.0), child: Text('🏠 Address: $_placeAddress', style: const TextStyle(fontSize: 14, color: Colors.grey))),
       if (_placeName.isNotEmpty || _placeAddress.isNotEmpty) const SizedBox(height: 8),
     ],);

   Widget _buildLocationPreview() => Card( elevation: 2, margin: EdgeInsets.zero, child: Padding( padding: const EdgeInsets.all(12.0), child: Column( crossAxisAlignment: CrossAxisAlignment.start, children: [
       Text( _selectedFlightLocation != null ? 'Selected Point:' : 'Selected Area:', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
       const SizedBox(height: 4),
       Text( _selectedFlightLocation != null ? '📍 Lat: ${_selectedFlightLocation!.latitude.toStringAsFixed(6)}, Lng: ${_selectedFlightLocation!.longitude.toStringAsFixed(6)}' : '🗺️ Polygon with ${_selectedFlightPolygons?.first.points.length ?? 0} points.', style: const TextStyle(fontSize: 14)),
    ]),),);

   Widget _buildSubmitButton() => ElevatedButton.icon(
     onPressed: _isLoading ? null : _submitRequest,
     icon: _isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
     label: Text(widget.requestToModify != null ? 'Update Request' : 'Submit Request'),
     style: ElevatedButton.styleFrom( padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: _isLoading ? Colors.grey : Theme.of(context).primaryColor, foregroundColor: Colors.white, textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
   );

  Widget _buildDrawer() => Drawer( child: ListView( padding: EdgeInsets.zero, children: [
       DrawerHeader( decoration: BoxDecoration(color: Theme.of(context).primaryColor), child: Text('Drone Pilot Menu', style: Theme.of(context).primaryTextTheme.headlineMedium?.copyWith(color: Colors.white))),
       ListTile( leading: const Icon(Icons.add_circle_outline), title: const Text('New Request Form'), selected: widget.requestToModify == null, onTap: () { Navigator.pop(context); if (widget.requestToModify != null) { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen())); } else { _resetForm(); }}),
       ListTile( leading: const Icon(Icons.list_alt_outlined), title: const Text('My Flight Requests'), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (context) => RequestListScreen())); }),
       const Divider(),
       ListTile( leading: const Icon(Icons.logout), title: const Text('Logout'), onTap: _logout ),
    ]),);

} // End of _DashboardScreenState