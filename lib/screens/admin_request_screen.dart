// Keep all your current imports
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../services/auth_screen.dart';
import 'dashboard_screen.dart' hide Drone;
import '../models/drone.dart';
import 'request_screen.dart';
import 'mapViewScreen.dart';

class AdminRequestScreen extends StatefulWidget {
  @override
  _AdminRequestScreenState createState() => _AdminRequestScreenState();
}

class _AdminRequestScreenState extends State<AdminRequestScreen> {
  List<Map<String, dynamic>> requests = [];
  bool _isLoading = false;
  List<Drone> _droneList = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
    _loadDroneListFromJson();
  }

  Future<void> _loadDroneListFromJson() async {
    if (_droneList.isNotEmpty) return;
    try {
      final jsonString = await rootBundle.loadString('assets/drone_data.json');
      final List<dynamic> jsonData = jsonDecode(jsonString);
      final loadedDrones = jsonData.map((e) => Drone.fromJson(e)).toList();
      setState(() => _droneList = loadedDrones);
    } catch (e) {
      print("Error loading drones: $e");
      setState(() => _droneList = []);
    }
  }

  Future<void> _loadRequests() async {
    setState(() => _isLoading = true);
    List<Map<String, dynamic>> loadedRequests = await RequestScreen.getRequests();
    for (var req in loadedRequests) {
      if (!req.containsKey('status')) req['status'] = 'Pending';
    }
    setState(() {
      requests = loadedRequests;
      _isLoading = false;
    });
  }

  Future<void> _sendNotification(String title, String body, String userId) async {
    final tokenSnapshot = await FirebaseFirestore.instance.collection('users').doc(userId).get();
    final token = tokenSnapshot.data()?['fcmToken'];
    if (token != null) {
      try {
        await FirebaseMessaging.instance.sendMessage(
          to: token,
          data: {
            'title': title,
            'body': body,
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
        print('Notification sent to user: $userId, token: $token');
      } catch (e) {
        print('Error sending notification: $e');
      }
    } else {
      print('FCM token not found for user: $userId');
    }
  }

  Future<void> _approveRequest(int index) async {
    setState(() => requests[index]['status'] = 'Approved');
    await RequestScreen.saveRequests(requests);
    final userId = requests[index]['userId'];
    await _sendNotification('Request Approved', 'Your drone request has been approved.', userId);
    _loadRequests();
  }

  Future<void> _deleteRequest(int index) async {
    final userId = requests[index]['userId'];
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete Request?'),
        content: Text('This action is permanent. Proceed?'),
        actions: [
          TextButton(child: Text('Cancel'), onPressed: () => Navigator.pop(context)),
          TextButton(
            child: Text('Delete', style: TextStyle(color: Colors.red)),
            onPressed: () async {
              Navigator.pop(context);
              final userIdToDelete = requests[index]['userId'];
              setState(() => requests.removeAt(index));
              await RequestScreen.saveRequests(requests);
              await _sendNotification('Request Rejected', 'Your drone request has been rejected.', userIdToDelete);
              _loadRequests();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => AuthScreen()));
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Approved':
        return Colors.green.shade600;
      case 'Pending':
        return Colors.orange.shade600;
      case 'Rejected':
        return Colors.red.shade600;
      default:
        return Colors.grey;
    }
  }

  Icon _getStatusIcon(String status) {
    switch (status) {
      case 'Approved':
        return Icon(Icons.check_circle, color: Colors.green);
      case 'Pending':
        return Icon(Icons.hourglass_empty, color: Colors.orange);
      case 'Rejected':
        return Icon(Icons.cancel, color: Colors.red);
      default:
        return Icon(Icons.help_outline);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text('Admin Dashboard'),
        backgroundColor: Colors.deepPurple,
        actions: [
          IconButton(onPressed: _logout, icon: Icon(Icons.logout)),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : requests.isEmpty
              ? Center(child: Text('No requests found.', style: TextStyle(fontSize: 18)))
              : ListView.builder(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  itemCount: requests.length,
                  itemBuilder: (context, index) {
                    final request = requests[index];
                    final status = request['status'] ?? 'Pending';
                    final statusColor = _getStatusColor(status);

                    return GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MapViewScreen(
                            placeName: request['placeName'],
                            location: _parseLatLng(request['location']),
                            polygonPoints: _parsePolygonPoints(request['polygons']),
                          ),
                        ),
                      ),
                      child: Card(
                        elevation: 5,
                        margin: EdgeInsets.only(bottom: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _getStatusIcon(status),
                                  SizedBox(width: 8),
                                  Text(
                                    request['requestName'] ?? 'Untitled',
                                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                  Spacer(),
                                  Chip(
                                    label: Text(status, style: TextStyle(color: Colors.white)),
                                    backgroundColor: statusColor,
                                  ),
                                ],
                              ),
                              Divider(height: 20),
                              _infoRow(Icons.flight_takeoff, 'Drone', request['droneModel']),
                              _infoRow(Icons.scale, 'Weight', '${request['droneWeight']} g'),
                              _infoRow(Icons.work_outline, 'Purpose', request['purpose']),
                              _infoRow(Icons.place, 'Location', request['placeName']),
                              if (request['polygons'] != null)
                                Padding(
                                  padding: EdgeInsets.only(top: 4.0),
                                  child: Text("Polygon Selected Area", style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey[700])),
                                ),
                              SizedBox(height: 16),
                              if (status == 'Pending')
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    ElevatedButton.icon(
                                      icon: Icon(Icons.check),
                                      onPressed: () => _approveRequest(index),
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green.shade700,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12))),
                                      label: Text('Approve'),
                                    ),
                                    ElevatedButton.icon(
                                      icon: Icon(Icons.delete),
                                      onPressed: () => _deleteRequest(index),
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade700,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12))),
                                      label: Text('Delete'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  Widget _infoRow(IconData icon, String title, String? value) {
    if (value == null || value.isEmpty) return SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey[600]),
          SizedBox(width: 8),
          Text('$title:', style: TextStyle(fontWeight: FontWeight.w600)),
          SizedBox(width: 8),
          Expanded(child: Text(value, style: TextStyle(color: Colors.black87))),
        ],
      ),
    );
  }

  LatLng? _parseLatLng(dynamic location) {
    if (location is Map && location.containsKey('latitude') && location.containsKey('longitude')) {
      return LatLng(location['latitude'], location['longitude']);
    }
    return null;
  }

  List<LatLng>? _parsePolygonPoints(dynamic polygons) {
    if (polygons is List) {
      return polygons.map((e) => LatLng(e['latitude'], e['longitude'])).toList();
    }
    return null;
  }
}