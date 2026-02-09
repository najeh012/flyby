// lib/screens/auth_screen.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // Needed for _saveFcmToken
import 'package:firebase_messaging/firebase_messaging.dart'; // Needed for _saveFcmToken
import 'package:flutter_application_1/screens/super_admin_screen.dart' show SuperAdminScreen;

// Adjust import paths based on your project structure
import '../screens/Dashboard_screen.dart';
import '../screens/admin_request_screen.dart';
import '../screens/admin_request_screen.dart'; // Import the new screen
import '../services/auth_service.dart'; // Assuming service is in services folder

// Replace with your actual special codes
const String ADMIN_SPECIAL_CODE = 'your_admin_code';
const String SUPER_ADMIN_SPECIAL_CODE = 'your_super_admin_code';

class AuthScreen extends StatefulWidget {
  // Consider adding const constructor if AuthService is provided via InheritedWidget/Provider
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // Use final for services and controllers unless reassigned
  final AuthService _authService = AuthService();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _specialCodeController = TextEditingController();

  bool _isSignUp = false; // Start in Sign In mode
  String _role = 'user'; // Default role for sign up
  bool _showSpecialCodeField = false; // Control visibility of special code field
  bool _showResetPassword = false; // Control visibility of reset password form
  bool _isLoading = false; // Loading indicator for auth actions

  @override
  void dispose() {
    // Dispose all controllers
    _emailController.dispose();
    _passwordController.dispose();
    _specialCodeController.dispose();
    super.dispose();
  }

  // --- Helper Methods ---

