import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'edit_profile.dart';
import 'login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int selectedIndex = 1; // Default: MIDDLE
  Map<String, dynamic>? userData;
  bool isLoadingProfile = true;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
    _loadVibrationFromFirestore();
  }

  // ==========================================
  // PROFILE FUNCTIONS (Firebase Auth + Firestore)
  // ==========================================
  Future<void> _fetchUserData() async {
    setState(() => isLoadingProfile = true);

    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('user_profiles')
            .doc(user.uid)
            .get();

        if (doc.exists) {
          setState(() {
            userData = doc.data();
            userData!['email'] = user.email;
          });
        } else {
          // Jika dokumen belum ada, buat default profile
          final defaultProfile = {
            'full_name': user.displayName ?? 'User',
            'email': user.email,
            'created_at': FieldValue.serverTimestamp(),
          };

          await FirebaseFirestore.instance
              .collection('user_profiles')
              .doc(user.uid)
              .set(defaultProfile);

          setState(() {
            userData = defaultProfile;
            userData!['email'] = user.email;
          });
        }
      } catch (e) {
        debugPrint("Error fetching profile: $e");
      }
    }
    setState(() => isLoadingProfile = false);
  }

  // ==========================================
  // VIBRATION FUNCTIONS (Firestore)
  // ==========================================
  Future<void> _loadVibrationFromFirestore() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    try {
      final doc = await FirebaseFirestore.instance
          .collection('user_settings')
          .doc(user.uid)
          .get();

      if (doc.exists) {
        String level = doc['vibration_level'] ?? 'MIDDLE';

        setState(() {
          if (level == "LOW") selectedIndex = 0;
          if (level == "MIDDLE") selectedIndex = 1;
          if (level == "HIGH") selectedIndex = 2;
        });
      }
    } catch (e) {
      debugPrint("Error load vibration from Firestore: $e");
    }
  }

  Future<void> _saveVibrationToFirestore(int index) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    String level = "MIDDLE";

    if (index == 0) level = "LOW";
    if (index == 1) level = "MIDDLE";
    if (index == 2) level = "HIGH";

    try {
      await FirebaseFirestore.instance
          .collection('user_settings')
          .doc(user.uid)
          .set({
        "vibration_level": level,
        "updated_at": FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      debugPrint("Vibration saved to Firestore: $level");
    } catch (e) {
      debugPrint("Error save vibration to Firestore: $e");
    }
  }

  // ==========================================
  // LOGOUT FUNCTION (Firebase Auth)
  // ==========================================
  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false);
    }
  }

  // ==========================================
  // UI COMPONENTS
  // ==========================================
  @override
  Widget build(BuildContext context) {
    const Color deepNavy = Color(0xFF2C4A73);

    return Scaffold(
      appBar: AppBar(
        title: const Text("SETTINGS"),
        automaticallyImplyLeading: false,
        backgroundColor: deepNavy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25.0),
        child: Column(
          children: [
            // ==========================================
            // PROFILE SECTION (TANPA AVATAR)
            // ==========================================
            if (isLoadingProfile)
              const Center(child: CircularProgressIndicator())
            else if (userData != null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Column(
                  children: [
                    // HANYA NAMA DAN EMAIL, TANPA AVATAR
                    Text(
                      userData!['full_name'] ??
                          userData!['username'] ??
                          "User",
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      userData!['email'] ?? "",
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    EditProfileScreen(userData: userData!),
                              ),
                            );
                            if (result == true) {
                              _fetchUserData();
                            }
                          },
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text("Edit Profile"),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red),
                          onPressed: _logout,
                          icon: const Icon(Icons.logout, size: 18),
                          label: const Text("Logout"),
                        ),
                      ],
                    )
                  ],
                ),
              ),

            const SizedBox(height: 30),
            const Divider(thickness: 2),
            const SizedBox(height: 20),

            // ==========================================
            // VIBRATION CONTROL SECTION
            // ==========================================
            const Text("VIBRATION CONTROL",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 40),

            // Vibration Bar
            Container(
              height: 15,
              width: double.infinity,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  Expanded(child: _buildBarSegment(0)),
                  Expanded(child: _buildBarSegment(1)),
                  Expanded(child: _buildBarSegment(2)),
                ],
              ),
            ),
            const SizedBox(height: 15),

            // Vibration Labels
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildLabel("LOW", 0),
                _buildLabel("MIDDLE", 1),
                _buildLabel("HIGH", 2)
              ],
            ),

            // ==========================================
            // SETTINGS SAVED INDICATOR
            // ==========================================
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle,
                      size: 16, color: Colors.green.shade700),
                  const SizedBox(width: 8),
                  Text(
                    "Settings saved",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // BUILD BAR SEGMENT
  // ==========================================
  Widget _buildBarSegment(int index) {
    return GestureDetector(
      onTap: () {
        setState(() {
          selectedIndex = index;
        });
        _saveVibrationToFirestore(index);
      },
      child: Container(
        decoration: BoxDecoration(
            color: selectedIndex >= index
                ? const Color(0xFF2C4A73)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ==========================================
  // BUILD LABEL
  // ==========================================
  Widget _buildLabel(String text, int index) {
    return GestureDetector(
      onTap: () {
        setState(() {
          selectedIndex = index;
        });
        _saveVibrationToFirestore(index);
      },
      child: Text(
        text,
        style: TextStyle(
            fontWeight: FontWeight.bold,
            color: selectedIndex == index
                ? const Color(0xFF2C4A73)
                : Colors.black54),
      ),
    );
  }
}
