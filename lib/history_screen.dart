import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String filter = "ALL";
  bool isSelectionMode = false;
  List<String> selectedDocuments = [];

  // --- FUNGSI UNTUK MENDAPATKAN ICON ARAH ---
  IconData _getDirectionIcon(String direction) {
    if (direction == "LEFT") return Icons.arrow_back;
    if (direction == "RIGHT") return Icons.arrow_forward;
    return Icons.adjust;
  }

  // --- FUNGSI FORMAT TIME DARI FIREBASE ---
  String _formatTime(DateTime time) {
    return "${time.hour.toString().padLeft(2, '0')}.${time.minute.toString().padLeft(2, '0')}, ${time.day}/${time.month}/${time.year}";
  }

  // --- FUNGSI HAPUS DATA YANG DIPILIH ---
  Future<void> _deleteSelected() async {
    if (selectedDocuments.isEmpty) return;

    // Konfirmasi hapus
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete History"),
        content: Text(
          "Are you sure you want to delete ${selectedDocuments.length} item(s)?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Hapus semua dokumen yang dipilih
      final batch = FirebaseFirestore.instance.batch();
      for (String docId in selectedDocuments) {
        batch
            .delete(FirebaseFirestore.instance.collection('events').doc(docId));
      }
      await batch.commit();

      // Reset selection mode
      setState(() {
        isSelectionMode = false;
        selectedDocuments.clear();
      });

      // Tampilkan snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${selectedDocuments.length} item(s) deleted"),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // --- FUNGSI HAPUS SEMUA RIWAYAT ---
  Future<void> _deleteAll() async {
    // Konfirmasi hapus semua
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Delete All History"),
        content: const Text(
          "Are you sure you want to delete ALL history? This action cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete All"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Ambil semua dokumen dan hapus satu per satu
      final snapshot =
          await FirebaseFirestore.instance.collection('events').get();

      final batch = FirebaseFirestore.instance.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("All history deleted"),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // --- APP BAR DENGAN SELECTION MODE ---
  PreferredSizeWidget _buildAppBar() {
    if (isSelectionMode) {
      return AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () {
            setState(() {
              isSelectionMode = false;
              selectedDocuments.clear();
            });
          },
        ),
        title: Text("${selectedDocuments.length} selected"),
        actions: [
          if (selectedDocuments.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _deleteSelected,
            ),
        ],
        backgroundColor: const Color(0xFF2C4A73),
        foregroundColor: Colors.white,
      );
    } else {
      return AppBar(
        title: const Text("HISTORY"),
        automaticallyImplyLeading: false,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == "delete_all") {
                _deleteAll();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: "delete_all",
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep, color: Colors.red),
                    SizedBox(width: 8),
                    Text("Delete All History"),
                  ],
                ),
              ),
            ],
          ),
        ],
        backgroundColor: const Color(0xFF2C4A73),
        foregroundColor: Colors.white,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: Column(
        children: [
          const SizedBox(height: 20),

          // --- FILTER BUTTON ---
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _filterBtn("ALL"),
              _filterBtn("HORN"),
              _filterBtn("SIREN")
            ],
          ),

          const Divider(thickness: 2),

          // --- STREAM FIREBASE ---
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('events')
                  .orderBy('created_at', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Text(
                      "No data",
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  );
                }

                var docs = snapshot.data!.docs;
                var filteredDocs = filter == "ALL"
                    ? docs
                    : docs.where((d) {
                        final data = d.data() as Map<String, dynamic>;
                        return data['type'] == filter;
                      }).toList();

                if (filteredDocs.isEmpty) {
                  return Center(
                    child: Text(
                      "No ${filter == "ALL" ? "data" : filter} data",
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filteredDocs.length,
                  itemBuilder: (context, index) {
                    final doc = filteredDocs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final String docId = doc.id;

                    final String type = data['type'] ?? "UNKNOWN";
                    final String direction = data['direction'] ?? "CENTER";
                    final bool isSiren = (type == "SIREN");

                    DateTime time;
                    if (data['created_at'] is Timestamp) {
                      time = (data['created_at'] as Timestamp).toDate();
                    } else if (data['timestamp'] is Timestamp) {
                      time = (data['timestamp'] as Timestamp).toDate();
                    } else {
                      time = DateTime.now();
                    }

                    String formattedTime = _formatTime(time);
                    String duration = data['intensity'] != null
                        ? "${data['intensity']} s"
                        : (data['duration'] != null
                            ? "${data['duration']} s"
                            : "1.00 s");

                    final bool isSelected = selectedDocuments.contains(docId);

                    return GestureDetector(
                      onLongPress: () {
                        setState(() {
                          isSelectionMode = true;
                          if (!selectedDocuments.contains(docId)) {
                            selectedDocuments.add(docId);
                          }
                        });
                      },
                      onTap: () {
                        if (isSelectionMode) {
                          setState(() {
                            if (selectedDocuments.contains(docId)) {
                              selectedDocuments.remove(docId);
                              if (selectedDocuments.isEmpty) {
                                isSelectionMode = false;
                              }
                            } else {
                              selectedDocuments.add(docId);
                            }
                          });
                        }
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 15, vertical: 5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.blue.shade50
                              : Colors.grey[200],
                          borderRadius: BorderRadius.circular(8),
                          border: isSelected
                              ? Border.all(color: Colors.blue, width: 2)
                              : null,
                        ),
                        child: ListTile(
                          leading: isSelectionMode
                              ? Icon(
                                  isSelected
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isSelected ? Colors.blue : Colors.grey,
                                )
                              : const Icon(
                                  Icons.notifications_none_rounded,
                                  size: 35,
                                ),
                          title: Row(
                            children: [
                              Text(
                                type,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isSiren
                                        ? Colors.red
                                        : Colors.blue[900]),
                              ),
                              const SizedBox(width: 10),
                              Text(formattedTime,
                                  style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Row(
                              children: [
                                Icon(
                                  isSiren ? Icons.warning : Icons.campaign,
                                  size: 16,
                                  color: isSiren
                                      ? Colors.red
                                      : Colors.amber.shade700,
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  _getDirectionIcon(direction),
                                  size: 16,
                                  color: Colors.grey[700],
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  direction,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                      color: Colors.grey[800]),
                                ),
                              ],
                            ),
                          ),
                          trailing: IntrinsicWidth(
                            child: Row(
                              children: [
                                const VerticalDivider(
                                    color: Colors.black,
                                    thickness: 1,
                                    indent: 10,
                                    endIndent: 10),
                                Text(duration,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- FILTER BUTTON ---
  Widget _filterBtn(String label) {
    bool isSelected = filter == label;
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor:
            isSelected ? const Color(0xFF2C4A73) : Colors.grey[300],
        foregroundColor: isSelected ? Colors.white : Colors.black,
      ),
      onPressed: () => setState(() => filter = label),
      child: Text(label),
    );
  }
}
