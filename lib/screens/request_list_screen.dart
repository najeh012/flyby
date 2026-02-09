import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'request_details_screen.dart';
import 'request_screen.dart'; // Assuming RequestScreen has getRequests and saveRequests

class RequestListScreen extends StatefulWidget {
  @override
  _RequestListScreenState createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen> {
  List<Map<String, dynamic>> _requests = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    try {
      setState(() => _isLoading = true); // Start loading
      final allRequests = await RequestScreen.getRequests();
      print("Decoded Requests (in RequestListScreen): $allRequests"); // Debug

      final userId = FirebaseAuth.instance.currentUser?.uid;
      print("Current User ID (in RequestListScreen): $userId"); // Debug

      if (userId == null) {
        // Only show snackbar if widget is still mounted
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(
             const SnackBar(content: Text("Please log in to view your requests.")),
           );
        }
        setState(() {
          _requests = [];
          _isLoading = false;
        });
        return;
      }

      // Filter by user ID using the correct key ('uid')
      final userRequests = allRequests.where((request) {
        // ** CORRECTED KEY HERE **
        final requestUserId = request['uid']; // Use 'uid' as saved in RequestScreen
        // print("Request User ID (in RequestListScreen): $requestUserId for request: $request"); // Debug
        return requestUserId != null && requestUserId == userId;
      }).map((request) {
         // Ensure each request has a status field, default to 'Pending'
         if (!request.containsKey('status')) {
             request['status'] = 'Pending';
         }
         return request;
      }).toList();


      // print("Filtered User Requests (in RequestListScreen): $userRequests"); // Debug

      // Sort requests, e.g., by status (Pending first) or date
      userRequests.sort((a, b) {
         // Example sort: Pending > Approved > Rejected > Other
         final statusOrder = {'Pending': 1, 'Approved': 2, 'Rejected': 3};
         return (statusOrder[a['status']] ?? 4).compareTo(statusOrder[b['status']] ?? 4);
      });


      setState(() {
        _requests = userRequests;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading requests (in RequestListScreen): $e');
      // Only show snackbar if widget is still mounted
      if(mounted){
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error loading requests.')),
          );
      }
      setState(() => _isLoading = false);
    }
  }

   // Helper to get status color (consistent with AdminRequestScreen)
   Color _getStatusColor(String status) {
     switch (status) {
       case 'Approved':
         return Colors.green.shade600;
       case 'Pending':
         return Colors.orange.shade600;
       case 'Rejected':
         return Colors.red.shade600;
       default:
         return Colors.grey; // For unknown statuses
     }
   }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Requests')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _requests.isEmpty
              ? const Center(child: Text('No requests found.', style: TextStyle(fontSize: 18)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  itemCount: _requests.length,
                  itemBuilder: (context, index) {
                    final request = _requests[index];
                    // Correctly display status using the 'status' field
                    final status = request['status'] ?? 'Pending';
                    final statusColor = _getStatusColor(status);

                    return GestureDetector(
                       onTap: () {
                          // Pass the request and index to the details screen
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => RequestDetailsScreen(
                                request: Map<String, dynamic>.from(request), // Pass a copy to avoid modifying list directly
                                index: index, // Pass index for potential updates/deletes
                              ),
                            ),
                          ).then((_) => _loadRequests()); // Refresh the list when returning from details
                       },
                       child: Card(
                          elevation: 3, // Add some shadow
                          margin: const EdgeInsets.only(bottom: 16), // Space between cards
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // Rounded corners
                          child: Padding(
                             padding: const EdgeInsets.all(16.0),
                             child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                   Row(
                                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                     children: [
                                        Expanded( // Allow text to take space
                                           child: Text(
                                             request['requestName'] ?? 'Unnamed Request',
                                             style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                                             overflow: TextOverflow.ellipsis, // Prevent overflow
                                           ),
                                        ),
                                        const SizedBox(width: 8), // Space between title and chip
                                        // Visual status chip
                                        Chip(
                                           label: Text(status, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                           backgroundColor: statusColor,
                                           visualDensity: VisualDensity.compact, // Make chip smaller
                                        ),
                                     ],
                                   ),
                                   const Divider(height: 20), // Separator line
                                   _buildInfoRow('Drone Model:', request['droneModel']),
                                   _buildInfoRow('Purpose:', request['purpose']),
                                   // Use placeName if available, otherwise fall back to location string
                                   _buildInfoRow('Location:', request['placeName'] ?? (request['location'] != null ? 'Location Selected' : null)),
                                   // Indicate if polygon area was selected
                                   if (request.containsKey('polygons') && request['polygons'] != null && (request['polygons'] as List).isNotEmpty)
                                       _buildInfoRow('Flight Area:', 'Polygon Selected'),

                                   // Add more relevant request details here if available
                                ],
                             ),
                          ),
                       ),
                    );
                  },
                ),
    );
  }

  // Helper widget to build information rows
  Widget _buildInfoRow(String label, String? value) {
      // Check for both null and empty string for value
      if (value == null || value.isEmpty || value == 'null') {
         return const SizedBox.shrink(); // Hide if no valid value
      }
      return Padding(
         padding: const EdgeInsets.symmetric(vertical: 4.0),
         child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
               Text(label, style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.black87)),
               const SizedBox(width: 8),
               Expanded(
                  child: Text(
                     value,
                     style: const TextStyle(color: Colors.black87),
                     overflow: TextOverflow.ellipsis, // Prevent overflow
                     maxLines: 2, // Allow wrap up to 2 lines
                  ),
               ),
            ],
         ),
      );
   }
}