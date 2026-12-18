    // import 'package:flutter/material.dart';

import 'core/core.dart';
import 'core/config/api_config.dart';
// import 'package:intl/intl.dart';
//
// /// Example: wire this from your button:
// /// onPressed: () {
// ///   Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(vendorName: 'Moonlight Entertainments')));
// /// }
//
// import 'package:flutter/material.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'package:intl/intl.dart';
// import 'package:firebase_core/firebase_core.dart';
// //
// // class ChatPage extends StatefulWidget {
// //   final String vendorId;     // vendor unique id
// //   final String vendorName;   // vendor name
// //
// //   const ChatPage({
// //     Key? key,
// //     required this.vendorId,
// //     required this.vendorName,
// //   }) : super(key: key);
// //
// //   @override
// //   State<ChatPage> createState() => _ChatPageState();
// // }
// //
// // class _ChatPageState extends State<ChatPage> {
// //   final TextEditingController _controller = TextEditingController();
// //   final ScrollController _scrollController = ScrollController();
// //   final Color accent = const Color(0xFFE91E63);
// //
// //   String currentUserId = "user_123"; // you can replace this with your logged-in user id
// //
// //   /// Collection path: chats/{chatId}/messages/{message}
// //   /// chatId is generated using both ids (user_vendor)
// //   String get chatId =>
// //       currentUserId.hashCode <= widget.vendorId.hashCode
// //           ? '${currentUserId}_${widget.vendorId}'
// //           : '${widget.vendorId}_${currentUserId}';
// //
// //   void _sendMessage() async {
// //     final text = _controller.text.trim();
// //     if (text.isEmpty) return;
// //
// //     final msg = {
// //       "text": text,
// //       "senderId": currentUserId,
// //       "timestamp": FieldValue.serverTimestamp(),
// //     };
// //
// //     await FirebaseFirestore.instance
// //         .collection("chats")
// //         .doc(chatId)
// //         .collection("messages")
// //         .add(msg);
// //
// //     _controller.clear();
// //     _scrollToBottom();
// //   }
// //
// //   void _scrollToBottom() {
// //     Future.delayed(const Duration(milliseconds: 300), () {
// //       if (_scrollController.hasClients) {
// //         _scrollController.animateTo(
// //           _scrollController.position.maxScrollExtent + 80,
// //           duration: const Duration(milliseconds: 300),
// //           curve: Curves.easeOut,
// //         );
// //       }
// //     });
// //   }
// //
// //   Widget _buildMessageBubble(Map<String, dynamic> data, bool isMe) {
// //     final time = data['timestamp'] != null
// //         ? DateFormat('hh:mm a')
// //         .format((data['timestamp'] as Timestamp).toDate())
// //         : '';
// //     final radius = const Radius.circular(12);
// //     final bubbleColor = isMe ? accent.withValues(alpha: 0.95) : Colors.grey.shade200;
// //     final textColor = isMe ? Colors.white : Colors.black87;
// //
// //     return Container(
// //       margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
// //       alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
// //       child: Container(
// //         padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
// //         decoration: BoxDecoration(
// //           color: bubbleColor,
// //           borderRadius: BorderRadius.only(
// //             topLeft: radius,
// //             topRight: radius,
// //             bottomLeft: isMe ? radius : const Radius.circular(0),
// //             bottomRight: isMe ? const Radius.circular(0) : radius,
// //           ),
// //           boxShadow: [
// //             BoxShadow(color: Colors.black12, blurRadius: 2, offset: const Offset(0, 1))
// //           ],
// //         ),
// //         child: Column(
// //           crossAxisAlignment: CrossAxisAlignment.end,
// //           children: [
// //             Text(data['text'] ?? '', style: TextStyle(color: textColor, fontSize: 15)),
// //             const SizedBox(height: 6),
// //             Text(time, style: TextStyle(color: textColor.withValues(alpha: 0.8), fontSize: 11)),
// //           ],
// //         ),
// //       ),
// //     );
// //   }
// //
// //   Widget _buildMessageList() {
// //     return StreamBuilder<QuerySnapshot>(
// //       stream: FirebaseFirestore.instance
// //           .collection("chats")
// //           .doc(chatId)
// //           .collection("messages")
// //           .orderBy("timestamp", descending: false)
// //           .snapshots(),
// //       builder: (context, snapshot) {
// //         if (!snapshot.hasData) {
// //           return const Center(child: CircularProgressIndicator());
// //         }
// //         final messages = snapshot.data!.docs;
// //         return ListView.builder(
// //           controller: _scrollController,
// //           padding: const EdgeInsets.only(top: 8, bottom: 8),
// //           itemCount: messages.length,
// //           itemBuilder: (context, index) {
// //             final data = messages[index].data() as Map<String, dynamic>;
// //             final isMe = data['senderId'] == currentUserId;
// //             return _buildMessageBubble(data, isMe);
// //           },
// //         );
// //       },
// //     );
// //   }
// //
// //   Widget _buildInputBar() {
// //     return SafeArea(
// //       top: false,
// //       child: Container(
// //         padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
// //         color: Colors.white,
// //         child: Row(
// //           children: [
// //             IconButton(
// //               icon: const Icon(Icons.attach_file),
// //               color: Colors.grey.shade700,
// //               onPressed: () {},
// //             ),
// //             Expanded(
// //               child: Container(
// //                 padding: const EdgeInsets.symmetric(horizontal: 12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.grey.shade100,
// //                   borderRadius: BorderRadius.circular(24),
// //                   border: Border.all(color: Colors.grey.shade200),
// //                 ),
// //                 child: Row(
// //                   children: [
// //                     Expanded(
// //                       child: TextField(
// //                         controller: _controller,
// //                         textCapitalization: TextCapitalization.sentences,
// //                         decoration: const InputDecoration(
// //                           hintText: "Write a message...",
// //                           border: InputBorder.none,
// //                         ),
// //                         onSubmitted: (_) => _sendMessage(),
// //                       ),
// //                     ),
// //                     IconButton(
// //                       icon: const Icon(Icons.emoji_emotions_outlined),
// //                       onPressed: () {},
// //                     )
// //                   ],
// //                 ),
// //               ),
// //             ),
// //             const SizedBox(width: 8),
// //             Container(
// //               decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
// //               child: IconButton(
// //                 icon: const Icon(Icons.send, color: Colors.white),
// //                 onPressed: _sendMessage,
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }
// //
// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: Colors.white,
// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         elevation: 1,
// //         leading: IconButton(
// //           icon: const Icon(Icons.arrow_back, color: Colors.black87),
// //           onPressed: () => Navigator.pop(context),
// //         ),
// //         titleSpacing: 0,
// //         title: Row(
// //           children: [
// //             CircleAvatar(
// //               radius: 18,
// //               backgroundColor: Colors.grey.shade300,
// //               child: const Icon(Icons.person, color: Colors.white),
// //             ),
// //             const SizedBox(width: 12),
// //             Expanded(
// //               child: Column(
// //                 crossAxisAlignment: CrossAxisAlignment.start,
// //                 children: [
// //                   Text(widget.vendorName,
// //                       style: const TextStyle(
// //                           color: Colors.black87,
// //                           fontSize: 16,
// //                           fontWeight: FontWeight.w600)),
// //                   const SizedBox(height: 2),
// //                   Text("Typically replies in a few hours",
// //                       style:
// //                       TextStyle(color: Colors.grey.shade600, fontSize: 12)),
// //                 ],
// //               ),
// //             ),
// //             IconButton(
// //               icon: Icon(Icons.call, color: accent),
// //               onPressed: () {},
// //             ),
// //           ],
// //         ),
// //       ),
// //       body: Column(
// //         children: [
// //           Expanded(child: _buildMessageList()),
// //           Divider(height: 0, color: Colors.grey.shade200),
// //           _buildInputBar(),
// //         ],
// //       ),
// //     );
// //   }
// // }
//
//
// import 'package:flutter/material.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
//
// import 'package:flutter/material.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'package:intl/intl.dart';
//
// class ChatPage extends StatefulWidget {
//   final String currentUid; // logged-in user/vendor uid
//   final String otherUid;   // the other party's uid
//   final String otherName;  // display name
//
//   const ChatPage({
//     Key? key,
//     required this.currentUid,
//     required this.otherUid,
//
//     required this.otherName,
//   }) : super(key: key);
//
//   @override
//   State<ChatPage> createState() => _ChatPageState();
// }
//
// class _ChatPageState extends State<ChatPage> {
//   final TextEditingController _controller = TextEditingController();
//   final ScrollController _scrollController = ScrollController();
//   final firestore = FirebaseFirestore.instance;
//   late final String chatId;
//
//   @override
//   void initState() {
//     super.initState();
//     chatId = makeChatId(widget.currentUid, widget.otherUid);
//     _markMessagesRead();
//   }
//
//   static String makeChatId(String a, String b) =>
//       a.hashCode <= b.hashCode ? '${a}_$b' : '${b}_$a';
//
//   Future<void> _ensureChatDocExists() async {
//     final chatRef = firestore.collection('chats').doc(chatId);
//     final snap = await chatRef.get();
//     if (!snap.exists) {
//       await chatRef.set({
//         'participants': [widget.currentUid, widget.otherUid],
//         'lastMessage': '',
//         'lastUpdated': FieldValue.serverTimestamp(),
//         'unread': {widget.currentUid: 0, widget.otherUid: 0},
//       });
//     }
//   }
//
//   Future<void> _sendMessage() async {
//     final text = _controller.text.trim();
//     if (text.isEmpty) return;
//
//     await _ensureChatDocExists();
//
//     final msgRef = firestore
//         .collection('chats')
//         .doc(chatId)
//         .collection('messages')
//         .doc();
//
//     final data = {
//       'text': text, // ✅ corrected here
//       'senderId': widget.currentUid,
//       'receiverId': widget.otherUid,
//       'timestamp': FieldValue.serverTimestamp(),
//       'readBy': [widget.currentUid],
//     };
//
//     final batch = firestore.batch();
//     batch.set(msgRef, data);
//
//     // update main chat document
//     final chatRef = firestore.collection('chats').doc(chatId);
//     batch.update(chatRef, {
//       'lastMessage': text,
//       'lastUpdated': FieldValue.serverTimestamp(),
//       'unread.${widget.otherUid}': FieldValue.increment(1),
//     });
//
//     await batch.commit();
//
//     _controller.clear();
//     _scrollToBottom();
//   }
//
//   void _scrollToBottom() {
//     Future.delayed(const Duration(milliseconds: 250), () {
//       if (_scrollController.hasClients) {
//         _scrollController.animateTo(
//           _scrollController.position.maxScrollExtent + 80,
//           duration: const Duration(milliseconds: 250),
//           curve: Curves.easeOut,
//         );
//       }
//     });
//   }
//
//   Future<void> _markMessagesRead() async {
//     final chatRef = firestore.collection('chats').doc(chatId);
//     await chatRef.set({
//       'unread': {widget.currentUid: 0}
//     }, SetOptions(merge: true));
//   }
//
//   Widget _buildMessageItem(DocumentSnapshot doc) {
//     final data = doc.data()! as Map<String, dynamic>;
//     final isMe = data['senderId'] == widget.currentUid;
//     final ts = data['timestamp'] as Timestamp?;
//     final timeStr =
//     ts != null ? DateFormat('hh:mm a').format(ts.toDate()) : '';
//
//     return Align(
//       alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
//       child: Container(
//         margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
//         padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
//         decoration: BoxDecoration(
//           color: isMe ? Colors.pink.shade400 : Colors.grey.shade200,
//           borderRadius: BorderRadius.circular(12),
//         ),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.end,
//           children: [
//             Text(
//               data['text'] ?? '', // ✅ message text
//               style: TextStyle(
//                   color: isMe ? Colors.white : Colors.black87, fontSize: 15),
//             ),
//             const SizedBox(height: 6),
//             Text(
//               timeStr,
//               style: TextStyle(
//                   color:
//                   (isMe ? Colors.white : Colors.black87).withValues(alpha: 0.8),
//                   fontSize: 11),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final messagesQuery = firestore
//         .collection('chats')
//         .doc(chatId)
//         .collection('messages')
//         .orderBy('timestamp', descending: false);
//
//     return Scaffold(
//       appBar: AppBar(
//         title: Text(widget.otherName),
//         // backgroundColor: Colors.pink,
//       ),
//       body: Container(
//         decoration: const BoxDecoration(
//           gradient: LinearGradient(
//             begin: Alignment.topCenter,
//             end: Alignment.bottomCenter,
//             colors: [
//               Color(0xFFFF69B4),
//               Color(0xFFFFB6C1),
//               Colors.white,
//             ],
//             stops: [0.0, 0.3, 0.6],
//           ),
//         ),
//         child: Column(
//           children: [
//             Expanded(
//               child: StreamBuilder<QuerySnapshot>(
//                 stream: messagesQuery.snapshots(),
//                 builder: (context, snap) {
//                   if (!snap.hasData) {
//                     return const Center(child: CircularProgressIndicator());
//                   }
//
//                   final docs = snap.data!.docs;
//
//                   if (docs.isEmpty) {
//                     return const Center(child: Text("No messages yet."));
//                   }
//
//                   return ListView.builder(
//                     controller: _scrollController,
//                     itemCount: docs.length,
//                     itemBuilder: (context, index) =>
//                         _buildMessageItem(docs[index]),
//                   );
//                 },
//               ),
//             ),
//             SafeArea(
//               child: Container(
//                 padding:
//                 const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
//                 color: Colors.white,
//                 child: Row(
//                   children: [
//                     IconButton(
//                         onPressed: () {},
//                         icon: const Icon(Icons.attach_file)),
//                     Expanded(
//                       child: TextField(
//                         controller: _controller,
//                         decoration: const InputDecoration(
//                           hintText: 'Type a message',
//                           border: InputBorder.none,
//                         ),
//                         onSubmitted: (_) => _sendMessage(),
//                       ),
//                     ),
//                     IconButton(
//                       icon: const Icon(Icons.send, color: Colors.pink),
//                       onPressed: _sendMessage,
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
//
//
//   class _Message {
//     final String text;
//     final bool isMe;
//     final DateTime time;
//     _Message({required this.text, required this.isMe, required this.time});
//   }
//
//
//
//   // mogalnik96@gmail.com N@123,7887
//
// ///////////////////////////////////////////////////////////////////////////
// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:intl/intl.dart';
// import 'dart:convert';
// import 'package:http/http.dart' as http;
// import 'dart:convert';
// import 'package:http/http.dart' as http;
// import 'package:shared_preferences/shared_preferences.dart';
// import 'dart:convert';
// import 'package:http/http.dart' as http;
// import 'package:shared_preferences/shared_preferences.dart';
// import 'dart:convert';
// import 'package:http/http.dart' as http;
// import 'package:shared_preferences/shared_preferences.dart';
//
// class ChatService {
//   static const String baseUrl = "https://happywedz.com/api/messages/user";
//
//   // -----------------------------------------
//   // GET HEADERS WITH CORRECT TOKEN
//   // -----------------------------------------
//   static Future<Map<String, String>> _headers() async {
//     final prefs = await SharedPreferences.getInstance();
//     final token = prefs.getString("auth_token") ?? "";   // FIXED 🔥
//
//     print("TOKEN USED → $token");
//
//     return {
//       "Accept": "application/json",
//       "Authorization": "Bearer $token",
//     };
//   }
//
//   // -----------------------------------------
//   // 1️⃣ CREATE OR GET CONVERSATION
//   // -----------------------------------------
//   static Future<int?> createOrGetConversation({
//     required int vendorId,
//   }) async {
//     final prefs = await SharedPreferences.getInstance();
//     final userId = prefs.getInt("user_id");
//
//     final url = Uri.parse("$baseUrl/conversations");
//
//     final response = await http.post(
//       url,
//       headers: await _headers(),
//       body: {
//         "vendorId": vendorId.toString(),
//         "userId": userId.toString(),
//       },
//     );
//
//     print("STATUS CODE → ${response.statusCode}");
//     print("Conversation Response RAW → ${response.body}");
//
//     // Accept ALL valid status codes 2xx
//     if (response.statusCode < 200 || response.statusCode >= 300) {
//       print("❌ Invalid status → ${response.statusCode}");
//       return null;
//     }
//
//     final js = jsonDecode(response.body);
//     print("Conversation Response DECODED → $js");
//
//     // Normal response → { "id": 5, ... }
//     if (js["id"] != null) {
//       print("✅ Conversation ID found → ${js["id"]}");
//       return js["id"];
//     }
//
//     // Sometimes wrapped → { "conversation": { "id": 5 } }
//     if (js["conversation"]?["id"] != null) {
//       print("✅ Conversation ID found in conversation → ${js["conversation"]["id"]}");
//       return js["conversation"]["id"];
//     }
//
//     // Sometimes API returns → { "data": { "conversation": { "id": 5 } } }
//     if (js["data"]?["conversation"]?["id"] != null) {
//       print("✅ Conversation ID found in data.conversation → ${js["data"]["conversation"]["id"]}");
//       return js["data"]["conversation"]["id"];
//     }
//
//     print("❌ Conversation ID not found in JSON structure");
//     return null;
//   }
//
//
//   // -----------------------------------------
//   // 2️⃣ FETCH MESSAGES
//   // -----------------------------------------
//   static Future<List<dynamic>> fetchMessages(int conversationId) async {
//     final url = Uri.parse("$baseUrl/conversations/$conversationId/messages");
//
//     final res = await http.get(url, headers: await _headers());
//
//     print("STATUS → ${res.statusCode}");
//     print("MESSAGES RAW → ${res.body}");
//
//     if (res.statusCode < 200 || res.statusCode > 299) return [];
//
//     final js = jsonDecode(res.body);
//
//     // Case A: API returns a LIST directly
//     if (js is List) return js;
//
//     // Case B: { messages: [] }
//     if (js["messages"] is List) return js["messages"];
//
//     // Case C: { data: [] }
//     if (js["data"] is List) return js["data"];
//
//     // Case D: No messages
//     return [];
//   }
//
//   // -----------------------------------------
//   // 3️⃣ SEND MESSAGE
//   // -----------------------------------------
//   static Future<bool> sendMessage({
//     required int conversationId,
//     required int senderId,
//     required int receiverId,
//     required String message,
//   }) async {
//     final url = Uri.parse(
//       "$baseUrl/conversations/$conversationId/messages",
//     );
//
//     final res = await http.post(
//       url,
//       headers: await _headers(),
//       body: {
//         "senderId": senderId.toString(),
//         "receiverId": receiverId.toString(),
//         "senderType": "user",
//         "receiverType": "vendor",
//         "message": message,
//       },
//     );
//
//     print("Send Msg API → ${res.body}");
//
//     return res.statusCode == 200;
//   }
//
//   static Future<bool> sendPricingRequest({
//     required int vendorId,
//     required String firstName,
//     required String lastName,
//     required String email,
//     required String phone,
//     required String eventDate,
//     required String message,
//   }) async {
//     final url = Uri.parse("https://happywedz.com/request-pricing");
//
//     final res = await http.post(
//       url,
//       headers: {
//         "Accept": "application/json",
//         "Content-Type": "application/json",
//       },
//       body: jsonEncode({
//         "vendorId": vendorId,
//         "firstName": firstName,
//         "lastName": lastName,
//         "email": email,
//         "phone": phone,
//         "eventDate": eventDate,
//         "message": message,
//       }),
//     );
//
//     print("PRICING REQUEST → ${res.body}");
//
//     return res.statusCode == 200 || res.statusCode == 201;
//   }
// }
//
// class ChatPage extends StatefulWidget {
//   final int currentUid;
//   final int otherUid;
//   final String otherName;
//   final int vendorId;
//
//   const ChatPage({
//     super.key,
//     required this.currentUid,
//     required this.otherUid,
//     required this.otherName,
//     required this.vendorId,
//   });
//
//   @override
//   State<ChatPage> createState() => _ChatPageState();
// }
//
// class _ChatPageState extends State<ChatPage> {
//   final TextEditingController controller = TextEditingController();
//   final ScrollController scroll = ScrollController();
//
//   List messages = [];
//   int? conversationId;
//   Timer? timer;
//
//   @override
//   void initState() {
//     super.initState();
//     initChat();
//   }
//
//   // INITIAL CHAT SETUP
//   Future<void> initChat() async {
//     print("🔄 initChat() started...");
//
//     conversationId = await ChatService.createOrGetConversation(
//       vendorId: widget.vendorId,
//     );
//
//     if (conversationId == null) {
//       print("❌ No conversation ID!");
//       return;
//     }
//
//     print("✅ Conversation ID = $conversationId");
//
//     await fetchMessages();
//
//     timer = Timer.periodic(const Duration(seconds: 2), (_) {
//       fetchMessages();
//     });
//   }
//
//   // FETCH MESSAGES + FIRST TIME LOGIC
//   Future<void> fetchMessages() async {
//     print("🔄 FETCHING MESSAGES...");
//
//     if (conversationId == null) return;
//
//     final msg = await ChatService.fetchMessages(conversationId!);
//
//     // ⭐ FIRST TIME CHAT — NO OLD MESSAGES
//     if (messages.isEmpty && msg.isEmpty) {
//       print("✨ FIRST TIME CHAT FOR THIS USER");
//
//       await sendFirstTimePricingRequest();
//     }
//
//     setState(() => messages = msg);
//
//     Future.delayed(const Duration(milliseconds: 200), () {
//       if (scroll.hasClients) {
//         scroll.jumpTo(scroll.position.maxScrollExtent);
//       }
//     });
//   }
//
//   // FIRST TIME PRICING REQUEST + TEMPLATE MESSAGE
//   Future<void> sendFirstTimePricingRequest() async {
//     final prefs = await SharedPreferences.getInstance();
//
//     final fullName = prefs.getString("user_name") ?? "";
//     final email = prefs.getString("user_email") ?? "";
//     final phone = prefs.getString("user_phone") ?? "";
//
//     final firstName = fullName.split(" ").first;
//     final lastName = fullName.split(" ").length > 1
//         ? fullName.split(" ").last
//         : "";
//
//     print("📩 Sending Pricing Request for FIRST TIME user");
//
//     await ChatService.sendPricingRequest(
//       vendorId: widget.vendorId,
//       firstName: firstName,
//       lastName: lastName,
//       email: email,
//       phone: phone,
//       eventDate: "2025-12-01", // you can make dynamic
//       message:
//       "Customer is initiating chat for pricing & availability request.",
//     );
//
//     // SEND Auto Template Message
//     final template =
//         "Hi ${widget.otherName}, I'm interested in booking your services for my event. Could you confirm availability and share a quotation?";
//
//     await ChatService.sendMessage(
//       conversationId: conversationId!,
//       senderId: widget.currentUid,
//       receiverId: widget.otherUid,
//       message: template,
//     );
//   }
//
//   // SEND NORMAL MESSAGE
//   Future<void> sendMsg() async {
//     final text = controller.text.trim();
//     if (text.isEmpty) return;
//
//     controller.clear();
//
//     print("➡ Sending user message: $text");
//
//     await ChatService.sendMessage(
//       conversationId: conversationId!,
//       senderId: widget.currentUid,
//       receiverId: widget.otherUid,
//       message: text,
//     );
//
//     fetchMessages();
//   }
//
//   @override
//   void dispose() {
//     timer?.cancel();
//     super.dispose();
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: Text(widget.otherName),
//       ),
//       body: Column(
//         children: [
//           Expanded(
//             child: ListView.builder(
//               controller: scroll,
//               itemCount: messages.length,
//               itemBuilder: (context, i) {
//                 final msg = messages[i];
//                 final isMe = msg["senderId"] == widget.currentUid;
//
//                 final time = DateFormat("hh:mm a")
//                     .format(DateTime.parse(msg["createdAt"]));
//
//                 return Align(
//                   alignment: isMe
//                       ? Alignment.centerRight
//                       : Alignment.centerLeft,
//                   child: Container(
//                     padding: const EdgeInsets.all(12),
//                     margin: const EdgeInsets.symmetric(
//                         vertical: 6, horizontal: 12),
//                     decoration: BoxDecoration(
//                       color: isMe
//                           ? Colors.pink
//                           : Colors.grey.shade200,
//                       borderRadius: BorderRadius.circular(10),
//                     ),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.end,
//                       children: [
//                         Text(
//                           msg["message"],
//                           style: TextStyle(
//                             color: isMe
//                                 ? Colors.white
//                                 : Colors.black,
//                           ),
//                         ),
//                         SizedBox(height: 5),
//                         Text(
//                           time,
//                           style: TextStyle(
//                             fontSize: 11,
//                             color: isMe
//                                 ? Colors.white70
//                                 : Colors.black54,
//                           ),
//                         )
//                       ],
//                     ),
//                   ),
//                 );
//               },
//             ),
//           ),
//
//           // INPUT FIELD
//           SafeArea(
//             child: Container(
//               padding: EdgeInsets.all(8),
//               child: Row(
//                 children: [
//                   Expanded(
//                     child: TextField(
//                       controller: controller,
//                       decoration: InputDecoration(
//                           hintText: "Type a message...",
//                           border: InputBorder.none),
//                     ),
//                   ),
//                   IconButton(
//                     icon: Icon(Icons.send, color: Colors.pink),
//                     onPressed: sendMsg,
//                   )
//                 ],
//               ),
//             ),
//           )
//         ],
//       ),
//     );
//   }
// }
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:happy_wedz/profile.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One row in the inbox list — mirrors `normalizeConversation` in the
/// source's `userDashboard/messages/Messages.jsx`.
class ConversationSummary {
  ConversationSummary({
    required this.id,
    required this.vendorId,
    required this.vendorName,
    this.vendorImage,
    this.lastMessagePreview = '',
    this.lastMessageAt,
    this.unreadCount = 0,
  });

