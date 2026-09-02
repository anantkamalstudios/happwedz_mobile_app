import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../profile.dart';

/// ----------------------------------
/// GUEST MODEL (use your existing one)
/// ----------------------------------
class Guest {
  final int? id;
  final String name;
  final String group;
  String status;
  final int companions;
  final String type;
  final String menu;
  final String phoneNumber;
  final String email;

  Guest({
    this.id,
    required this.name,
    required this.group,
    required this.status,
    required this.companions,
    required this.type,
    required this.menu,
    required this.phoneNumber,
    required this.email,
  });

  /// ✅ REQUIRED FOR API
  factory Guest.fromJson(Map<String, dynamic> json) {
    return Guest(
      id: json['id'],
      name: json['name'] ?? '',
      group: json['group'] ?? 'Other',
      status: json['status'] ?? 'Pending',
      companions: json['companions'] ?? 0,
      type: json['type'] ?? 'Adult',
      menu: json['menu'] ?? 'Veg',
      phoneNumber: json['phone_number']?.toString() ?? '',
      email: json['email'] ?? '',
    );
  }
}


/// ----------------------------------
/// MAIN SCREEN
/// ----------------------------------
class GuestListDashboard extends StatefulWidget {
  const GuestListDashboard({Key? key}) : super(key: key);

  @override
  State<GuestListDashboard> createState() => _GuestListDashboardState();
}

class _GuestListDashboardState extends State<GuestListDashboard> {

