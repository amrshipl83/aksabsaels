import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Supervisor queue of pending workday-reopen requests for THEIR OWN team.
///
/// Display only: every approve/reject goes through the server callables
/// (cashback/workday-reopen, codebase `workday`), which re-check the
/// supervision link and the slot state inside a transaction. The UI never
/// decides eligibility — it renders the server verdict.
class ReopenRequestsScreen extends StatefulWidget {
  const ReopenRequestsScreen({super.key});

  @override
  State<ReopenRequestsScreen> createState() => _ReopenRequestsScreenState();
}

class _ReopenRequestsScreenState extends State<ReopenRequestsScreen> {
  String? _managerId;
  String? _loadError;
  bool _busySlot = false;
  String? _busySlotId;

  @override
  void initState() {
    super.initState();
    _resolveManager();
  }

  Future<void> _resolveManager() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        setState(() => _loadError = 'يجب تسجيل الدخول أولًا');
        return;
      }
      final snap = await FirebaseFirestore.instance
          .collection('managers')
          .where('uid', isEqualTo: uid)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) {
        setState(() => _loadError = 'هذا الحساب غير مسجل كمشرف');
        return;
      }
      setState(() => _managerId = snap.docs.first.id);
    } catch (_) {
      setState(() => _loadError = 'تعذّر تحميل بيانات المشرف — حاول لاحقًا');
    }
  }

  String _newRequestId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    final rnd = Random.secure();
    final suffix = List.generate(16, (_) => chars[rnd.nextInt(chars.length)]).join();
    return '${DateTime.now().millisecondsSinceEpoch}-$suffix';
  }

  Future<void> _decide(String slotId, bool approve) async {
    String? reason;
    if (!approve && mounted) {
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final ctrl = TextEditingController();
          return AlertDialog(
            title: const Text('سبب الرفض (اختياري)'),
            content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'اكتب السبب…')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('رفض الطلب')),
            ],
          );
        },
      );
      if (reason == null) return; // dialog dismissed
    }
    setState(() {
      _busySlot = true;
      _busySlotId = slotId;
    });
    try {
      final fn = approve ? 'approveWorkdayReopen' : 'rejectWorkdayReopen';
      final payload = <String, dynamic>{'requestId': _newRequestId(), 'slotId': slotId};
      if (!approve && (reason ?? '').isNotEmpty) payload['reason'] = reason;
      final res = await FirebaseFunctions.instance.httpsCallable(fn).call(payload);
      final data = Map<String, dynamic>.from(res.data as Map);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approve
            ? '✅ تمت الموافقة — يمكن للمندوب فتح اليوم مرة واحدة'
            : 'تم تسجيل الرفض — لن يُفتح اليوم'),
      ));
      debugPrint('reopen verdict: $data');
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('❌ ${e.message ?? e.code}')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('❌ تعذّر إرسال القرار — حاول لاحقًا')));
    } finally {
      if (mounted) {
        setState(() {
          _busySlot = false;
          _busySlotId = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات إعادة فتح اليوم')),
      body: _loadError != null
          ? Center(child: Text(_loadError!))
          : _managerId == null
              ? const Center(child: CircularProgressIndicator())
              : StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('workday_reopen_requests')
                      .where('supervisorId', isEqualTo: _managerId)
                      .snapshots(),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return const Center(child: Text('تعذّر تحميل الطلبات — تحقق من الاتصال'));
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final pending = snap.data!.docs.where((d) {
                      final data = d.data() as Map<String, dynamic>?;
                      return data != null && data['status'] == 'pending';
                    }).toList();
                    if (pending.isEmpty) {
                      return const Center(child: Text('لا توجد طلبات معلّقة لفريقك 🎉'));
                    }
                    return ListView.builder(
                      itemCount: pending.length,
                      itemBuilder: (context, i) {
                        final doc = pending[i];
                        final data = doc.data() as Map<String, dynamic>;
                        final busy = _busySlot && _busySlotId == doc.id;
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: ListTile(
                            title: Text('مندوب: ${data['repCode'] ?? '—'}'),
                            subtitle: Text('اليوم: ${data['dayKey'] ?? '—'}'),
                            trailing: busy
                                ? const SizedBox(
                                    width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.check_circle, color: Colors.green),
                                        tooltip: 'موافقة',
                                        onPressed: () => _decide(doc.id, true),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.cancel, color: Colors.red),
                                        tooltip: 'رفض',
                                        onPressed: () => _decide(doc.id, false),
                                      ),
                                    ],
                                  ),
                          ),
                        );
                      },
                    );
                  },
                ),
    );
  }
}
