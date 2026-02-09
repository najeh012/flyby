// lib/services/auth_service.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Define codes here or import from a constants file
const String ADMIN_SPECIAL_CODE = 'ADMIN123'; // CHANGE THIS!
const String SUPER_ADMIN_SPECIAL_CODE = 'SUPERADMINXYZ'; // CHANGE THIS!


class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Sign in with email and password
  Future<User?> signInWithEmail(String email, String password) async {
    try {
      UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      print("Error signing in: ${e.code} - ${e.message}"); // Log error code
      // Rethrow specific errors or return null
      // Consider mapping error codes to user-friendly messages if needed later
      rethrow; // Let UI handle specific auth errors
    } catch (e) {
       print("Unexpected error signing in: $e");
       rethrow; // Rethrow unexpected errors
    }
  }

  // Sign up with email and password
  Future<User?> signUpWithEmail(String email, String password) async {
    try {
      UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Send email verification immediately after creation
      // Add null check for safety, although createUser should return non-null on success
      if (userCredential.user != null) {
         await userCredential.user!.sendEmailVerification();
         print("Verification email sent to ${userCredential.user!.email}");
      } else {
         print("Warning: User object was null after successful creation?");
      }
      return userCredential.user; // Return user even if verification sending fails
    } on FirebaseAuthException catch (e) {
      print("Error signing up: ${e.code} - ${e.message}");
      rethrow; // Let UI handle
    } catch (e) {
       print("Unexpected error signing up: $e");
       rethrow;
    }
  }

  // Save user role and potentially special code to Firestore
  Future<void> saveUserRole(String uid, String email, String role) async {
    // Determine which code (if any) corresponds to the role being saved
    String? codeToSave;
    if (role == 'admin') {
       codeToSave = ADMIN_SPECIAL_CODE; // Save the actual code constant
    } else if (role == 'super_admin') {
       codeToSave = SUPER_ADMIN_SPECIAL_CODE; // Save the actual code constant
    }

    try {
        // Use set with merge:true to avoid overwriting other fields if doc exists
        await _firestore.collection('users').doc(uid).set({
          'email': email,
          'role': role,
           // Conditionally include the specialCode field
          if (codeToSave != null) 'specialCode': codeToSave,
          'createdAt': FieldValue.serverTimestamp(), // Good practice to add timestamp
        }, SetOptions(merge: true));
         print("User role ($role) saved/merged for UID: $uid.");
         if (codeToSave != null) print("Saved special code for $role.");
    } catch (e) {
        print("Error saving user role for $uid: $e");
        // Consider rethrowing or implementing retry logic if critical
        rethrow;
    }
  }

  // Get user role by email
  Future<String?> getUserRoleByEmail(String email) async {
    if (email.isEmpty) return null; // Avoid unnecessary query
    try {
        print("Querying for user role with email: $email");
        // Ensure you have an index on the 'email' field in Firestore for this query
        QuerySnapshot query = await _firestore
            .collection('users')
            .where('email', isEqualTo: email)
            .limit(1)
            .get();

        if (query.docs.isNotEmpty) {
            final data = query.docs.first.data() as Map<String, dynamic>?;
            final role = data?['role'] as String?;
            print("Role found in database for $email: $role");
            return role; // Returns null if 'role' field doesn't exist or is null
        } else {
            print("No document found for email: $email");
            return null; // No user found with this email
        }
    } catch (e) {
        print("Error fetching user role by email ($email): $e");
        return null; // Return null on error
    }
  }

   // Get user special code from Firestore using UID
   Future<String?> getUserSpecialCode(String uid) async {
      if (uid.isEmpty) return null;
      try {
         DocumentSnapshot doc = await _firestore.collection('users').doc(uid).get();
         if (doc.exists) {
            final data = doc.data() as Map<String, dynamic>?;
            final code = data?['specialCode'] as String?;
            print("Special code fetched for UID $uid: ${code != null ? 'Found' : 'Not Found/Null'}");
            return code; // Returns null if field doesn't exist or is null
         } else {
            print("No user document found for UID: $uid");
            return null;
         }
      } catch (e) {
         print("Error fetching special code for UID ($uid): $e");
         return null;
      }
   }


  // Sign out
  Future<void> signOut() async {
    try {
       await _auth.signOut();
    } catch(e) {
       print("Error signing out: $e");
       // Handle potential sign out errors if necessary
    }
  }

  // Get the current user
  User? getCurrentUser() {
    return _auth.currentUser;
  }

  // Check if email is verified
  Future<bool> isEmailVerified() async {
    try {
      User? user = _auth.currentUser;
      if (user != null) {
        await user.reload(); // Essential to get the latest status from Firebase
        print("Current user verification status for ${user.email}: ${user.emailVerified}");
        return user.emailVerified;
      }
    } catch (e) {
      // Common errors: user-token-expired (needs re-login), user-disabled
      print("Error checking/reloading email verification: $e");
    }
    return false; // Default to false if no user or error
  }

  // Delete current user account (Firebase Auth and Firestore record)
  Future<void> deleteCurrentUser() async {
    User? user = _auth.currentUser;
    if (user == null) {
       print("Delete error: No user currently signed in.");
       throw FirebaseAuthException(code: 'no-current-user');
    }
    try {
       print("Deleting Firestore record for user: ${user.uid}");
       // Delete Firestore document first (or handle potential failures)
       await _firestore.collection('users').doc(user.uid).delete();
       print("Deleting Firebase Auth user: ${user.uid}");
       await user.delete(); // Delete Firebase Auth user
       print("Account deleted successfully.");
    } on FirebaseAuthException catch (e) {
       // Handle specific errors like 'requires-recent-login'
       print("Firebase error deleting account: ${e.code} - ${e.message}");
       rethrow;
    } catch (e) {
       print("Unexpected error deleting account: $e");
       rethrow;
    }
  }

  // Reset password
  Future<void> resetPassword(String email) async {
    if (email.isEmpty) {
       throw FirebaseAuthException(code: 'invalid-email', message: 'Email cannot be empty.');
    }
    try {
       print("Sending password reset email to: $email");
       await _auth.sendPasswordResetEmail(email: email);
       print("Password reset email sent successfully.");
    } on FirebaseAuthException catch (e) {
       print("Error sending password reset email: ${e.code} - ${e.message}");
       rethrow; // Rethrow to be handled in the UI
    } catch (e) {
       print("Unexpected error sending password reset: $e");
       rethrow;
    }
  }
}