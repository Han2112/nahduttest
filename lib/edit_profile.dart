import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const EditProfileScreen({super.key, required this.userData});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  // Controllers
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Password visibility
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;

    // Load existing data
    _fullNameController.text = widget.userData['full_name'] ?? '';
    _usernameController.text = widget.userData['username'] ?? '';
    _emailController.text = user?.email ?? widget.userData['email'] ?? '';
    _phoneController.text = widget.userData['phone_number'] ?? '';
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Show loading dialog
  void _showLoadingDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.symmetric(horizontal: 40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: const TextStyle(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    // Validasi password
    if (_newPasswordController.text.isNotEmpty) {
      if (_newPasswordController.text != _confirmPasswordController.text) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("New Password and Confirm Password do not match!"),
            backgroundColor: Colors.red));
        return;
      }

      if (_currentPasswordController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Please enter current password to change password"),
            backgroundColor: Colors.red));
        return;
      }

      if (_newPasswordController.text.length < 6) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Password must be at least 6 characters"),
            backgroundColor: Colors.red));
        return;
      }
    }

    setState(() => _isLoading = true);
    _showLoadingDialog("Updating profile...");

    final auth = FirebaseAuth.instance;
    final firestore = FirebaseFirestore.instance;
    final user = auth.currentUser;

    if (user == null) {
      setState(() => _isLoading = false);
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      return;
    }

    try {
      // Update Firestore profile
      final Map<String, dynamic> updateData = {
        'full_name': _fullNameController.text.trim(),
        'phone_number': _phoneController.text.trim(),
        'updated_at': FieldValue.serverTimestamp(),
      };

      // Only update username if changed
      if (_usernameController.text.trim() != widget.userData['username']) {
        updateData['username'] = _usernameController.text.trim();
      }

      await firestore
          .collection('user_profiles')
          .doc(user.uid)
          .set(updateData, SetOptions(merge: true))
          .timeout(const Duration(seconds: 10));

      // Update password if needed
      if (_newPasswordController.text.isNotEmpty) {
        if (mounted) {
          Navigator.pop(context);
          _showLoadingDialog("Updating password...");
        }

        final credential = EmailAuthProvider.credential(
          email: user.email!,
          password: _currentPasswordController.text,
        );

        await user
            .reauthenticateWithCredential(credential)
            .timeout(const Duration(seconds: 10));
        await user
            .updatePassword(_newPasswordController.text)
            .timeout(const Duration(seconds: 10));
      }

      // Success
      if (mounted) {
        if (Navigator.canPop(context)) Navigator.pop(context);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Profile updated successfully"),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
        
        Navigator.pop(context, true);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);

      String errorMessage = "Failed to update profile";
      if (e.code == 'wrong-password') {
        errorMessage = "Current password is incorrect";
      } else if (e.code == 'weak-password') {
        errorMessage = "New password is too weak (min 6 characters)";
      } else if (e.code == 'network-request-failed') {
        errorMessage = "Network error. Check your connection";
      } else {
        errorMessage = e.message ?? errorMessage;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      
      debugPrint("ERROR DETAIL: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed: ${e.toString()}"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color deepNavy = Color(0xFF2C4A73);

    return Scaffold(
      appBar: AppBar(
        title: const Text("EDIT PROFILE"),
        backgroundColor: deepNavy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ================= PERSONAL INFORMATION =================
            const Text("Personal Information",
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: deepNavy)),
            const Divider(thickness: 1.5),
            const SizedBox(height: 15),

            TextField(
                controller: _fullNameController,
                enabled: !_isLoading,
                decoration: InputDecoration(
                    labelText: "Full Name",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)))),
            const SizedBox(height: 15),

            TextField(
                controller: _usernameController,
                enabled: !_isLoading,
                decoration: InputDecoration(
                    labelText: "Username",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)))),
            const SizedBox(height: 15),

            TextField(
                controller: _emailController,
                readOnly: true,
                enabled: !_isLoading,
                decoration: InputDecoration(
                    labelText: "Email",
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)))),
            const SizedBox(height: 15),

            TextField(
                controller: _phoneController,
                enabled: !_isLoading,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                    labelText: "Phone Number",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)))),
            const SizedBox(height: 40),

            // ================= CHANGE PASSWORD =================
            const Text("Change Password",
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: deepNavy)),
            const Divider(thickness: 1.5),
            const SizedBox(height: 15),

            TextField(
                controller: _currentPasswordController,
                enabled: !_isLoading,
                obscureText: _obscureCurrent,
                decoration: InputDecoration(
                    labelText: "Current Password",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureCurrent
                          ? Icons.visibility_off
                          : Icons.visibility),
                      onPressed: () =>
                          setState(() => _obscureCurrent = !_obscureCurrent),
                    ))),
            const SizedBox(height: 15),

            TextField(
                controller: _newPasswordController,
                enabled: !_isLoading,
                obscureText: _obscureNew,
                decoration: InputDecoration(
                    labelText: "New Password (min 6 characters)",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureNew
                          ? Icons.visibility_off
                          : Icons.visibility),
                      onPressed: () =>
                          setState(() => _obscureNew = !_obscureNew),
                    ))),
            const SizedBox(height: 15),

            TextField(
                controller: _confirmPasswordController,
                enabled: !_isLoading,
                obscureText: _obscureConfirm,
                decoration: InputDecoration(
                    labelText: "Confirm New Password",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.0)),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureConfirm
                          ? Icons.visibility_off
                          : Icons.visibility),
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                    ))),
            const SizedBox(height: 40),

            // ================= BUTTONS =================
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Row(
                    children: [
                      // Cancel Button
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            side: const BorderSide(color: deepNavy),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15.0),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text("Cancel",
                              style: TextStyle(color: deepNavy, fontSize: 16)),
                        ),
                      ),
                      const SizedBox(width: 15),
                      // Save Changes Button
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            backgroundColor: deepNavy,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15.0),
                            ),
                          ),
                          onPressed: _saveProfile,
                          child: const Text("Save Changes",
                              style:
                                  TextStyle(color: Colors.white, fontSize: 16)),
                        ),
                      ),
                    ],
                  ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}