import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // --- STATUS INDEPENDEN ---
  bool isOn = true;
  bool isConnected = true;
  int batteryLevel = 75;
  
  // Firebase akan mengupdate ini secara realtime
  String activeWarning = "CENTER";
  String currentType = "HORN";
  
  Map<String, dynamic>? userData;
  bool isLoading = true;

  // ========== WARNA KONSTANTA ==========
  static const Color deepNavy = Color(0xFF2C4A73);
  static const Color mutedRed = Color(0xFF8B0000);

  @override
  void initState() {
    super.initState();
    _fetchProfile();
    _listenRealtimeFromFirebase();
  }

  @override
  void dispose() {
    super.dispose();
  }

  // ==========================
  // 🔥 REALTIME FROM FIRESTORE
  // ==========================
  void _listenRealtimeFromFirebase() {
    FirebaseFirestore.instance
        .collection('events')
        .orderBy('created_at', descending: true)
        .limit(1)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.docs.isNotEmpty && mounted) {
        final data = snapshot.docs.first.data();
        
        setState(() {
          activeWarning = data['direction'] ?? "CENTER";
          currentType = data['type'] ?? "HORN";
          
          if (data['battery_level'] != null) {
            batteryLevel = data['battery_level'];
          }
          if (data['is_connected'] != null) {
            isConnected = data['is_connected'];
          }
          if (data['is_on'] != null) {
            isOn = data['is_on'];
          }
        });
      }
    });
  }

  // ==========================
  // 🔥 FETCH PROFILE FROM FIRESTORE
  // ==========================
  Future<void> _fetchProfile() async {
    try {
      User? user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        setState(() => isLoading = false);
        return;
      }

      DocumentSnapshot profile = await FirebaseFirestore.instance
          .collection('user_profiles')
          .doc(user.uid)
          .get();

      if (profile.exists) {
        setState(() {
          userData = profile.data() as Map<String, dynamic>;
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      debugPrint("Error loading profile: $e");
      setState(() => isLoading = false);
    }
  }

  // ==========================
  // TOGGLE SWITCH WITH CONFIRMATION
  // ==========================
  Future<void> _toggleSwitch(bool value) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Confirm Connection"),
        content: const Text("Are you sure you want to connect this device?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("No", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Yes",
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await FirebaseFirestore.instance.collection('device_status').doc('main').set({
          'is_on': value,
          'is_connected': value,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        
        setState(() {
          isOn = value;
          isConnected = value;
        });
      } catch (e) {
        debugPrint("Error updating device status: $e");
        setState(() {
          isOn = value;
          isConnected = value;
        });
      }
    }
  }

  // ==========================
  // BATTERY ICON
  // ==========================
  IconData _getBatteryIcon() {
    if (batteryLevel >= 90) return Icons.battery_full;
    if (batteryLevel >= 70) return Icons.battery_6_bar;
    if (batteryLevel >= 50) return Icons.battery_5_bar;
    if (batteryLevel >= 30) return Icons.battery_3_bar;
    if (batteryLevel >= 15) return Icons.battery_2_bar;
    return Icons.battery_alert;
  }

  // ==========================
  // BUILD ALERT BOX - BESAR DAN MENONJOL
  // ==========================
  Widget _buildAlertBox(
      String title, IconData icon, String direction, String type) {
    bool isActive = (activeWarning == direction);
    
    Color activeColor;
    if (currentType == "SIREN") {
      activeColor = Colors.red;
    } else {
      activeColor = Colors.amber.shade700;
    }
    
    Color inactiveColor = Colors.grey.shade400;

    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 200,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isActive ? activeColor.withOpacity(0.12) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? activeColor : Colors.grey.shade300,
            width: isActive ? 3 : 1.5,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: activeColor.withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: isActive ? 1.1 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: Icon(icon,
                  size: 48, color: isActive ? activeColor : inactiveColor),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                color: isActive ? activeColor : Colors.grey.shade700,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                gradient: isActive
                    ? LinearGradient(
                        colors: [activeColor, activeColor.withOpacity(0.8)],
                      )
                    : null,
                color: isActive ? null : inactiveColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                currentType,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (isActive && currentType == "SIREN")
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.5),
                        blurRadius: 4,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ==========================
  // BUILD HEADER
  // ==========================
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [deepNavy, Color(0xFF1B2E4A)],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.safety_check,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Hello,",
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text(
                  isLoading
                      ? "Loading..."
                      : (userData?['full_name'] ??
                          userData?['username'] ??
                          "User"),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Battery di header
          Row(
            children: [
              Icon(
                _getBatteryIcon(),
                color: Colors.green,
                size: 20,
              ),
              const SizedBox(width: 6),
              Text(
                "$batteryLevel%",
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),

            const SizedBox(height: 20),

            // ========== SECTION TITLE ==========
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Text(
                    "Navigation Direction",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: deepNavy,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: currentType == "SIREN"
                          ? Colors.red.shade50
                          : Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: currentType == "SIREN"
                                ? Colors.red
                                : Colors.amber.shade700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          currentType,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: currentType == "SIREN"
                                ? Colors.red
                                : Colors.amber.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ========== ALERT BOXES (BESAR) ==========
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _buildAlertBox("LEFT", Icons.arrow_back_ios, "LEFT", "HORN"),
                  const SizedBox(width: 12),
                  _buildAlertBox(
                      "CENTER", Icons.warning, "CENTER", currentType),
                  const SizedBox(width: 12),
                  _buildAlertBox(
                      "RIGHT", Icons.arrow_forward_ios, "RIGHT", "HORN"),
                ],
              ),
            ),

            const Spacer(),
            
            // ========== SYSTEM CONTROL (BAWAH) ==========
            Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Status Connected dengan indikator
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isConnected
                            ? Colors.green.shade50
                            : mutedRed.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: isConnected
                              ? Colors.green.shade200
                              : mutedRed.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isConnected ? Colors.green : mutedRed,
                              boxShadow: [
                                BoxShadow(
                                  color: (isConnected ? Colors.green : mutedRed)
                                      .withOpacity(0.5),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isConnected
                                ? "DEVICE CONNECTED"
                                : "DEVICE DISCONNECTED",
                            style: TextStyle(
                              color: isConnected
                                  ? Colors.green.shade700
                                  : mutedRed,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Switch
                    Switch(
                      value: isOn,
                      onChanged: _toggleSwitch,
                      activeThumbColor: Colors.white,
                      activeTrackColor: Colors.green.shade500,
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: Colors.grey.shade400,
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}