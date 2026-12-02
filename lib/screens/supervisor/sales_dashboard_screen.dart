import 'package:flutter/material.dart';

import 'reopen_requests_screen.dart';

class SalesDashboardScreen extends StatelessWidget {
  const SalesDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة تحكم الإدارة (مؤقت)'),
        backgroundColor: Colors.blueAccent,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.dashboard, size: 80, color: Colors.blueAccent),
              const SizedBox(height: 20),
              const Text(
                'تم تسجيل الدخول بنجاح كـ مشرف/مدير.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const Text(
                'هذه شاشة توجيه افتراضية.',
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('طلبات إعادة فتح اليوم'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ReopenRequestsScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
