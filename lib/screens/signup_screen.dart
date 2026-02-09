import 'package:flutter/material.dart';

class SignUpScreen extends StatefulWidget {
  @override
  _SignUpScreenState createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _secretCodeController = TextEditingController();
  String _userType = 'user'; // Default user type
  bool _showSecretCodeField = false; // Controls visibility of the secret code field

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sign Up'),
      ),
      body: Stack(
        children: <Widget>[
          // Background image
          Container(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/b.jpg'), // Same background image as login screen
                fit: BoxFit.cover,
              ),
            ),
          ),
          // Sign-up form
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    'Create an Account',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black),
                  ),
                  SizedBox(height: 20),
                  // Email field
                  TextFormField(
                    controller: _emailController,
                    decoration: InputDecoration(
                      labelText: 'Email',
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.5),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your email';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 20),
                  // Password field
                  TextFormField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.5),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your password';
                      }
                      if (value.length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 20),
                  // User type dropdown
                  DropdownButtonFormField<String>(
                    value: _userType,
                    decoration: InputDecoration(
                      labelText: 'User Type',
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.5),
                    ),
                    items: <String>['user', 'admin']
                        .map<DropdownMenuItem<String>>((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(
                          value == 'user' ? 'User' : 'Admin',
                          style: TextStyle(color: Colors.black),
                        ),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      setState(() {
                        _userType = newValue!;
                        _showSecretCodeField = (_userType == 'admin'); // Show secret code field only for admin
                      });
                    },
                  ),
                  SizedBox(height: 20),
                  // Secret code field (visible only for admin)
                  Visibility(
                    visible: _showSecretCodeField,
                    child: TextFormField(
                      controller: _secretCodeController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Secret Code',
                        labelStyle: TextStyle(color: Colors.black),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.5),
                      ),
                      validator: (value) {
                        if (_userType == 'admin' && (value == null || value.isEmpty)) {
                          return 'Please enter the secret code';
                        }
                        if (_userType == 'admin' && value != 'admin123') { // Replace 'admin123' with your actual secret code
                          return 'Invalid secret code';
                        }
                        return null;
                      },
                    ),
                  ),
                  SizedBox(height: 20),
                  // Sign-up button
                  ElevatedButton(
                    onPressed: () {
                      if (_formKey.currentState!.validate()) {
                        // Handle sign-up logic here
                        final email = _emailController.text;
                        final password = _passwordController.text;
                        final userType = _userType;
                        final secretCode = _secretCodeController.text;

                        // You can now send this data to your backend or Firebase
                        print('Email: $email, Password: $password, User Type: $userType, Secret Code: $secretCode');

                        // Navigate to the next screen or show a success message
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Sign-up successful!')),
                        );
                      }
                    },
                    child: Text('Sign Up'),
                  ),
                  SizedBox(height: 10),
                  // Link to login screen
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context); // Go back to the login screen
                    },
                    child: Text(
                      'Already have an account? Login',
                      style: TextStyle(color: Colors.black),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}