  Future<bool> isProfileComplete() async {
    final prefs = await SharedPreferences.getInstance();

    final mobile = prefs.getString('user_mobile');
    final venue = prefs.getString('wedding_venue');
    final date = prefs.getString('wedding_date');

    return mobile != null && mobile.isNotEmpty &&
        venue != null && venue.isNotEmpty &&
        date != null && date.isNotEmpty;
  }
  Future<bool> ensureUserReady(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');

    if (token == null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const SignInScreen()),
      );
      return false;
    }

    final complete = await isProfileComplete();

    if (!complete) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileSettingsScreen()),
      );
      return false;
    }

    return true; // ✅ Profile complete → proceed
  }
  // Future<bool> ensureUserReady(BuildContext context) async {
  //   final prefs = await SharedPreferences.getInstance();
  //
  //   final token = prefs.getString('auth_token');
  //   final profileDone = prefs.getBool('profile_completed') ?? false;
  //
  //   if (token == null) {
  //     Navigator.pushReplacement(
  //       context,
  //       MaterialPageRoute(builder: (_) => const SignInScreen()),
  //     );
  //     return false;
  //   }
  //
  //   if (!profileDone) {
  //     Navigator.push(
  //       context,
  //       MaterialPageRoute(builder: (_) => const ProfileSettingsScreen()),
  //     );
  //     return false;
  //   }
  //
  //   return true;
  // }

  List<Guest> guests = [];
  bool isLoading = false;
  Set<int> selectedGuestIds = {};
  Future<Map<String, String>> _getWeddingDetails() async {
    final prefs = await SharedPreferences.getInstance();

    return {
      'family': prefs.getString('family_name') ?? 'Our',
      'bride': prefs.getString('bride_name') ?? '',
      'groom': prefs.getString('groom_name') ?? '',
      'date': prefs.getString('wedding_date') ?? '',
      'venue': prefs.getString('venue') ?? '',
    };
  }

  Widget _buildGuestCard(Guest guest) {
    final statusColor = guest.status == "Attending"
        ? Colors.green
        : guest.status == "Not Attending"
        ? Colors.red
        : Colors.orange;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Checkbox(
          //   value: selectedGuestIds.contains(guest.id),
          //   onChanged: (v) {
          //     setState(() {
          //       v == true
          //           ? selectedGuestIds.add(guest.id!)
          //           : selectedGuestIds.remove(guest.id);
          //     });
          //   },
          // ),

          /// HEADER
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.pink.withOpacity(0.15),
                child: Text(
                  guest.name[0].toUpperCase(),
                  style: const TextStyle(
                      color: Colors.pink, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  guest.name,
                  style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  guest.status,
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          /// INFO ROW
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _infoChip("Group", guest.group),
              _infoChip("Type", guest.type),
              _infoChip("Menu", guest.menu),
              _infoChip("Companions", guest.companions.toString()),
            ],
          ),

          const SizedBox(height: 10),

          /// PHONE
          Row(
            children: [
              const Icon(Icons.phone, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Text(guest.phoneNumber,
                  style: const TextStyle(color: Colors.grey)),
            ],
          ),

          const Divider(height: 24),

          /// ACTIONS
          Row(
            children: [
              /// STATUS DROPDOWN (SAFE)
              SizedBox(
                width: 140,
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: guest.status,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                          value: "Pending", child: Text("Pending")),
                      DropdownMenuItem(
                          value: "Attending", child: Text("Attending")),
                      DropdownMenuItem(
                          value: "Not Attending",
                          child: Text("Not Attending")),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      await updateGuestStatus(guest.id!, v);
                      setState(() => guest.status = v);
                    },
                  ),
                ),
              ),

              const Spacer(),

                IconButton(
                  tooltip: "WhatsApp",
                  icon: Image.asset(
                    'assets/whatsapp.png',
                    width: 30,
                    height: 30,
                  ),
                  onPressed: () async {
                    if (!await ensureUserReady(context)) return;
                    await sendWhatsApp(guest: guest);
                  },
                ),

              IconButton(
                tooltip: "Email",
                icon: const Icon(Icons.email_outlined, color: Colors.blue),
                onPressed: () async {
                  if (!await ensureUserReady(context)) return;

                  final prefs = await SharedPreferences.getInstance();
                  final userId = prefs.getInt('user_id');
                  if (userId == null) return;

                  final details = await _getWeddingDetails();

                  final emailMessage = buildWeddingInvite(
                    familyName: details['family']!,
                    brideName: details['bride']!,
                    groomName: details['groom']!,
                    date: details['date']!,
                    venue: details['venue']!,
                    guestName: guest.name,
                  );

                  await sendGuestEmail(
                    toEmail: guest.email,
                    subject:
                    "Wedding Invitation – ${details['bride']} & ${details['groom']}",
                    message: emailMessage,
                    userId: userId,
                    context: context,
                  );
                },
              ),

              IconButton(
                tooltip: "Delete",
                icon:
                const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: () => deleteGuest(guest.id!),
              ),
            ],
          ),
        ],
      ),
    );
  }


  @override
  void initState() {
    super.initState();
    fetchGuests();
  }

  Future<void> fetchGuests() async {
    setState(() => isLoading = true);

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");
    final userId = prefs.getInt("user_id");

    if (token == null || userId == null) {
      setState(() => isLoading = false);
      return;
    }

    final response = await http.get(
      Uri.parse("https://happywedz.com/api/guestlist/user/$userId"),
      headers: {
        "Authorization": "Bearer $token",
        "Accept": "application/json",
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      if (data["success"] == true) {
        final List list = data["guests"] ?? [];

        setState(() {
          guests = list.map((e) => Guest.fromJson(e)).toList();
        });
      }
    }

    setState(() => isLoading = false);
  }

  String buildWeddingInvite({
    required String familyName,
    required String brideName,
    required String groomName,
    required String date,
    required String venue,
    required String guestName,
  }) {
    return '''
🌸 Wedding Invitation 🌸

We, the *$familyName family*,
warmly invite you to the wedding of

💍 *$brideName & $groomName*

📅 *Date:* $date
📍 *Venue:* $venue

Dear $guestName,
Your presence will truly make our celebration special.

With love,
$familyName Family
''';
  }


  Future<void> sendWhatsApp({required Guest guest}) async {
    final prefs = await SharedPreferences.getInstance();

    final familyName = prefs.getString('family_name') ?? 'Our';
    final brideName = prefs.getString('bride_name') ?? '';
    final groomName = prefs.getString('groom_name') ?? '';
    final date = prefs.getString('wedding_date') ?? '';
    final venue = prefs.getString('venue') ?? '';

    final phone =
    guest.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.isEmpty) return;

    final message = buildWeddingInvite(
      familyName: familyName,
      brideName: brideName,
      groomName: groomName,
      date: date,
      venue: venue,
      guestName: guest.name,
    );

    final encodedMessage = Uri.encodeComponent(message);

    final uri = Uri.parse(
      "https://wa.me/$phone?text=$encodedMessage",
    );

    try {
      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Unable to open WhatsApp")),
      );
    }
  }


  Future<void> sendGuestEmail({
    required String toEmail,
    required String subject,
    required String message,
    required int userId,
    required BuildContext context,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");

    if (token == null) return;

    final response = await http.post(
      Uri.parse(
        "https://happywedz.com/api/guestlist/send-guestlist-email",
      ),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({
        "toEmail": [toEmail],
        "subject": subject,
        "message": message,
        "userId": userId.toString(),
      }),
    );

    if (response.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Email sent")),
      );
    }
  }
  Future<void> deleteGuest(int guestId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");

    if (token == null) return;

    await http.delete(
      Uri.parse("https://happywedz.com/api/guestlist/$guestId"),
      headers: {
        "Authorization": "Bearer $token",
      },
    );

    setState(() {
      guests.removeWhere((g) => g.id == guestId);
    });
  }

  Widget _infoChip(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                color: Colors.grey,
                fontWeight: FontWeight.w500)),
        Text(value,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600)),
      ],
    );
  }

  List<Guest> get _filteredGuests {
    return guests;
  }


  Widget _buildGroupedList() {
    final groups = <String, List<Guest>>{};

    for (final g in guests) {
      groups.putIfAbsent(g.group, () => []).add(g);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: groups.entries.map((entry) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                "${entry.key} (${entry.value.length})",
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            ...entry.value.map(_buildGuestCard),
          ],
        );
      }).toList(),
    );
  }

  Future<void> updateGuestStatus(int guestId, String status) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");

    if (token == null) return;

    await http.put(
      Uri.parse("https://happywedz.com/api/guestlist/$guestId"),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({"status": status}),
    );
  }

  /// ----------------------------------
  /// GROUP GUESTS
  /// ----------------------------------
  Map<String, List<Guest>> get groupedGuests {
    final map = <String, List<Guest>>{};
    for (final g in guests) {
      map.putIfAbsent(g.group, () => []).add(g);
    }
    return map;
  }
  int get totalGuests => guests.length;

  int get totalAdults =>
      guests.where((g) => g.type.toLowerCase() == 'adult').length;

  int get totalChildren =>
      guests.where((g) => g.type.toLowerCase() == 'child').length;

  int get attendingCount =>
      guests.where((g) => g.status == 'Attending').length;

  int get pendingCount =>
      guests.where((g) => g.status == 'Pending').length;

  int get notAttendingCount =>
      guests.where((g) => g.status == 'Not Attending').length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text("Guest List"),
        // actions: [
        //   IconButton(
        //     icon: const Icon(Icons.edit_note),
        //     onPressed: () {
        //       Navigator.push(
        //         context,
        //         MaterialPageRoute(builder: (_) => const MessageTemplateScreen()),
        //       );
        //     },
        //   ),
        //   IconButton(
        //     icon: const Icon(Icons.send),
        //     tooltip: "Bulk WhatsApp",
        //     onPressed: () => sendBulkWhatsApp(),
        //   ),
        //   IconButton(
        //     icon: const Icon(Icons.email),
        //     tooltip: "Bulk Email",
        //     onPressed: () => sendBulkEmail(),
        //   ),
        // ],
      ),

      floatingActionButton: _buildAddGuestButton(),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          _buildStatsRow(),     // 👈 STATS
          Expanded(
            child: guests.isEmpty
                ? const Center(child: Text("No guests found"))
                : _buildGroupedList(),
          ),
        ],
      ),
    );
  }
  Future<void>  sendBulkEmail() async {
    if (selectedGuestIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Select guests first")),
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");
    final userId = prefs.getInt("user_id");

    if (token == null || userId == null) return;

    final selectedGuests =
    guests.where((g) => selectedGuestIds.contains(g.id)).toList();

    final emails =
    selectedGuests.map((g) => g.email).where((e) => e.isNotEmpty).toList();

    if (emails.isEmpty) return;

    final message = await buildDynamicMessage(selectedGuests.first);

    await http.post(
      Uri.parse("https://happywedz.com/api/guestlist/send-guestlist-email"),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({
        "toEmail": emails,
        "subject": "Wedding Invitation",
        "message": message,
        "userId": userId.toString(),
      }),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Bulk email sent")),
    );
  }

  Future<void> sendBulkWhatsApp() async {
    if (selectedGuestIds.isEmpty) return;

    final guestsToSend =
    guests.where((g) => selectedGuestIds.contains(g.id)).toList();

    for (final guest in guestsToSend) {
      final msg = await buildDynamicMessage(guest);
      final encodedMessage = Uri.encodeComponent(msg);
      final phone = guest.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');

      final uri = Uri.parse("https://wa.me/$phone?text=$encodedMessage");

      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      await Future.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<String> buildDynamicMessage(Guest guest) async {
    final prefs = await SharedPreferences.getInstance();

    String template = prefs.getString('invite_template') ?? '';

    return template
        .replaceAll('{{family}}', prefs.getString('family_name') ?? '')
        .replaceAll('{{bride}}', prefs.getString('bride_name') ?? '')
        .replaceAll('{{groom}}', prefs.getString('groom_name') ?? '')
        .replaceAll('{{date}}', prefs.getString('wedding_date') ?? '')
        .replaceAll('{{venue}}', prefs.getString('venue') ?? '')
        .replaceAll('{{guest}}', guest.name);
  }




  Widget _buildAddGuestButton() {
    return FloatingActionButton.extended(
      backgroundColor: Colors.pink,
      icon: const Icon(Icons.person_add, color: Colors.white),
      label: const Text("Add Guest", style: TextStyle(color: Colors.white)),
      onPressed: () async {
        if (!await ensureUserReady(context)) return;

        final added = await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddGuestScreen()),
        );

        if (added == true) {
          fetchGuests(); // 👈 refresh list
        }
      },
    );
  }



  /// ----------------------------------
  /// STATS CARDS
  /// ----------------------------------
  Widget _buildStatsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          _statCard(
            value: totalGuests.toString(),
            title: "Guests",
          ),
          const SizedBox(width: 12),
          _statCard(
            value: totalAdults.toString(),
            title: "Adults",
            subtitle: "Children: $totalChildren",
          ),
          const SizedBox(width: 12),
          _statCard(
            value: attendingCount.toString(),
            title: "Attending",
            subtitle:
            "Pending: $pendingCount\nNot Attending: $notAttendingCount",
          ),
        ],
      ),
    );
  }


  Widget _statCard({
    required String value,
    required String title,
    String? subtitle,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.pink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ]
          ],
        ),
      ),
    );
  }

  /// ----------------------------------
  /// GROUP SECTION
  /// ----------------------------------
  Widget _buildGroupSection(String group, List<Guest> guests) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "$group (${guests.length})",
                style:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          _tableHeader(),
          const Divider(height: 1),
          ...guests.map(_guestRow).toList(),
        ],
      ),
    );
  }

  /// ----------------------------------
  /// TABLE HEADER
  /// ----------------------------------
  Widget _tableHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: const [
          Expanded(flex: 2, child: Text("Guest")),
          Expanded(child: Text("Status")),
          Expanded(child: Text("Comp")),
          Expanded(child: Text("Type")),
          Expanded(child: Text("Menu")),
          Expanded(flex: 2, child: Text("Phone")),
          SizedBox(width: 40),
        ],
      ),
    );
  }

  /// ----------------------------------
  /// GUEST ROW
  /// ----------------------------------
  Widget _guestRow(Guest guest) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(

        children: [
          Expanded(
            flex: 2,
            child: Text(
              guest.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),

          /// Status
          SizedBox(
            width: 140, // 👈 FIXED WIDTH = NO OVERFLOW
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: guest.status,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: "Pending", child: Text("Pending")),
                  DropdownMenuItem(value: "Attending", child: Text("Attending")),
                  DropdownMenuItem(value: "Not Attending", child: Text("Not Attending")),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  await updateGuestStatus(guest.id!, v);
                  setState(() => guest.status = v);
                },
              ),
            ),
          ),

          Expanded(child: Text(guest.companions.toString())),
          Expanded(child: Text(guest.type)),
          Expanded(child: Text(guest.menu)),
          Expanded(flex: 2, child: Text(guest.phoneNumber)),

          /// Actions
          Row(
            children: [
              IconButton(
                onPressed: () {},
                icon: Image.asset(
                  'assets/whatsapp.png',
                  width: 35,
                  height: 35,
                ),
              ),

              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () {},
              ),
            ],
          ),
        ],
      ),
    );
  }
}