  final int id;
  final int vendorId;
  String vendorName;
  String? vendorImage;
  final String lastMessagePreview;
  final DateTime? lastMessageAt;
  final int unreadCount;

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    final vendor = json['vendor'] is Map
        ? Map<String, dynamic>.from(json['vendor'])
        : const <String, dynamic>{};
    return ConversationSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      vendorId: (json['vendorId'] as num?)?.toInt() ?? 0,
      vendorName: (vendor['businessName'] ?? vendor['name'] ?? 'Vendor').toString(),
      vendorImage: (vendor['profileImage'] ?? vendor['image'])?.toString(),
      lastMessagePreview: (json['lastMessagePreview'] ?? '').toString(),
      lastMessageAt: _parseDate(
        json['lastMessageAt'] ?? json['updatedAt'] ?? json['createdAt'],
      ),
      unreadCount: (json['userUnreadCount'] as num?)?.toInt() ?? 0,
    );
  }
}

// ---------------------------
// ChatService (all APIs)
// ---------------------------
class ChatService {
  static const String baseUrl = "${ApiConfig.apiBase}/messages/user";

  // --------------------------
  // 🔐 GET TOKEN HEADER
  // --------------------------
  static Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("auth_token") ?? "";

    // AUDIT FIX (security): printing the raw JWT leaked the whole session
    // into the device log. Only presence is logged now.
    debugPrint(token.isEmpty ? "⚠️ No auth token stored" : "🔐 Auth token present");