  // Saves the FCM token to the user's Firestore document
  Future<void> _saveFcmToken(String uid) async {
    if (uid.isEmpty) return;
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        print("Saving FCM token for UID: $uid");
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmToken': token,
          'updatedAt': FieldValue.serverTimestamp(), // Track updates
        }, SetOptions(merge: true)); // Merge to avoid overwriting other fields
        print('FCM token saved successfully.');
      } else {
        print('Warning: Could not get FCM token.');
      }
    } catch (e) {
      print('Failed to save FCM token for $uid: $e');
      // Non-fatal error, app can continue
    }
  }

  // Shows a simple error dialog
  void _showErrorDialog(String message) {
    if (!mounted) return; // Avoid showing dialog if widget is disposed
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // Shows account deletion confirmation
  void _showDeleteConfirmationDialog() {
    final user = _authService.getCurrentUser();
    if (user == null) return; // Should not happen if button is visible

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Delete Account?'),
          content: const Text('This action is permanent and cannot be undone. Are you sure?'),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('DELETE PERMANENTLY'),
              onPressed: () async {
                Navigator.of(context).pop(); // Close confirmation dialog
                setState(() => _isLoading = true); // Show loading
                try {
                  await _authService.deleteCurrentUser();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Account deleted successfully.')),
                    );
                    // Navigate back to auth screen (effectively logs out)
                    // No need for pushReplacementNamed if already here
                    // Consider forcing a state refresh if needed
                  }
                } on FirebaseAuthException catch (e) {
                  print("Deletion requires recent login: ${e.code}");
                  // Handle requires-recent-login specifically if needed
                  _showErrorDialog(e.message ?? "Deletion failed. You might need to sign in again first.");
                } catch (e) {
                  _showErrorDialog("An unexpected error occurred during deletion.");
                } finally {
                  if (mounted) setState(() => _isLoading = false);
                }
              },
            ),
          ],
        );
      },
    );
  }

  // Handles the password reset action
  void _handleResetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showErrorDialog("Please enter your email address.");
      return;
    }
    setState(() => _isLoading = true);
    try {
      await _authService.resetPassword(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset email sent (if account exists).')),
        );
        setState(() {
          _showResetPassword = false;
        }); // Hide reset form
      }
    } on FirebaseAuthException catch (e) {
      _showErrorDialog(e.message ?? "Failed to send reset email.");
    } catch (e) {
      _showErrorDialog("An unexpected error occurred.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Handles the main Sign Up / Sign In button press
  Future<void> _handleAuthAction() async {
    // Dismiss keyboard
    FocusScope.of(context).unfocus();

    // Basic validation
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final specialCode = _specialCodeController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showErrorDialog("Email and Password cannot be empty.");
      return;
    }
    if (_showSpecialCodeField && specialCode.isEmpty) {
      // Check if the field is *supposed* to be shown for the current state
      if ((_isSignUp && (_role == 'admin' || _role == 'super_admin')) || (!_isSignUp)) {
        _showErrorDialog("Special Code cannot be empty for the selected role/user.");
        return;
      }
    }

    setState(() => _isLoading = true); // Show loading indicator

    try {
      User? user; // User object for potential use after action

      if (_isSignUp) {
        // --- Sign Up ---
        if (_role == 'admin' && specialCode != ADMIN_SPECIAL_CODE) {
          throw FirebaseAuthException(code: 'invalid-special-code', message: 'Invalid code for Admin role.');
        }
        if (_role == 'super_admin' && specialCode != SUPER_ADMIN_SPECIAL_CODE) {
          throw FirebaseAuthException(code: 'invalid-special-code', message: 'Invalid code for Super Admin role.');
        }

        user = await _authService.signUpWithEmail(email, password);
        if (user != null) {
          await _authService.saveUserRole(user.uid, email, _role);
          await _saveFcmToken(user.uid); // Attempt saving token
          if (mounted) {
            // Don't navigate immediately, show verification message
            setState(() {
              _isSignUp = false;
              _showSpecialCodeField = false;
              _specialCodeController.clear();
            });
            _showErrorDialog("Sign up successful! Please check your email ($email) and click the verification link before signing in.");
          }
        }
        // If user is null, AuthService already threw an error handled by catch block below
      } else {
        // --- Sign In ---
        user = await _authService.signInWithEmail(email, password);
        // User object is non-null if sign-in succeeded

        // Check email verification *after* successful login attempt
        bool verified = await _authService.isEmailVerified();
        if (!verified) {
          throw FirebaseAuthException(code: 'email-not-verified', message: 'Please verify your email address before signing in. Check your inbox.');
        }

        // Get role and stored code *after* verification
        String? role = await _authService.getUserRoleByEmail(email);
        String? storedCode = await _authService.getUserSpecialCode(user!.uid); // user is non-null here

        // Validate special code if user has admin/super_admin role
        if (role == 'admin' || role == 'super_admin') {
          if (!_showSpecialCodeField || specialCode.isEmpty) {
            throw FirebaseAuthException(code: 'special-code-required', message: 'Admin/SuperAdmin Code required.');
          }
          if (role == 'admin' && specialCode != storedCode) {
            throw FirebaseAuthException(code: 'invalid-special-code', message: 'Invalid Admin Code.');
          }
          if (role == 'super_admin' && specialCode != storedCode) {
            throw FirebaseAuthException(code: 'invalid-special-code', message: 'Invalid Super Admin Code.');
          }
        }

        // Save FCM token on successful login
        await _saveFcmToken(user.uid);

        if (!mounted) return; // Check mounted before navigation

        // Navigate based on role
        Widget nextPage;
        String successMessage;
        switch (role) {
          case 'admin':
            nextPage = AdminRequestScreen();
            successMessage = "Admin Signed in: ${user.email}";
            break;
          case 'super_admin':
            nextPage = const SuperAdminScreen(); // Navigate to Super Admin screen
            successMessage = "Super Admin Signed in: ${user.email}";
            break;
          default: // 'user' or null role
            nextPage = const DashboardScreen();
            successMessage = "Signed in: ${user.email}";
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(successMessage)));
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => nextPage));
      }
    } on FirebaseAuthException catch (e) {
      _showErrorDialog(e.message ?? "Authentication Error: ${e.code}");
    } catch (e) {
      print("Auth Action Error: $e");
      _showErrorDialog("An unexpected error occurred.");
    } finally {
      if (mounted) setState(() => _isLoading = false); // Hide loading indicator
    }
  }

  // --- Build Method ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FlyBy'),
        actions: [
          // Show delete button only when signed in (and maybe not in signup mode?)
          if (FirebaseAuth.instance.currentUser != null)
            IconButton(
              tooltip: 'Delete Account',
              onPressed: _isLoading ? null : _showDeleteConfirmationDialog, // Disable while loading
              icon: const Icon(Icons.delete_forever_outlined),
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white, // Start with a light color
              Colors.purple[50]!, // End with a very light shade of your primary color
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Column( // Main content column
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Replace with your actual logo image path
                        Image.asset('assets/mapTunis.png', height: 80),
                        const SizedBox(height: 24),
                        Text(
                          _showResetPassword ? 'Reset Password' : (_isSignUp ? 'Create Account' : 'Sign In'),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 24),
                        if (_showResetPassword)
                          _buildResetPasswordForm()
                        else
                          _buildAuthForm(),
                      ],
                    ),
                    if (_isLoading)
                      Container(
                        color: Colors.black.withOpacity(0.3), // Semi-transparent overlay
                        child: const Center(
                          child: CircularProgressIndicator(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- Extracted Widget Builders ---

  // Builds the main Sign In / Sign Up form
  Widget _buildAuthForm() {
    return Column(
      children: [
        TextField(
          controller: _emailController,
          decoration: const InputDecoration(
            labelText: 'Email',
            hintText: 'Enter your email',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.email_outlined),
          ),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          enabled: !_isLoading, // Disable when loading
          onChanged: (value) async {
            // Only check role for sign-in mode to show/hide special code field
            if (!_isSignUp) {
              final email = value.trim();
              String? role;
              if (email.isNotEmpty) {
                role = await _authService.getUserRoleByEmail(email);
              }
              if (mounted) {
                setState(() => _showSpecialCodeField = (role == 'admin' || role == 'super_admin'));
              }
            }
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          decoration: const InputDecoration(
            labelText: 'Password',
            hintText: 'Enter your password',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.lock_outline),
          ),
          obscureText: true,
          textInputAction: _showSpecialCodeField && !_isSignUp ? TextInputAction.next : TextInputAction.done, // Go to code field if shown
          enabled: !_isLoading,
        ),
        const SizedBox(height: 12),

        // --- Role Selection During Sign Up ---
        if (_isSignUp) ...[
          const SizedBox(height: 12),
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select Role:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildRoleRadio('user', 'User', !_isLoading),
                      _buildRoleRadio('admin', 'Admin', !_isLoading),
                      _buildRoleRadio('super_admin', 'Super Admin', !_isLoading),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Show special code field if admin or super_admin selected during SIGN UP
          if (_showSpecialCodeField && _isSignUp)
            TextField(
              controller: _specialCodeController,
              decoration: const InputDecoration(labelText: 'Special Code', hintText: 'Enter special code', border: OutlineInputBorder()),
              obscureText: true,
              textInputAction: TextInputAction.done,
              enabled: !_isLoading,
            ),
        ],
        // --- END Role Selection ---

        // Show special code field during SIGN IN if needed
        if (!_isSignUp && _showSpecialCodeField) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _specialCodeController,
            decoration: const InputDecoration(labelText: 'Admin/SuperAdmin Code', hintText: 'Enter code', border: OutlineInputBorder()),
            obscureText: true,
            textInputAction: TextInputAction.done,
            enabled: !_isLoading,
          ),
        ],

        const SizedBox(height: 24),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 45)), // Make button wider
          onPressed: _isLoading ? null : _handleAuthAction,
          child: Text(_isSignUp ? 'Sign Up' : 'Sign In'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _isLoading
              ? null
              : () => setState(() {
                    _isSignUp = !_isSignUp;
                    _showResetPassword = false; // Ensure reset form is hidden
                    _showSpecialCodeField = false;
                    _role = 'user';
                    _specialCodeController.clear();
                    // Optional: Clear email/password controllers too?
                    // _emailController.clear(); _passwordController.clear();
                  }),
          child: Text(_isSignUp ? 'Already have an account? Sign In' : 'Don\'t have an account? Sign Up'),
        ),
        TextButton(
          onPressed: _isLoading
              ? null
              : () => setState(() {
                    _showResetPassword = true;
                    _isSignUp = false;
                  }), // Go to reset mode
          child: const Text("Forgot Password?"),
        ),
      ],
    );
  }

  // Helper to build Radio buttons for roles
  Widget _buildRoleRadio(String value, String title, bool enabled) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Radio<String>(
          value: value,
          groupValue: _role,
          visualDensity: VisualDensity.compact, // Make smaller
          // Update role and special code visibility on change
          onChanged: enabled
              ? (v) => setState(() {
                    _role = v!;
                    _showSpecialCodeField = (v == 'admin' || v == 'super_admin');
                    if (!_showSpecialCodeField) _specialCodeController.clear(); // Clear code if switching to user
                  })
              : null,
        ),
        Text(title),
      ],
    );
  }

  // Builds the Reset Password form
  Widget _buildResetPasswordForm() {
    return Column(
      children: [
        TextField(
          controller: _emailController,
          decoration: const InputDecoration(labelText: 'Enter your account email', hintText: 'Your email', border: OutlineInputBorder()),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          enabled: !_isLoading,
          onSubmitted: (_) => _handleResetPassword(), // Allow submit from keyboard
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 45)),
          onPressed: _isLoading ? null : _handleResetPassword,
          child: const Text('Send Reset Email'),
        ),
        TextButton(
          onPressed: _isLoading
              ? null
              : () => setState(() {
                    _showResetPassword = false;
                  }), // Go back to login/signup
          child: const Text("Cancel"),
        ),
      ],
    );
  }
} // End of _AuthScreenState