class AddGuestScreen extends StatefulWidget {
  const AddGuestScreen({Key? key}) : super(key: key);

  @override
  State<AddGuestScreen> createState() => _AddGuestScreenState();
}

class _AddGuestScreenState extends State<AddGuestScreen> {
  final _formKey = GlobalKey<FormState>();

  String name = '';
  String email = '';
  String phone = '';
  String group = 'Family';
  String type = 'Adult';
  String menu = 'Veg';
  int companions = 0;
  String seat = '';

  bool isSaving = false;

  Future<void> _saveGuest() async {
    if (!_formKey.currentState!.validate()) return;

    _formKey.currentState!.save();

    setState(() => isSaving = true);

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token");
    final userId = prefs.getInt("user_id");

    if (token == null || userId == null) {
      Navigator.pop(context);
      return;
    }

    final payload = {
      "userId": userId,
      "name": name,
      "email": email,
      "phone_number": phone,
      "group": group,
      "type": type,
      "menu": menu,
      "companions": companions,
      "seat_number": seat,
      "status": "Pending",
    };

    final response = await http.post(
      Uri.parse("https://happywedz.com/api/guestlist"),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode(payload),
    );

    setState(() => isSaving = false);

    if (response.statusCode == 200 || response.statusCode == 201) {
      Navigator.pop(context, true); // 👈 SUCCESS
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to add guest")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Add Guest"),
        backgroundColor: Colors.pink,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              _input("Guest Name", onSaved: (v) => name = v!),
              _input("Email", onSaved: (v) => email = v!, type: TextInputType.emailAddress),
              _input("Phone", onSaved: (v) => phone = v!, type: TextInputType.phone),

              _dropdown("Group", group, ["Family", "Friends", "Colleagues", "Other"],
                      (v) => setState(() => group = v)),

              _dropdown("Type", type, ["Adult", "Child"],
                      (v) => setState(() => type = v)),

              _dropdown("Menu", menu, ["Veg", "NonVeg", "All"],
                      (v) => setState(() => menu = v)),

              _input("Companions", onSaved: (v) => companions = int.tryParse(v!) ?? 0,
                  type: TextInputType.number),

              _input("Seat Number", onSaved: (v) => seat = v!, required: false),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.pink,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: isSaving ? null : _saveGuest,
                  child: isSaving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Save Guest",
                      style: TextStyle(fontSize: 16, color: Colors.white)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  /// ---------------- UI HELPERS ----------------
  Widget _input(
      String label, {
        required Function(String?) onSaved,
        TextInputType type = TextInputType.text,
        bool required = true,
      }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        keyboardType: type,
        validator: (v) =>
        required && (v == null || v.isEmpty) ? "Required" : null,
        onSaved: onSaved,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _dropdown(
      String label,
      String value,
      List<String> items,
      Function(String) onChanged,
      ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: value,
        items: items
            .map((e) =>
            DropdownMenuItem(value: e, child: Text(e)))
            .toList(),
        onChanged: (v) => onChanged(v!),
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}


class MessageTemplateScreen extends StatefulWidget {
  const MessageTemplateScreen({Key? key}) : super(key: key);

  @override
  State<MessageTemplateScreen> createState() => _MessageTemplateScreenState();
}

class _MessageTemplateScreenState extends State<MessageTemplateScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadTemplate();
  }

  Future<void> _loadTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    _controller.text = prefs.getString('invite_template') ??
        '''We, the family of {{family}},
warmly invite you to the wedding of
{{bride}} & {{groom}}

Date: {{date}}
Venue: {{venue}}

Your presence means a lot to us.''';
  }

  Future<void> _saveTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('invite_template', _controller.text);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Edit Invite Message")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                maxLines: null,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: "Edit your invitation message",
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _saveTemplate,
              child: const Text("Save Template"),
            )
          ],
        ),
      ),
    );
  }
}