    return {
      "Accept": "application/json",
      "Authorization": "Bearer $token",
    };
  }

  // --------------------------
  // 0️⃣ LIST CONVERSATIONS — GET messages/user/conversations
  // (`services/api/messagesApi.js`'s `getConversations`). Previously never
  // called anywhere in this app — the inbox screen just showed a hardcoded
  // empty state regardless of whether real conversations existed.
  // --------------------------
  static Future<List<ConversationSummary>> fetchConversations() async {
    final url = Uri.parse("$baseUrl/conversations");
    final res = await http.get(url, headers: await _headers());

    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }

    final decoded = jsonDecode(res.body);
    final List list = decoded is List
        ? decoded
        : (decoded is Map
            ? (decoded['data'] ?? decoded['conversations'] ?? const [])
            : const []);

    var conversations = list
        .whereType<Map>()
        .map((e) => ConversationSummary.fromJson(Map<String, dynamic>.from(e)))
        .where((c) => c.vendorId != 0)
        .toList();

    // Enrich any conversation whose `vendor` object didn't come embedded —
    // same customer-facing endpoint every other vendor screen in this app
    // already uses, not the vendor-only admin API.
    final missingVendorIds = conversations
        .where((c) => c.vendorName == 'Vendor' || c.vendorImage == null)
        .map((c) => c.vendorId)
        .toSet();
    if (missingVendorIds.isNotEmpty) {
      final details = await Future.wait(
        missingVendorIds.map((id) => _fetchVendorSummary(id)),
      );
      final byId = {
        for (final d in details)
          if (d != null) d.$1: d.$2,
      };
      for (final c in conversations) {
        final v = byId[c.vendorId];
        if (v == null) continue;
        if (c.vendorName == 'Vendor') c.vendorName = v.$1;
        c.vendorImage ??= v.$2;
      }
    }

    // Deduplicate by vendor, keep the most recent thread, sum unread counts —
    // mirrors `deduplicateConversations` in the source.
    final byVendor = <int, ConversationSummary>{};
    for (final c in conversations) {
      final existing = byVendor[c.vendorId];
      if (existing == null) {
        byVendor[c.vendorId] = c;
        continue;
      }
      final existingTime = existing.lastMessageAt;
      final currentTime = c.lastMessageAt;
      final combinedUnread = existing.unreadCount + c.unreadCount;
      final keepCurrent = existingTime == null ||
          (currentTime != null && currentTime.isAfter(existingTime));
      final kept = keepCurrent ? c : existing;
      byVendor[c.vendorId] = ConversationSummary(
        id: kept.id,
        vendorId: kept.vendorId,
        vendorName: kept.vendorName,
        vendorImage: kept.vendorImage,
        lastMessagePreview: kept.lastMessagePreview,
        lastMessageAt: kept.lastMessageAt,
        unreadCount: combinedUnread,
      );
    }

    conversations = byVendor.values.toList()
      ..sort((a, b) {
        final at = a.lastMessageAt;
        final bt = b.lastMessageAt;
        if (at == null && bt == null) return 0;
        if (at == null) return 1;
        if (bt == null) return -1;
        return bt.compareTo(at);
      });
    return conversations;
  }

  /// (name, image) for one vendor, via the same `GET vendor-services/:id`
  /// endpoint and field-priority order used across the app (see
  /// `vendordetailsscreen.dart`'s `_buildServiceCard`/`_resolveImageUrl`).
  //
  // 2026-12-17: `vendor-services/:id` takes a SERVICE id, but this is given a
  // VENDOR id, so the inbox showed some other business's name and photo
  // (checked live: vendor 96138 "Alkas Makeover" came back as "Carpe Diem").
  // Now uses `GET vendor/:id` like the website's inbox (Messages.jsx,
  // vendorsApi.getVendorById). The old body is kept below as
  // _fetchVendorSummaryOld.
  static Future<(int, (String, String?))?> _fetchVendorSummary(int vendorId) async {
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.apiBase}/vendor/$vendorId'),
        headers: await _headers(),
      );
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map) return null;
      final vendor = decoded['data'] is Map ? decoded['data'] as Map : decoded;
      final id = (vendor['id'] as num?)?.toInt();
      if (id != null && id != vendorId) return null;

      final name = (vendor['businessName'] ?? vendor['name'])?.toString().trim();
      if (name == null || name.isEmpty) return null;
      final image =
          (vendor['profileImage'] ?? vendor['image'] ?? vendor['logo'])
              ?.toString()
              .trim();
      return (
        vendorId,
        (name, image == null || image.isEmpty ? null : image),
      );
    } catch (_) {
      return null;
    }
  }

  // Old lookup (wrong id kind), kept for reference:
  // static Future<(int, (String, String?))?> _fetchVendorSummaryOld(int vendorId) async {
  //   try {
  //     final res = await http.get(
  //       Uri.parse('${ApiConfig.apiBase}/vendor-services/$vendorId'),
  //       headers: await _headers(),
  //     );
  //     if (res.statusCode != 200) return null;
  //     final decoded = jsonDecode(res.body);
  //     final service = decoded is Map
  //         ? (decoded['data'] is Map ? decoded['data'] : decoded)
  //         : <String, dynamic>{};
  //     final attributes = service['attributes'] ?? {};
  //     final vendor = service['vendor'] ?? {};
  //
  //     final name = (vendor['businessName'] ??
  //             attributes['vendor_name'] ??
  //             attributes['Name'])
  //         ?.toString();
  //     if (name == null || name.isEmpty) return null;
  //
  //     String image = '';
  //     final media = service['media'];
  //     if (media is List && media.isNotEmpty) {
  //       final first = media[0];
  //       image = first is String ? first : (first['url'] ?? '').toString();
  //     } else if (media is String) {
  //       image = media;
  //     } else if (media is Map && media['coverImage'] != null) {
  //       image = media['coverImage'].toString();
  //     }
  //     if (image.isEmpty) {
  //       final portfolio = attributes['Portfolio'] ??
  //           attributes['portfolio_urls'] ??
  //           attributes['portfolio'] ??
  //           '';
  //       if (portfolio is String && portfolio.isNotEmpty) {
  //         image = portfolio.split('|').first;
  //       }
  //     }
  //
  //     return (vendorId, (name, image.isEmpty ? null : image));
  //   } catch (_) {
  //     return null;
  //   }
  // }

  // --------------------------
  // 1️⃣ CREATE / GET CONVERSATION
  // --------------------------
  static Future<int?> createOrGetConversation({
    required int vendorId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt("user_id");

    final url = Uri.parse("$baseUrl/conversations");

    debugPrint("➡ POST CreateConversation: $url");

    final response = await http.post(
      url,
      headers: await _headers(),
      body: {
        "vendorId": vendorId.toString(),
        "userId": userId.toString(),
      },
    );

    debugPrint("⬅ STATUS CODE → ${response.statusCode}");
    // AUDIT FIX (security): response bodies carry user data and are readable
    // via `adb logcat` in a release build — debug only.
    if (kDebugMode) debugPrint("⬅ RAW → ${response.body}");

    if (response.statusCode < 200 || response.statusCode >= 300) {
      debugPrint("❌ Failed to create conversation");
      return null;
    }

    final js = jsonDecode(response.body);

    if (js["id"] != null) return js["id"];
    if (js["conversation"]?["id"] != null) return js["conversation"]["id"];
    if (js["data"]?["conversation"]?["id"] != null) {
      return js["data"]["conversation"]["id"];
    }

    debugPrint("❌ Conversation ID not found!");
    return null;
  }

  // --------------------------
  // 2️⃣ FETCH MESSAGES
  // --------------------------
  // static Future<List<dynamic>> fetchMessages(int conversationId) async {
  //   final url = Uri.parse("$baseUrl/conversations/$conversationId/messages");
  //
  //   debugPrint("➡ GET Messages: $url");
  //
  //   final res = await http.get(url, headers: await _headers());
  //
  //   debugPrint("⬅ STATUS → ${res.statusCode}");
  //   if (kDebugMode) debugPrint("⬅ RAW MESSAGES → ${res.body}");
  //
  //   if (res.statusCode != 200) return [];
  //
  //   final js = jsonDecode(res.body);
  //
  //   if (js is List) return js;
  //   if (js["messages"] is List) return js["messages"];
  //   if (js["data"] is List) return js["data"];
  //
  //   return [];
  // }
  static Future<List<dynamic>> fetchMessages(int conversationId) async =>
      await tryFetchMessages(conversationId) ?? [];

  /// Same as [fetchMessages] but returns null when the request fails
  /// (non-200, bad JSON, no network), so the screen can keep what it
  /// already shows instead of wiping the chat on one bad poll.
  static Future<List<dynamic>?> tryFetchMessages(int conversationId) async {
    final url = Uri.parse("$baseUrl/conversations/$conversationId/messages");

    debugPrint("➡ GET Messages: $url");

    try {
      final res = await http.get(url, headers: await _headers());

      debugPrint("⬅ STATUS → ${res.statusCode}");
      if (kDebugMode) debugPrint("⬅ RAW MESSAGES → ${res.body}");

      if (res.statusCode != 200) return null;

      final js = jsonDecode(res.body);

      if (js is List) return js;
      if (js is Map && js["messages"] is List) return js["messages"];
      if (js is Map && js["data"] is List) return js["data"];

      return [];
    } catch (e) {
      debugPrint("⚠️ fetchMessages failed: $e");
      return null;
    }
  }

  // --------------------------
  // 3️⃣ SEND MESSAGE
  // --------------------------
  static Future<bool> sendMessage({
    required int conversationId,
    required int senderId,
    required int receiverId,
    required String message,
  }) async {
    final url =
    Uri.parse("$baseUrl/conversations/$conversationId/messages");

    debugPrint("➡ POST SendMessage: $url");
    debugPrint("   BODY: senderId=$senderId receiverId=$receiverId message=$message");

    final res = await http.post(
      url,
      headers: await _headers(),
      body: {
        "senderId": senderId.toString(),
        "receiverId": receiverId.toString(),
        "senderType": "user",
        "receiverType": "vendor",
        "message": message,
      },
    );

    if (kDebugMode) debugPrint("⬅ SEND MSG RESPONSE → ${res.body}");
    return res.statusCode == 200 || res.statusCode == 201;
  }

  // --------------------------
  // 4️⃣ PRICING REQUEST
  // --------------------------
  static Future<bool> sendPricingRequest({
    required int vendorId,
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String eventDate,
    required String message,
  }) async {
    // AUDIT FIX: this previously hit `${ApiConfig.baseUrl}/request-pricing`
    // (`happywedz.com/request-pricing`, the marketing page) instead of the
    // `/api` route, so every request silently "succeeded" against HTML while
    // nothing was recorded. Confirmed live: `POST ${ApiConfig.apiBase}
    // /request-pricing` with this exact body returns 201 with a JSON
    // `{message, request: {...}}` — this is the same endpoint the website's
    // `PricingModal.jsx` posts to.
    final url = Uri.parse("${ApiConfig.apiBase}/request-pricing");

    debugPrint("[PRICING] POST $url");
    debugPrint("[PRICING] vendorId=$vendorId eventDate=$eventDate");

    final headers = await _headers();
    headers["Content-Type"] = "application/json";

    final res = await http.post(
      url,
      headers: headers,
      body: jsonEncode({
        "vendorId": vendorId,
        "firstName": firstName,
        "lastName": lastName,
        "email": email,
        "phone": phone,
        "eventDate": eventDate,
        "message": message,
      }),
    );

    if (kDebugMode) debugPrint("[PRICING] response ${res.statusCode} ${res.body}");

    final contentType = res.headers['content-type'] ?? '';
    final ok = (res.statusCode == 200 || res.statusCode == 201) &&
        contentType.contains('application/json');

    if (!ok) {
      debugPrint(
        '[PRICING] request was NOT accepted '
        '(status ${res.statusCode}, content-type "$contentType").',
      );
    }

    return ok;
  }
}

