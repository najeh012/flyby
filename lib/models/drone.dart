class Drone {
  final String model;
  final int weight; // in grams
  final double maxSpeed; // in m/s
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
  final int? maxWindResistance; // in km/h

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

  // Factory method to create a Drone object from a JSON map
  factory Drone.fromJson(Map<String, dynamic> json) {
  // Helper function for safe number parsing to double
  double? _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  // Helper function for safe number parsing to int
  int? _parseInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  try { // Add try-catch for better debugging during development
    return Drone(
      // Use 'as String?' for safety and provide default values for required fields
      model: json['model'] as String? ?? 'Unknown Model',
      weight: _parseInt(json['weight']) ?? 0, // Use helper and default
      maxSpeed: _parseDouble(json['max_speed']) ?? 0.0, // Use helper and default
      maxFlightTime: _parseInt(json['max_flight_time']) ?? 0, // Use helper and default
      camera: json['camera'] as String? ?? 'N/A',
      range: _parseDouble(json['range']) ?? 0.0, // Use helper and default

      // Ensure 'features' is a list and handle potential non-string elements gracefully
      features: (json['features'] as List?)?.map((e) => e.toString()).toList() ?? [],

      image: json['image'] as String? ?? 'default.png', // Provide default image name

      // For nullable fields, just parse safely
      gimbalAxis: _parseInt(json['gimbal_axis']),
      obstacleAvoidance: json['obstacle_avoidance'] as String?,
      batteryCapacity: _parseInt(json['battery_capacity']),
      transmissionSystem: json['transmission_system'] as String?,
      storage: json['storage'] as String?,
      operatingTemperature: json['operating_temperature'] as String?,
      rtkAccuracy: json['rtk_accuracy'] as String?,
      videoBitrate: json['video_bitrate'] as String?,
      isoRange: json['iso_range'] as String?,
      payloadCapacity: _parseInt(json['payload_capacity']),
      maxWindResistance: _parseInt(json['max_wind_resistance']),
    );
  } catch (e, stacktrace) {
      print("Error parsing Drone from JSON: $e");
      print("Problematic JSON object: $json");
      print("Stacktrace: $stacktrace");
      // Return a default/error drone or rethrow if you prefer crashing
      return Drone(model: 'JSON Parse Error', weight: 0, maxSpeed: 0, maxFlightTime: 0, camera: '', range: 0, features: [], image: '');
  }
}}