import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kStorageKey = 'expenses_v1';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> _expenses = [];
  late Future<void> _init;

  @override
  void initState() {
    super.initState();
    _init = _load();
  }

  Future<void> _load() async {
    _expenses = await _LocalStorage.getExpenses();
    // Sort newest first
    _expenses.sort(
      (a, b) => ((b['timestamp'] ?? 0) as int).compareTo(
        (a['timestamp'] ?? 0) as int,
      ),
    );
    setState(() {});
  }

  Map<String, List<Map<String, dynamic>>> _groupByMonth(
    List<Map<String, dynamic>> list,
  ) {
    final Map<String, List<Map<String, dynamic>>> groups = {};
    for (final e in list) {
      final ts = (e['timestamp'] ?? 0) as int;
      final dt = DateTime.fromMillisecondsSinceEpoch(ts);
      final key = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      groups.putIfAbsent(key, () => []).add(e);
    }
    return groups;
  }

  String _monthTitle(String key) {
    final parts = key.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    const names = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${names[month - 1]} $year';
  }

  String _formatAmount(num v) => '₹ ${v.toStringAsFixed(2)}';

  String _formatDT(Map<String, dynamic> e) {
    // Prefer stored strings if present
    final d = e['date'] as String?; // e.g. 04/09/2025
    final t = e['time'] as String?; // e.g. 14:30
    if (d != null && t != null) return '$d • $t';

    // Fallback to timestamp conversion
    final ts = (e['timestamp'] ?? 0) as int;
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    final date =
        '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    final time =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return '$date • $time';
  }

  double _sum(List<Map<String, dynamic>> items) {
    return items.fold<double>(
      0.0,
      (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0.0),
    );
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Clear all history?'),
            content: const Text('This will remove all saved expenses.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Clear'),
              ),
            ],
          ),
    );
    if (ok == true) {
      await _LocalStorage.saveExpenses([]);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('History cleared')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Clear all',
            icon: const Icon(Icons.delete_outline),
            onPressed: _expenses.isEmpty ? null : _clearAll,
          ),
        ],
      ),
      body: FutureBuilder(
        future: _init,
        builder: (context, snapshot) {
          if (_expenses.isEmpty) {
            return const Center(child: Text('No expenses yet'));
          }

          final grouped = _groupByMonth(_expenses);
          // Sort groups by month descending (newest first)
          final keys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: keys.length,
            itemBuilder: (context, idx) {
              final key = keys[idx];
              final items = grouped[key]!;
              final monthTotal = _sum(items);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Text(
                          _monthTitle(key),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _formatAmount(monthTotal),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    elevation: 1,
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final e = items[i];
                        return ListTile(
                          title: Text(
                            e['title']?.toString() ?? 'Untitled',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${_formatDT(e)} • ${e['location'] ?? ''}',
                          ),
                          trailing: Text(
                            _formatAmount((e['amount'] as num?) ?? 0),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Local storage helper (file-private)
class _LocalStorage {
  static Future<List<Map<String, dynamic>>> getExpenses() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_kStorageKey);
    if (jsonStr == null || jsonStr.isEmpty) return [];
    final decoded = jsonDecode(jsonStr); //Decodes and convert into JSON
    if (decoded is List) {
      return List<Map<String, dynamic>>.from(
        decoded.map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }
    return [];
  }

  static Future<void> saveExpenses(List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kStorageKey, jsonEncode(items));
  }
}