// ---------------------------
// ChatPage (UI + logic)
// ---------------------------
class ChatPage extends StatefulWidget {
  final int currentUid;
  final int otherUid;
  final String otherName;
  final int vendorId;

  const ChatPage({
    super.key,
    required this.currentUid,
    required this.otherUid,
    required this.otherName,
    required this.vendorId,
  });

  /// The conversation on screen right now, so a push for it is not shown
  /// on top of it (PushService). Null when no chat is open.
  static int? activeConversationId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController controller = TextEditingController();
  final ScrollController scroll = ScrollController();

  List messages = [];
  int? conversationId;
  Timer? timer;

  bool pricingSent = false;
  bool firstTimeCheckDone = false;

  @override
  void initState() {
    super.initState();
    initChat();
  }

  //----------------------------------------------------------------------
  // PROFILE COMPLETE CHECK
  //----------------------------------------------------------------------
  Future<bool> isProfileComplete() async {
    final prefs = await SharedPreferences.getInstance();

    final phone = prefs.getString("user_mobile") ?? "";
    final venue = prefs.getString("wedding_venue") ?? "";
    final date = prefs.getString("wedding_date") ?? "";

    debugPrint("🔍 PROFILE CHECK → phone:$phone   venue:$venue   date:$date");

    return phone.isNotEmpty && venue.isNotEmpty && date.isNotEmpty;
  }

