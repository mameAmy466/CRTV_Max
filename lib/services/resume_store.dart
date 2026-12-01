import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Position de reprise d'une vidéo (« Reprendre la lecture »).
class ResumeEntry {
  final String slug;
  final String title;
  final String? thumbnail;
  final String? showTitle;
  final int position; // secondes
  final int duration; // secondes
  final DateTime updatedAt;

  const ResumeEntry({
    required this.slug,
    required this.title,
    this.thumbnail,
    this.showTitle,
    required this.position,
    required this.duration,
    required this.updatedAt,
  });

  double get progress => duration <= 0 ? 0 : (position / duration).clamp(0.0, 1.0);
  int get remainingMinutes => ((duration - position) / 60).ceil();

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'title': title,
        'thumbnail': thumbnail,
        'show': showTitle,
        'position': position,
        'duration': duration,
        'updated': updatedAt.toIso8601String(),
      };

  factory ResumeEntry.fromJson(Map<String, dynamic> j) => ResumeEntry(
        slug: j['slug'] as String,
        title: j['title'] as String? ?? '',
        thumbnail: j['thumbnail'] as String?,
        showTitle: j['show'] as String?,
        position: (j['position'] as num?)?.toInt() ?? 0,
        duration: (j['duration'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse(j['updated'] as String? ?? '') ?? DateTime.now(),
      );
}

class ResumeStore {
  static const _key = 'resume_v1';
  static const _max = 20;

  static Future<List<ResumeEntry>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>().map(ResumeEntry.fromJson).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<ResumeEntry?> get(String slug) async {
    for (final e in await all()) {
      if (e.slug == slug) return e;
    }
    return null;
  }

  /// Enregistre la position ; une vidéo vue à plus de 95 % (ou < 10 s) est retirée.
  static Future<void> save(ResumeEntry entry) async {
    try {
      final list = (await all()).where((e) => e.slug != entry.slug).toList();
      final finished = entry.duration > 0 && entry.position >= entry.duration * .95;
      if (!finished && entry.position >= 10) list.insert(0, entry);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(list.take(_max).map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}
