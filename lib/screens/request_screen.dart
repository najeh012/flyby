import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'request_list_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'map_selection_screen.dart'; // Import MapSelectionScreen

// Extension to add toJson to LatLng
extension LatLngToJson on LatLng {
  Map<String, dynamic> toJson() {
    return {'latitude': latitude, 'longitude': longitude};
  }
}

class RequestScreen extends StatefulWidget {
  final List<Polygon>? polygons;
  final LatLng? location;

  RequestScreen({this.polygons, this.location});

  static Future<List<Map<String, dynamic>>> getRequests() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final requestsJson = prefs.getStringList('requests') ?? [];
      print("Retrieved Requests (JSON): $requestsJson"); // Debugging
      final requests =
          requestsJson.map((json) => jsonDecode(json) as Map<String, dynamic>).toList();
      print("Decoded Requests: $requests"); // Debugging
      return requests;
    } catch (e) {print('Error getting requests: $e');
      return [];
    }
  }

  static Future<void> saveRequests(List<Map<String, dynamic>> requests) async {
    try {
      print("Saving requests: $requests"); // Debugging
      final prefs = await SharedPreferences.getInstance();
      final requestsJson = requests.map((request) => jsonEncode(request)).toList();
      await prefs.setStringList('requests', requestsJson);
      print("Requests saved successfully"); // Debugging
    } catch (e) {
      print('Error saving requests: $e');
    }
  }

  @override
  _RequestScreenState createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  final _formKey = GlobalKey<FormState>();
  String _requestDetails = '';
  bool _isLoading = false;
  LatLng? _selectedLocation;
  List<Polygon>? _selectedPolygons;
  String? _placeName;
  String? _placeAddress;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Details'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => RequestListScreen()),
              );
            },
            child: const Text("My requests"),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              ListTile(
                title: Text('Select Location/Flight Zone'),
                subtitle: _placeName != null
                    ? Text('Location: $_placeName\nAddress: $_placeAddress')
                    : (_selectedPolygons != null && _selectedPolygons!.isNotEmpty
                        ? Text('Flight Zone Selected')
                        : const Text('Tap to select')),
                onTap: () async {
                  print("Navigating to MapSelectionScreen..."); // DEBUG
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => MapSelectionScreen()),
                  );
                  print("Returned from MapSelectionScreen. Result: $result"); // DEBUG

                  if (result != null) {
                    setState(() {
                      Map<String, dynamic>? locationData = result['location'];
                      if (locationData != null &&
                          locationData.containsKey('latitude') &&
                          locationData.containsKey('longitude')) {
                        try {
                          _selectedLocation = LatLng(
                              locationData['latitude'] as double,
                              locationData['longitude'] as double);
                          print("Selected Location: $_selectedLocation"); // DEBUG
                        } catch (e) {
                          print("Error creating LatLng from location data: $e"); // DEBUG
                          _selectedLocation = null;
                        }
                      } else {
                        _selectedLocation = null;
                      }

                      List<dynamic>? polygonsList = result['polygons'];
                      if (polygonsList != null) {
                        try {
                          _selectedPolygons = polygonsList.map((polygonList) {
                            if (polygonList is List) {
                              final points = polygonList.map((point) {
                                if (point is Map &&
                                    point.containsKey('latitude') &&
                                    point.containsKey('longitude')) {
                                  return LatLng(
                                      point['latitude'] as double,
                                      point['longitude'] as double);
                                } else {
                                  print("Invalid point format: $point"); // DEBUG
                                  return const LatLng(0.0, 0.0); // Or handle error differently
                                }
                              }).toList();
                              return Polygon(
                                polygonId: PolygonId('selectedZone'),
                                points: points,
                                fillColor: Colors.blue.withOpacity(0.3),
                                strokeColor: Colors.blue,
                                strokeWidth: 2,
                              );
                            } else {
                              print("Invalid polygon list format: $polygonList"); // DEBUG
                              return const Polygon(polygonId: PolygonId('error')); // Or handle error
                            }
                          }).toList();
                          print("Selected Polygons: $_selectedPolygons"); // DEBUG
                        } catch (e) {
                          print("Error processing polygons: $e"); // DEBUG
                          _selectedPolygons = null;
                        }
                      } else {
                        _selectedPolygons = null;
                      }

                      _placeName = result['placeName'] as String?;
                      print("Place Name: $_placeName"); // DEBUG
                      _placeAddress = result['placeAddress'] as String?;
                      print("Place Address: $_placeAddress"); // DEBUG
                    });
                  } else {
                    print("Result is null. No data received."); // DEBUG
                  }
                },
              ),
              if (_selectedLocation != null)
                Text('Selected Location: $_selectedLocation'),
              if (_selectedPolygons != null && _selectedPolygons!.isNotEmpty)
                Text('Selected Polygon: ${_selectedPolygons!.first.points}'),
              TextFormField(
                decoration: InputDecoration(labelText: 'Request Details'),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter request details';
                  }
                  return null;
                },
                onChanged: (value) {
                  _requestDetails = value;
                },
              ),
              SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isLoading ? null : _submitRequest,
                child: _isLoading ? CircularProgressIndicator() : Text('Submit Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitRequest() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      await Future.delayed(Duration(seconds: 2));

      setState(() {
        _isLoading = false;
      });

      final userId = FirebaseAuth.instance.currentUser!.uid;
      final newRequest = {
        'uid': userId, // Include the user ID here!
        'location': _selectedLocation?.toJson(),
        'polygons': _selectedPolygons?.map((polygon) => polygon.points.map((point) => point.toJson()).toList()).toList(),
        'details': _requestDetails,
        'status': 'Pending',
        'placeName': _placeName,
        'placeAddress': _placeAddress,
      };

      print("New Request to Save: $newRequest"); // Debugging

      try {
        final requests = await RequestScreen.getRequests();
        requests.add(newRequest);

        print("Requests Before Save: $requests"); // Debugging

        await RequestScreen.saveRequests(requests);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Request submitted successfully!')),
        );

        Navigator.pop(context);
      } catch (e) {
        print('Error during submission: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting request.')),
        );
      }
    }
  }
}