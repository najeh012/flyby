import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dashboard_screen.dart';
import 'request_screen.dart';

class RequestDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> request;
  final int index;

  RequestDetailsScreen({required this.request, required this.index});

  @override
  _RequestDetailsScreenState createState() => _RequestDetailsScreenState();
}

class _RequestDetailsScreenState extends State<RequestDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  String _requestDetails = '';
  String _droneModel = '';
  double _droneWeight = 0.0;
  String _purpose = '';
  LatLng? _location;
  List<LatLng>? _polygonPoints;
  String _status = '';
  String _requestName = '';
  String _placeName = '';
  String _placeAddress = '';

  @override
  void initState() {
    super.initState();

    _requestName = widget.request['requestName']?.toString() ?? '';
    _requestDetails = widget.request['details'] ?? '';
    _droneModel = widget.request['droneModel'] ?? '';
    _droneWeight = (widget.request['droneWeight'] ?? 0).toDouble();
    _purpose = widget.request['purpose'] ?? '';
    _status = widget.request['status'] ?? 'Pending';
    _placeName = widget.request['placeName'] ?? '';
    _placeAddress = widget.request['placeAddress'] ?? '';

    try {
      final loc = widget.request['location'];
      if (loc != null && loc['latitude'] != null && loc['longitude'] != null) {
        _location = LatLng(loc['latitude'], loc['longitude']);
      }
    } catch (e) {
      print('Error parsing location: $e');
    }

    try {
      final polygons = widget.request['polygons'] as List?;
      if (polygons != null) {
        _polygonPoints = polygons.map((pointList) {
          if (pointList is List) {
            return pointList.map((point) {
              if (point['latitude'] != null && point['longitude'] != null) {
                return LatLng(point['latitude'], point['longitude']);
              }
              return null;
            }).whereType<LatLng>().toList();
          }
          return <LatLng>[];
        }).expand((points) => points).toList();
      } else {
        _polygonPoints = [];
      }
    } catch (e) {
      print('Error parsing polygon points: $e');
      _polygonPoints = [];
    }
  }

  void _deleteRequest() async {
    final requests = await RequestScreen.getRequests();
    requests.removeAt(widget.index);
    await RequestScreen.saveRequests(requests);
    Navigator.pop(context);
  }

  void _updateRequest() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DashboardScreen(
          requestToModify: widget.request,
          requestIndex: widget.index,
        ),
      ),
    ).then((_) {
      // Reload the request details after modification
      RequestScreen.getRequests().then((updatedRequests) {
        if (mounted && widget.index < updatedRequests.length) {
          setState(() {
            widget.request.addAll(updatedRequests[widget.index]);
            _loadExistingDetails();
          });
        } else if (mounted) {
          Navigator.pop(context); // If request was deleted
        }
      });
    });
  }

  void _loadExistingDetails() {
    setState(() {
      _requestName = widget.request['requestName']?.toString() ?? '';
      _requestDetails = widget.request['details'] ?? '';
      _droneModel = widget.request['droneModel'] ?? '';
      _droneWeight = (widget.request['droneWeight'] as num?)?.toDouble() ?? 0.0;
      _purpose = widget.request['purpose']?.toString() ?? '';
      _status = widget.request['status']?.toString() ?? 'Pending';
      _placeName = widget.request['placeName']?.toString() ?? '';
      _placeAddress = widget.request['placeAddress']?.toString() ?? '';

      try {
        final loc = widget.request['location'];
        _location = loc != null && loc['latitude'] != null && loc['longitude'] != null
            ? LatLng(loc['latitude'], loc['longitude'])
            : null;
      } catch (e) {
        print('Error reloading location: $e');
      }

      try {
        final polygons = widget.request['polygons'] as List?;
        if (polygons != null) {
          _polygonPoints = polygons.map((pointList) {
            if (pointList is List) {
              return pointList.map((point) {
                return point['latitude'] != null && point['longitude'] != null
                    ? LatLng(point['latitude'], point['longitude'])
                    : null;
              }).whereType<LatLng>().toList();
            }
            return <LatLng>[];
          }).expand((points) => points).toList();
        } else {
          _polygonPoints = [];
        }
      } catch (e) {
        print('Error reloading polygon points: $e');
        _polygonPoints = [];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Request Details')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text('Request Name: $_requestName'),
              Text('Drone Model: $_droneModel'),
              Text('Drone Weight: ${_droneWeight.toStringAsFixed(2)} kg'),
              Text('Purpose: $_purpose'),
              if (_location != null)
                Text('Location: ${_location!.latitude}, ${_location!.longitude}'),
              if (_polygonPoints != null && _polygonPoints!.isNotEmpty)
                Text('Polygon Points:\n${_polygonPoints!.map((p) => '${p.latitude}, ${p.longitude}').join('\n')}'),
              if (_placeName.isNotEmpty) Text('Place Name: $_placeName'),
              if (_placeAddress.isNotEmpty) Text('Place Address: $_placeAddress'),
              Text('Status: $_status'),
              SizedBox(height: 16),
              TextFormField(
                initialValue: _requestDetails,
                decoration: InputDecoration(labelText: 'Request Details'),
                validator: (value) =>
                    value == null || value.isEmpty ? 'Please enter request details' : null,
                onChanged: (value) => _requestDetails = value,
              ),
              SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(onPressed: _updateRequest, child: Text('Modify')),
                  ElevatedButton(onPressed: _deleteRequest, child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}