import 'package:flutter/material.dart';

class PermissionStatusScreen extends StatelessWidget {
  final List<Map<String, String>> requests = [
    {'id': '1', 'status': 'Pending'},
    {'id': '2', 'status': 'Approved'},
    {'id': '3', 'status': 'Rejected'},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Permission Status'),
      ),
      body: ListView.builder(
        itemCount: requests.length,
        itemBuilder: (context, index) {
          return ListTile(
            title: Text('Request ID: ${requests[index]['id']}'),
            subtitle: Text('Status: ${requests[index]['status']}'),
            trailing: Icon(
              requests[index]['status'] == 'Approved'
                  ? Icons.check_circle
                  : requests[index]['status'] == 'Rejected'
                      ? Icons.cancel
                      : Icons.pending,
              color: requests[index]['status'] == 'Approved'
                  ? Colors.green
                  : requests[index]['status'] == 'Rejected'
                      ? Colors.red
                      : Colors.orange,
            ),
          );
        },
      ),
    );
  }
}