  //----------------------------------------------------------------------
  // SHOW POPUP IF PROFILE NOT COMPLETE
  //----------------------------------------------------------------------
  Future<void> showProfilePopup() async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text("Complete Your Profile"),
        content: const Text(
            "To continue chatting, please complete your profile details."),
        actions: [
          TextButton(
            child: const Text("Go to Profile"),
            onPressed: () async {
              Navigator.pop(context);

              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ProfileSettingsScreen()),
              );

              debugPrint("🔄 Returned from profile — restarting chat setup...");
              initChat();
            },
          )
        ],
      ),
    );
  }

  //----------------------------------------------------------------------
  // INITIAL CHAT SETUP
  //----------------------------------------------------------------------
  Future<void> initChat() async {
    debugPrint("🔄 initChat() started...");

    conversationId = await ChatService.createOrGetConversation(
      vendorId: widget.vendorId,
    );
    if (mounted) ChatPage.activeConversationId = conversationId;

    if (conversationId == null) {
      debugPrint("❌ No conversation ID!");
      return;
    }

    debugPrint("✅ Conversation ID = $conversationId");

    if (!mounted) return;

    await fetchMessages();

    // timer = Timer.periodic(const Duration(seconds: 2), (_) {
    //   fetchMessages();
    // });
    // initChat() runs again after "Go to Profile", which used to start a
    // second timer on top of the first one (polls stacked up each time).
    timer?.cancel();
    if (!mounted) return;
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      fetchMessages();
    });
  }

  bool _fetching = false;
  // Set when the user sends a message, so the next successful fetch shows it
  // even if that fetch was the timer's rather than sendMsg's own.
  bool _scrollAfterSend = false;

  /// True when the list is already at (or very close to) the bottom, so a
  /// new message can follow the user down without yanking them away from
  /// older messages they scrolled up to read.
  bool get _isNearBottom {
    if (!scroll.hasClients) return true;
    final pos = scroll.position;
    return pos.maxScrollExtent - pos.pixels < 120;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  //----------------------------------------------------------------------
  // FETCH MESSAGES + FIRST TIME LOGIC
  //----------------------------------------------------------------------
  Future<void> fetchMessages({bool forceScroll = false}) async {
    if (conversationId == null) return;
    // A slow response could overlap the next 2s tick; skip instead of
    // piling up requests.
    if (_fetching) return;
    _fetching = true;

    debugPrint("🔄 fetchMessages() conversationId=$conversationId");

    // final result = await ChatService.fetchMessages(conversationId!);
    final List<dynamic>? fetched;
    try {
      fetched = await ChatService.tryFetchMessages(conversationId!);
    } finally {
      _fetching = false;
    }
    if (!mounted) return;
    // A failed poll used to return [] and blank the whole chat until the
    // next good one. Keep what is on screen instead.
    if (fetched == null) return;
    final List<dynamic> result = fetched;

    bool isFirstTimeChat = messages.isEmpty && result.isEmpty;

    // setState(() => messages = result);
    final bool firstLoad = messages.isEmpty;
    final bool hasNew = result.length > messages.length;
    final bool wasNearBottom = _isNearBottom;
    setState(() => messages = result);
    if (forceScroll || _scrollAfterSend ||
        (hasNew && (firstLoad || wasNearBottom))) {
      _scrollAfterSend = false;
      _scrollToBottom();
    }

    //-------------------------------------------------------------
    // FIRST TIME CHAT → Check profile → Send pricing + template
    //-------------------------------------------------------------
    if (isFirstTimeChat && !firstTimeCheckDone) {
      firstTimeCheckDone = true;
      debugPrint("✨ First-time chat detected");

      final complete = await isProfileComplete();
      if (!mounted) return;
      if (!complete) {
        await showProfilePopup();
        return;
      }

      if (!pricingSent) {
        await sendFirstTimePricingRequest();
      }
    }

    //-------------------------------------------------------------
    // Auto-scroll to bottom
    //-------------------------------------------------------------
    // This jumped to the bottom on EVERY 2s poll, so the user could never
    // scroll up to read older messages. Scrolling now happens above, only
    // when a new message arrives (or after the user sends one).
    // Future.delayed(const Duration(milliseconds: 200), () {
    //   if (scroll.hasClients) {
    //     scroll.jumpTo(scroll.position.maxScrollExtent);
    //   }
    // });
  }

  //----------------------------------------------------------------------
  // FIRST-TIME PRICING REQUEST + TEMPLATE MESSAGE
  //----------------------------------------------------------------------
  Future<void> sendFirstTimePricingRequest() async {
    pricingSent = true;

    final prefs = await SharedPreferences.getInstance();

    final fullName = prefs.getString("user_name") ?? "";
    final email = prefs.getString("user_email") ?? "";
    final phone = prefs.getString("user_mobile") ?? "";
    final venue = prefs.getString("wedding_venue") ?? "";
    final date = prefs.getString("wedding_date") ?? "";

    final firstName = fullName.split(" ").first;
    final lastName =
    fullName.split(" ").length > 1 ? fullName.split(" ").last : "";

    debugPrint("📩 Sending FIRST-TIME pricing request...");

    // AUDIT NOTE: the result was discarded, so a rejected pricing request left
    // no trace at all. It is now at least recorded — a user-facing message is
    // deliberately NOT added here because the endpoint itself is broken (see
    // `ChatService.sendPricingRequest`); telling the user "that failed" on
    // every single send would be worse than the current silence until the
    // backend route is confirmed.
    final pricingAccepted = await ChatService.sendPricingRequest(
      vendorId: widget.vendorId,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      eventDate: date,
      message: "Looking for pricing and availability for event in $venue on $date.",
    );
    if (!pricingAccepted) {
      debugPrint('⚠️ Pricing request was not recorded by the server.');
    }

    //-------------------------------------------------------------
    // PUT TEMPLATE INSIDE TEXT BOX (USER CAN EDIT + SEND)
    //-------------------------------------------------------------
    final template =
        "Hi ${widget.otherName},\n"
        "I'm planning my event in $venue on $date.\n"
        // "I'm interested in your services."
        // 2026-12-17: the two lines ran together ("services.Could").
        "I'm interested in your services.\n"
        "Could you please confirm availability and share pricing details?";


    controller.text = template;
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );

    debugPrint("⌨️ Template with line breaks loaded in typing box.");

  }

  //----------------------------------------------------------------------
  // NORMAL SEND MESSAGE
  //----------------------------------------------------------------------
  // Future<void> sendMsg() async {
  //   final text = controller.text.trim();
  //   if (text.isEmpty) return;
  //
  //   controller.clear();
  //
  //   print("➡ Sending user message: $text");
  //
  //   await ChatService.sendMessage(
  //     conversationId: conversationId!,
  //     senderId: widget.currentUid,
  //     receiverId: widget.otherUid,
  //     message: text,
  //   );
  //
  //   fetchMessages();
  // }
  Future<void> sendMsg() async {
    final text = controller.text.trim();
    if (text.isEmpty) return;

    // 🚫 HARD STOP if conversation not ready
    if (conversationId == null) {
      AppSnackbar.info(context, "Chat is starting, please wait...");
      return;
    }

    controller.clear();

    debugPrint("➡ Sending user message: $text");
    debugPrint("🧠 Using conversationId = $conversationId");

    await ChatService.sendMessage(
      conversationId: conversationId!, // SAFE NOW
      senderId: widget.currentUid,
      receiverId: widget.otherUid,
      message: text,
    );

    // fetchMessages();
    _scrollAfterSend = true;
    fetchMessages(forceScroll: true);
  }

  //----------------------------------------------------------------------
  // UI STARTS HERE
  //----------------------------------------------------------------------
  @override
  void dispose() {
    timer?.cancel();
    if (ChatPage.activeConversationId == conversationId) {
      ChatPage.activeConversationId = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // Moments+ style pink bar (theme default was a white bar).
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        title: Text(widget.otherName),
      ),
      body: Column(
        children: [
          //-------------------------------------------------------
          // CHAT LIST
          //-------------------------------------------------------
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: messages.length,
              itemBuilder: (context, i) {
                // final msg = messages[i];
                // final isMe = msg["senderId"] == widget.currentUid;
                //
                // final time = DateFormat("hh:mm a")
                //     .format(DateTime.parse(msg["createdAt"]));
                final raw = messages[i];
                final Map msg = raw is Map ? raw : const {};

                // Website (Messages.jsx) decides the side by senderType.
                // Comparing senderId alone put a vendor's reply on the user's
                // side whenever the vendor's id equalled this user's id
                // (users and vendors are separate tables, so ids collide).
                final senderType =
                    (msg["senderType"] ?? "").toString().toLowerCase();
                final isMe = senderType.isNotEmpty
                    ? senderType == "user"
                    : msg["senderId"]?.toString() ==
                        widget.currentUid.toString();

                final text =
                    (msg["message"] ?? msg["text"] ?? "").toString();

                // Server sends UTC; show it in the phone's time zone.
                final createdAt =
                    DateTime.tryParse((msg["createdAt"] ?? "").toString());
                final time = createdAt == null
                    ? ""
                    : DateFormat("hh:mm a").format(createdAt.toLocal());

                return Align(
                  alignment:
                  isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    margin:
                    const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                    decoration: BoxDecoration(
                      color: isMe ? Colors.pink : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          // msg["message"],
                          text,
                          style: TextStyle(
                            color: isMe ? Colors.white : Colors.black,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          time,
                          style: TextStyle(
                            fontSize: 11,
                            color:
                            isMe ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          //-------------------------------------------------------
          // MESSAGE INPUT BOX
          //-------------------------------------------------------
          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(8),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 5,       // you can increase if needed
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: "Type a message...",
                      ),
                    )

                  ),
                  IconButton(
                    icon: const Icon(Icons.send, color: Colors.pink),
                    onPressed: sendMsg,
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


